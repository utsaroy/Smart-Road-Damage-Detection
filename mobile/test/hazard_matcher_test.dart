import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:amar_path/core/hazard_matcher.dart';
import 'package:amar_path/core/models.dart';

Uint8List _encodeGradientPattern({required bool brightToDark}) {
  final canvas = img.Image(width: 64, height: 64);
  for (int y = 0; y < 64; y++) {
    for (int x = 0; x < 64; x++) {
      final val = brightToDark ? (255 - x * 4) : (x * 4);
      final clamped = val.clamp(0, 255);
      canvas.setPixelRgba(x, y, clamped, clamped, clamped, 255);
    }
  }
  return Uint8List.fromList(img.encodePng(canvas));
}

void main() {
  group('HazardMatcher dHash & HSI Tests', () {
    test('computeDHash produces identical hash for identical gradient patterns', () {
      final bytesA = _encodeGradientPattern(brightToDark: true);
      final bytesB = _encodeGradientPattern(brightToDark: true);
      final inverted = _encodeGradientPattern(brightToDark: false);

      final hashA = HazardMatcher.computeDHash(bytesA);
      final hashB = HazardMatcher.computeDHash(bytesB);
      final hashInv = HazardMatcher.computeDHash(inverted);

      expect(hashA, isNotNull);
      expect(hashA!.length, 16);
      expect(hashA, hashB);
      expect(HazardMatcher.hammingDistance(hashA, hashB!), 0);
      expect(HazardMatcher.visualSimilarity(hashA, hashB), 1.0);

      expect(hashInv, isNotNull);
      expect(HazardMatcher.hammingDistance(hashA, hashInv!), greaterThan(48));
    });

    test('evaluateMatch returns strongMatch for closely co-located visually identical pothole', () {
      final hash = HazardMatcher.computeDHash(
        _encodeGradientPattern(brightToDark: true),
      );

      final existingReport = DamageReport(
        id: 'exist-1',
        damageType: 'Potholes',
        severity: 'Critical',
        latitude: 23.8103,
        longitude: 90.4125,
        address: 'Mirpur Road',
        timestamp: DateTime.now().subtract(const Duration(hours: 2)),
        status: 'pending',
        confidenceScore: 0.92,
        reportedBy: 'Citizen A',
        estimatedDepthCm: 8.2,
        visualHash: hash,
        detections: const [
          DetectedHazard(
            rect: Rect.fromLTWH(0.2, 0.3, 0.4, 0.3),
            confidence: 0.92,
            label: 'Potholes',
            depthCm: 8.2,
          ),
        ],
      );

      final existingItem = MapHazardItem(
        id: existingReport.id,
        title: 'Potholes Detected',
        damageType: existingReport.damageType,
        severity: existingReport.severity,
        latitude: existingReport.latitude,
        longitude: existingReport.longitude,
        address: existingReport.address,
        timestamp: existingReport.timestamp,
        confidence: existingReport.confidenceScore,
        distanceMeters: 2.0,
        sourceReport: existingReport,
        visualHash: hash,
      );

      final newReport = existingReport.copyWith(
        id: 'new-1',
        estimatedDepthCm: 8.0,
        timestamp: DateTime.now(),
      );

      final result = HazardMatcher.instance.evaluateMatch(newReport, existingItem);
      expect(result.isStrongMatch, true);
      expect(result.recommendation, MatchRecommendation.strongMatch);
      expect(result.similarityScore, greaterThanOrEqualTo(0.75));
    });

    test('evaluateMatch returns distinct for incompatible damage types or distant opposite visual hashes', () {
      final hashA = HazardMatcher.computeDHash(
        _encodeGradientPattern(brightToDark: true),
      );
      final hashInv = HazardMatcher.computeDHash(
        _encodeGradientPattern(brightToDark: false),
      );

      final existingPothole = DamageReport(
        id: 'exist-2',
        damageType: 'Potholes',
        severity: 'High',
        latitude: 23.8103,
        longitude: 90.4125,
        address: 'Dhanmondi',
        timestamp: DateTime.now(),
        status: 'detected',
        confidenceScore: 0.88,
        reportedBy: 'Citizen A',
        estimatedDepthCm: 9.0,
        visualHash: hashA,
        detections: const [
          DetectedHazard(
            rect: Rect.fromLTWH(0.1, 0.1, 0.5, 0.5),
            confidence: 0.88,
            label: 'Potholes',
          ),
        ],
      );

      final existingItem = MapHazardItem(
        id: existingPothole.id,
        title: 'Potholes Detected',
        damageType: 'Potholes',
        severity: 'High',
        latitude: existingPothole.latitude,
        longitude: existingPothole.longitude,
        address: existingPothole.address,
        timestamp: existingPothole.timestamp,
        confidence: 0.88,
        distanceMeters: 16.5,
        sourceReport: existingPothole,
        visualHash: hashA,
      );

      // Case 1: Different hazard type (crack vs pothole)
      final crackReport = existingPothole.copyWith(
        id: 'new-crack',
        damageType: 'Longitudinal Crack',
      );
      final mismatchType =
          HazardMatcher.instance.evaluateMatch(crackReport, existingItem);
      expect(mismatchType.recommendation, MatchRecommendation.distinct);
      expect(mismatchType.similarityScore, 0.0);

      // Case 2: Far within radius (16.5m) + inverted visual hash + different aspect & depth
      final distinctPothole = existingPothole.copyWith(
        id: 'new-distinct-pothole',
        visualHash: hashInv,
        estimatedDepthCm: 1.5,
        detections: const [
          DetectedHazard(
            rect: Rect.fromLTWH(0.6, 0.6, 0.25, 0.08),
            confidence: 0.72,
            label: 'Potholes',
          ),
        ],
      );
      final lowMatch =
          HazardMatcher.instance.evaluateMatch(distinctPothole, existingItem);
      expect(lowMatch.recommendation, MatchRecommendation.distinct);
      expect(lowMatch.similarityScore, lessThan(0.48));
    });

    test('Multiple Hazards matches constituent pothole class and falls back to Haversine distance when distanceMeters is zero', () {
      final baseTime = DateTime.now();
      final existing = DamageReport(
        id: 'exist-multi',
        damageType: 'Potholes',
        severity: 'High',
        latitude: 23.8103,
        longitude: 90.4125,
        address: 'Mirpur Road',
        timestamp: baseTime.subtract(const Duration(minutes: 30)),
        status: 'pending',
        confidenceScore: 0.90,
        reportedBy: 'Community',
        estimatedDepthCm: 6.5,
      );

      final existingItem = MapHazardItem(
        id: existing.id,
        title: 'Potholes Detected',
        damageType: existing.damageType,
        severity: existing.severity,
        latitude: existing.latitude,
        longitude: existing.longitude,
        address: existing.address,
        timestamp: existing.timestamp,
        confidence: 0.90,
        distanceMeters: 0.0, // Trigger internal Haversine computation
        sourceReport: existing,
      );

      final multiNew = DamageReport(
        id: 'new-multi',
        damageType: 'Multiple Hazards',
        severity: 'Critical',
        latitude: 23.81032,
        longitude: 90.41252,
        address: 'Mirpur Road',
        timestamp: baseTime,
        status: 'detected',
        confidenceScore: 0.91,
        reportedBy: 'You',
        visualHash: 'short', // Should not be treated as a valid 16-char hash
        detections: const [
          DetectedHazard(
            rect: Rect.fromLTWH(0.2, 0.2, 0.3, 0.3),
            confidence: 0.91,
            label: 'Potholes',
            depthCm: 6.5,
          ),
          DetectedHazard(
            rect: Rect.fromLTWH(0.6, 0.2, 0.2, 0.4),
            confidence: 0.85,
            label: 'Longitudinal Crack',
          ),
        ],
      );

      expect(
        HazardMatcher.areHazardTypesCompatible(multiNew, existingItem),
        true,
      );
      final match = HazardMatcher.instance.evaluateMatch(multiNew, existingItem);
      expect(match.distanceMeters, greaterThan(0.5));
      expect(match.visualMatch, 0.50);
    });
  });
}

