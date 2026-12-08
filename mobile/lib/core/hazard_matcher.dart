import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'models.dart';
import 'report_repository.dart';

/// Recommendation outcome from evaluating hybrid visual & spatial similarity
enum MatchRecommendation {
  /// Strong probability of being the exact same defect (HSI >= 0.75)
  strongMatch,

  /// Borderline / ambiguous similarity (0.48 <= HSI < 0.75)
  possibleMatch,

  /// Distinct defect or too far away (HSI < 0.48)
  distinct,
}

/// Evaluation result containing overall Hybrid Similarity Index (HSI) and metric breakdown
class HazardMatchResult {
  final double similarityScore; // 0.0 .. 1.0 (HSI)
  final MatchRecommendation recommendation;
  final double distanceMeters;
  final double distanceScore; // 0.0 .. 1.0
  final double visualMatch; // 0.0 .. 1.0
  final double geometryMatch; // 0.0 .. 1.0
  final double depthMatch; // 0.0 .. 1.0
  final String explanation;

  const HazardMatchResult({
    required this.similarityScore,
    required this.recommendation,
    required this.distanceMeters,
    required this.distanceScore,
    required this.visualMatch,
    required this.geometryMatch,
    required this.depthMatch,
    required this.explanation,
  });

  bool get isCandidate => recommendation != MatchRecommendation.distinct;
  bool get isStrongMatch => recommendation == MatchRecommendation.strongMatch;
  int get similarityPercentage => (similarityScore * 100).round();
  int get visualPercentage => (visualMatch * 100).round();
}

/// Lightweight, on-device engine for road hazard visual fingerprinting (dHash)
/// and multi-factor re-identification against existing nearby defects.
class HazardMatcher {
  static final HazardMatcher instance = HazardMatcher._internal();
  HazardMatcher._internal();

  /// Computes a 64-bit difference hash (dHash) as a 16-character hex string.
  /// Evaluates relative horizontal luminance gradients ($pixel[x] > pixel[x+1]$)
  /// on the cropped defect bounding box, making it invariant to brightness/lighting shifts.
  static String? computeDHash(Uint8List imageBytes, {Rect? boundingBox}) {
    try {
      final decoded = img.decodeImage(imageBytes);
      if (decoded == null) return null;
      final oriented = img.bakeOrientation(decoded);

      img.Image crop = oriented;
      if (boundingBox != null &&
          boundingBox.width > 0.02 &&
          boundingBox.height > 0.02) {
        final x = (boundingBox.left * oriented.width)
            .clamp(0, oriented.width - 1)
            .toInt();
        final y = (boundingBox.top * oriented.height)
            .clamp(0, oriented.height - 1)
            .toInt();
        final w = (boundingBox.width * oriented.width)
            .clamp(1, oriented.width - x)
            .toInt();
        final h = (boundingBox.height * oriented.height)
            .clamp(1, oriented.height - y)
            .toInt();
        crop = img.copyCrop(oriented, x: x, y: y, width: w, height: h);
      }

      // Resize crop to 9x8 for horizontal difference gradient
      final small = img.copyResize(
        crop,
        width: 9,
        height: 8,
        interpolation: img.Interpolation.linear,
      );
      final gray = img.grayscale(small);

      BigInt hash = BigInt.zero;
      for (int y = 0; y < 8; y++) {
        for (int x = 0; x < 8; x++) {
          final pLeft = gray.getPixel(x, y).luminanceNormalized;
          final pRight = gray.getPixel(x + 1, y).luminanceNormalized;
          if (pLeft > pRight) {
            hash |= (BigInt.one << (y * 8 + x));
          }
        }
      }

      return hash.toRadixString(16).padLeft(16, '0');
    } catch (e) {
      debugPrint('[HazardMatcher] computeDHash error: $e');
      return null;
    }
  }

  /// Calculates Hamming distance (number of differing bits) between two 16-hex hashes.
  /// Distance ranges from 0 (identical) to 64 (complete inverse).
  static int hammingDistance(String hash1, String hash2) {
    if (hash1.length != 16 || hash2.length != 16) return 64;
    try {
      final v1 = BigInt.parse(hash1, radix: 16);
      final v2 = BigInt.parse(hash2, radix: 16);
      var xor = v1 ^ v2;
      int dist = 0;
      while (xor > BigInt.zero) {
        if ((xor & BigInt.one) == BigInt.one) dist++;
        xor = xor >> 1;
      }
      return dist;
    } catch (_) {
      return 64;
    }
  }

  /// Normalized visual similarity based on Hamming distance:
  /// Distance 0 -> 1.0 (Identical)
  /// Distance 16 -> 0.75 (Strong angle/lighting match)
  /// Distance 32 -> 0.50 (Random noise threshold)
  static double visualSimilarity(String? hash1, String? hash2) {
    if (hash1 == null || hash2 == null || hash1.length != 16 || hash2.length != 16) {
      return 0.50; // Neutral fallback when hash is unavailable
    }
    final dist = hammingDistance(hash1, hash2);
    return (1.0 - (dist / 64.0)).clamp(0.0, 1.0);
  }

  /// Asynchronously generates a visual hash on a background isolate.
  Future<String?> generateHashForReport(DamageReport report) async {
    if (report.imagePath == null) return null;
    final file = File(report.imagePath!);
    if (!await file.exists()) return null;

    try {
      final bytes = await file.readAsBytes();
      final primaryBox = report.detections.isNotEmpty
          ? report.detections.first.rect
          : report.boundingBox;

      return await compute(
        _computeDHashWorker,
        _DHashParams(
          bytes: bytes,
          left: primaryBox?.left,
          top: primaryBox?.top,
          width: primaryBox?.width,
          height: primaryBox?.height,
        ),
      );
    } catch (e) {
      debugPrint('[HazardMatcher] generateHashForReport failed: $e');
      return null;
    }
  }

  static Set<String> _categoriesFor(
    String damageType,
    List<DetectedHazard> detections,
  ) {
    final normalized = damageType.trim().toLowerCase();
    final categories = <String>{};

    void addLabel(String raw) {
      final s = raw.trim().toLowerCase();
      if (s.isEmpty) return;
      if (s.contains('pothole') || s.contains('d40')) {
        categories.add('pothole');
      } else if (s.contains('crack')) {
        categories.add('crack');
      } else if (!s.contains('multiple')) {
        categories.add(s);
      }
    }

    if (normalized.contains('multiple') && detections.isNotEmpty) {
      for (final d in detections) {
        addLabel(d.label);
      }
    }
    addLabel(damageType);
    return categories;
  }

  /// Checks whether two defects share at least one compatible hazard category.
  static bool areHazardTypesCompatible(
    DamageReport newReport,
    MapHazardItem existing,
  ) {
    final type1 = newReport.damageType.trim().toLowerCase();
    final type2 = existing.damageType.trim().toLowerCase();
    if (type1 == type2) return true;

    final cats1 = _categoriesFor(newReport.damageType, newReport.detections);
    final existDets =
        existing.sourceReport?.detections ?? const <DetectedHazard>[];
    final cats2 = _categoriesFor(existing.damageType, existDets);
    return cats1.intersection(cats2).isNotEmpty;
  }

  /// Evaluates the multi-factor Hybrid Similarity Index (HSI) between a newly captured
  /// defect and an existing candidate within proximity.
  HazardMatchResult evaluateMatch(
    DamageReport newReport,
    MapHazardItem existing,
  ) {
    final distanceMeters = (existing.distanceMeters <= 0 &&
            (newReport.latitude != existing.latitude ||
                newReport.longitude != existing.longitude))
        ? ReportRepository.distanceBetween(
            newReport.latitude,
            newReport.longitude,
            existing.latitude,
            existing.longitude,
          )
        : existing.distanceMeters;

    // 0. Class Type Compatibility Gate
    if (!areHazardTypesCompatible(newReport, existing)) {
      return HazardMatchResult(
        similarityScore: 0.0,
        recommendation: MatchRecommendation.distinct,
        distanceMeters: distanceMeters,
        distanceScore: 0.0,
        visualMatch: 0.0,
        geometryMatch: 0.0,
        depthMatch: 0.0,
        explanation:
            'Incompatible hazard defect types (${newReport.damageType} vs ${existing.damageType})',
      );
    }

    // 1. Spatial Proximity Score (Inverse distance decay within 18m)
    double distanceScore = 0.0;
    if (distanceMeters <= 2.5) {
      distanceScore = 1.0;
    } else if (distanceMeters < 18.0) {
      final ratio = 1.0 - (distanceMeters / 18.0);
      distanceScore = math.pow(ratio, 1.3).toDouble().clamp(0.0, 1.0);
    }

    // 2. Visual Perceptual Hash Similarity
    final String? newHash = newReport.visualHash;
    final String? existHash = existing.visualHash ?? existing.sourceReport?.visualHash;
    final bool hasVisualHash =
        newHash != null &&
        existHash != null &&
        newHash.length == 16 &&
        existHash.length == 16;
    final double visScore = visualSimilarity(newHash, existHash);

    // 3. Geometric Bounding Box Aspect Ratio & Area Similarity
    final primaryNewBox = newReport.detections.isNotEmpty
        ? newReport.detections.first.rect
        : newReport.boundingBox;
    final primaryExistBox = existing.sourceReport?.detections.isNotEmpty == true
        ? existing.sourceReport!.detections.first.rect
        : existing.sourceReport?.boundingBox;

    double geomScore = 0.55;
    if (primaryNewBox != null && primaryExistBox != null) {
      final ar1 = primaryNewBox.width / math.max(0.01, primaryNewBox.height);
      final ar2 = primaryExistBox.width / math.max(0.01, primaryExistBox.height);
      final arRatio = math.min(ar1 / ar2, ar2 / ar1);

      final area1 = primaryNewBox.width * primaryNewBox.height;
      final area2 = primaryExistBox.width * primaryExistBox.height;
      final areaRatio = math.min(
        area1 / math.max(0.001, area2),
        area2 / math.max(0.001, area1),
      );

      geomScore = (arRatio * 0.6 + math.sqrt(areaRatio) * 0.4).clamp(0.0, 1.0);
    }

    // 4. Cavity Depth Consistency
    final d1 = newReport.estimatedDepthCm;
    final d2 = existing.sourceReport?.estimatedDepthCm;
    final bool hasDepthData = (d1 != null && d2 != null && d1 > 0 && d2 > 0);

    double depthScore = 0.50;
    if (hasDepthData) {
      final maxD = math.max(d1, d2);
      final diff = (d1 - d2).abs();
      depthScore = (1.0 - (diff / math.max(maxD, 4.0))).clamp(0.0, 1.0);
    }

    // 5. Weight Allocation for Hybrid Similarity Index (HSI)
    double wGeo = 0.35;
    double wVis = hasVisualHash ? 0.35 : 0.0;
    double wGeom = 0.15;
    double wDepth = hasDepthData ? 0.15 : 0.0;

    // Re-normalize active weights so sum equals 1.0
    final totalW = wGeo + wVis + wGeom + wDepth;
    wGeo /= totalW;
    wVis /= totalW;
    wGeom /= totalW;
    wDepth /= totalW;

    final hsi = (distanceScore * wGeo) +
        (visScore * wVis) +
        (geomScore * wGeom) +
        (depthScore * wDepth);

    MatchRecommendation rec;
    String explanation;

    if (hsi >= 0.75) {
      rec = MatchRecommendation.strongMatch;
      explanation = 'High confidence match (${(hsi * 100).round()}%) with existing defect ${(distanceMeters).toStringAsFixed(1)}m away';
    } else if (hsi >= 0.48) {
      rec = MatchRecommendation.possibleMatch;
      explanation = 'Moderate similarity (${(hsi * 100).round()}%) nearby. Verification recommended.';
    } else {
      rec = MatchRecommendation.distinct;
      explanation = 'Low similarity (${(hsi * 100).round()}%). Likely a distinct hazard.';
    }

    return HazardMatchResult(
      similarityScore: hsi,
      recommendation: rec,
      distanceMeters: distanceMeters,
      distanceScore: distanceScore,
      visualMatch: visScore,
      geometryMatch: geomScore,
      depthMatch: depthScore,
      explanation: explanation,
    );
  }
}

class _DHashParams {
  final Uint8List bytes;
  final double? left;
  final double? top;
  final double? width;
  final double? height;

  const _DHashParams({
    required this.bytes,
    this.left,
    this.top,
    this.width,
    this.height,
  });
}

String? _computeDHashWorker(_DHashParams params) {
  Rect? box;
  if (params.left != null &&
      params.top != null &&
      params.width != null &&
      params.height != null) {
    box = Rect.fromLTWH(params.left!, params.top!, params.width!, params.height!);
  }
  return HazardMatcher.computeDHash(params.bytes, boundingBox: box);
}
