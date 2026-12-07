import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'tflite_detector.dart';
import 'depth_anything_estimator.dart';
import 'location_service.dart';
import 'auth_service.dart';
import 'geo_tagger.dart';
import 'hazard_matcher.dart';

/// Quality metrics returned before running heavy neural network inference.
class ImageQualityResult {
  final bool isAcceptable;
  final bool isTooDark;
  final bool isOverexposed;
  final bool isTooBlurry;
  final double meanBrightness; // 0.0 .. 1.0
  final double blurScore; // Laplacian variance
  final String? warningMessage;

  const ImageQualityResult({
    required this.isAcceptable,
    this.isTooDark = false,
    this.isOverexposed = false,
    this.isTooBlurry = false,
    required this.meanBrightness,
    required this.blurScore,
    this.warningMessage,
  });
}

class DetectionService {
  static final DetectionService instance = DetectionService._internal();
  DetectionService._internal();

  final ImagePicker _picker = ImagePicker();

  /// Get device GPS position or fallback to default coordinates
  Future<({double lat, double lng, bool isReal})> getCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return _fallbackCoordinates();
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return _fallbackCoordinates();
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return _fallbackCoordinates();
      }

      // Check last known location first (immediate resolution)
      final lastPos = await Geolocator.getLastKnownPosition();
      if (lastPos != null) {
        // Also fire off fresh position in background / short timeout
        try {
          final fresh = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 4),
            ),
          );
          return (lat: fresh.latitude, lng: fresh.longitude, isReal: true);
        } catch (_) {
          return (lat: lastPos.latitude, lng: lastPos.longitude, isReal: true);
        }
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 5),
        ),
      );

      return (lat: position.latitude, lng: position.longitude, isReal: true);
    } catch (_) {
      try {
        final lastPos = await Geolocator.getLastKnownPosition();
        if (lastPos != null) {
          return (lat: lastPos.latitude, lng: lastPos.longitude, isReal: true);
        }
      } catch (_) {}
      return _fallbackCoordinates();
    }
  }

  ({double lat, double lng, bool isReal}) _fallbackCoordinates() {
    final loc = LocationService.instance.lastKnownLocation;
    return (lat: loc.latitude, lng: loc.longitude, isReal: false);
  }

  /// Permanently save captured image into application documents directory
  Future<String> saveImagePermanently(
    String sourcePath,
    String reportId,
  ) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final capturesDir = Directory('${appDir.path}/road_captures');
      if (!await capturesDir.exists()) {
        await capturesDir.create(recursive: true);
      }
      final extension = sourcePath.split('.').last;
      final fileName =
          '${reportId}_${DateTime.now().millisecondsSinceEpoch}.$extension';
      final permanentFile = File('${capturesDir.path}/$fileName');

      final sourceFile = File(sourcePath);
      if (await sourceFile.exists()) {
        final savedFile = await sourceFile.copy(permanentFile.path);
        debugPrint('Image saved permanently to: ${savedFile.path}');
        return savedFile.path;
      }
      return sourcePath;
    } catch (e) {
      debugPrint('Error saving image permanently: $e');
      return sourcePath;
    }
  }

  /// Checks for any lost camera data if Android killed the activity during camera launch
  Future<DetectionResult?> retrieveLostData() async {
    try {
      final LostDataResponse response = await _picker.retrieveLostData();
      if (response.isEmpty || response.file == null) {
        return null;
      }
      return await processImage(response.file!.path, 'camera_recovered');
    } catch (e) {
      debugPrint('Error retrieving lost camera data: $e');
      return null;
    }
  }

  /// Pick raw photo from device camera.
  Future<String?> pickCameraPhoto() async {
    try {
      final XFile? photo = await _picker.pickImage(source: ImageSource.camera);
      return photo?.path;
    } catch (e) {
      debugPrint('Camera pick error: $e');
      return null;
    }
  }

  /// Pick raw image from gallery.
  Future<String?> pickGalleryPhoto() async {
    try {
      final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
      return image?.path;
    } catch (e) {
      debugPrint('Gallery pick error: $e');
      return null;
    }
  }

  /// Capture image using device camera and run detection
  Future<DetectionResult?> captureFromCamera() async {
    try {
      final path = await pickCameraPhoto();
      if (path == null) return null;
      return await processImage(path, 'camera');
    } catch (e) {
      debugPrint('Camera capture error: $e');
      return null;
    }
  }

  /// Pick image from gallery and run detection
  Future<DetectionResult?> pickFromGallery() async {
    try {
      final path = await pickGalleryPhoto();
      if (path == null) return null;
      return await processImage(path, 'gallery');
    } catch (e) {
      debugPrint('Gallery pick error: $e');
      return null;
    }
  }

  /// Stage 1: Fast hazard detection (YOLOv8 RTT_float32, ~100-150ms).
  /// Detects all cracks (alligator, longitudinal, transverse) and potholes.
  Future<DetectionResult> detectHazards(
    String imagePath, {
    String source = 'camera',
  }) async {
    final loc = await getCurrentLocation();
    final region = loc.isReal
        ? await GeoTagger.resolveWithRoadName(loc.lat, loc.lng)
        : GeoTagger.resolve(loc.lat, loc.lng);
    final locationHeader = region.roadName != null && region.roadName!.isNotEmpty
        ? '${region.roadName}, ${region.upazilla}, ${region.district}'
        : '${region.upazilla}, ${region.district}';
    final address = loc.isReal
        ? '$locationHeader (${loc.lat.toStringAsFixed(4)}, ${loc.lng.toStringAsFixed(4)})'
        : locationHeader;
    final reportId = 'RPT-${DateTime.now().millisecondsSinceEpoch}';

    // Permanently save image to persistent app storage
    final permanentPath = await saveImagePermanently(imagePath, reportId);
    final imageFile = File(permanentPath);

    // Run real on-device inference using active detector (RTT_float32)
    final tfliteResult = await TFLiteDetector.instance.detectImage(
      imageFile,
      confidenceThreshold: 0.20,
      iouThreshold: 0.45,
    );

    DamageReport report;

    if (tfliteResult.hasDetections ||
        (tfliteResult.modelExecuted &&
            tfliteResult.bestCandidate != null &&
            tfliteResult.maxConfidence >= 0.12)) {
      final List<DetectionBox> sourceBoxes = tfliteResult.detections.isNotEmpty
          ? tfliteResult.detections
          : (tfliteResult.bestCandidate != null
              ? [tfliteResult.bestCandidate!]
              : <DetectionBox>[]);

      final List<DetectedHazard> hazards = sourceBoxes.map((box) {
        return DetectedHazard(
          rect: box.rect,
          confidence: double.parse(box.confidence.toStringAsFixed(2)),
          label: box.label.isNotEmpty ? box.label : 'Pothole',
          depthCm: null,
        );
      }).toList();

      final primary = hazards.isNotEmpty ? hazards.first : null;
      final maxConf = hazards.isNotEmpty
          ? hazards.map((h) => h.confidence).reduce(math.max)
          : 0.0;
      final severity = _calculateSeverityFromDetections(hazards);
      final metrics = estimateDefectMetrics(hazards);

      // Smart dynamic title based on defect count and types
      String damageTitle;
      if (hazards.length > 1) {
        final uniqueLabels = hazards.map((h) => h.label).toSet();
        if (uniqueLabels.length == 1) {
          final label = uniqueLabels.first;
          damageTitle = '$label Cluster (${hazards.length} Defects)';
        } else {
          damageTitle = 'Multiple Hazards (${hazards.length} Defects)';
        }
      } else if (hazards.isNotEmpty) {
        damageTitle = hazards.first.label;
      } else {
        damageTitle = 'Pothole';
      }

      final notes = hazards.length > 1
          ? 'Detected ${hazards.length} road hazards by ${TFLiteDetector.instance.activeModelName} (Max ${(maxConf * 100).toStringAsFixed(1)}% conf, ${tfliteResult.inferenceTimeMs}ms inference).'
          : 'Verified by ${TFLiteDetector.instance.activeModelName} on-device YOLO model (${((primary?.confidence ?? 0.0) * 100).toStringAsFixed(1)}% confidence, ${tfliteResult.inferenceTimeMs}ms inference).';

      report = DamageReport(
        id: reportId,
        userId: AuthService.instance.currentUser?.id,
        damageType: damageTitle,
        severity: severity,
        latitude: loc.lat,
        longitude: loc.lng,
        address: address,
        timestamp: DateTime.now(),
        status: 'detected',
        confidenceScore: maxConf,
        reportedBy: 'You',
        damageAreaSqM: metrics.damageAreaSqM,
        crackWidthMm: metrics.crackWidthMm,
        estimatedDepthCm: null,
        depthMapPath: null,
        relativeDropPercent: null,
        roadRimLevel: null,
        cavityFloorLevel: null,
        depthRecommendedAction: null,
        notes: notes,
        imagePath: permanentPath,
        detections: hazards,
        imageWidth:
            tfliteResult.imageWidth > 0 ? tfliteResult.imageWidth : null,
        imageHeight:
            tfliteResult.imageHeight > 0 ? tfliteResult.imageHeight : null,
        division: region.division,
        district: region.district,
        upazilla: region.upazilla,
        roadName: region.roadName,
      );

      final visualHash = await HazardMatcher.instance.generateHashForReport(report);
      if (visualHash != null) {
        report = report.copyWith(visualHash: visualHash);
      }
    } else {
      report = DamageReport(
        id: reportId,
        userId: AuthService.instance.currentUser?.id,
        damageType: 'No Damage Detected',
        severity: 'Low',
        latitude: loc.lat,
        longitude: loc.lng,
        address: address,
        timestamp: DateTime.now(),
        status: 'resolved',
        confidenceScore: 0.0,
        reportedBy: 'You',
        damageAreaSqM: null,
        crackWidthMm: null,
        estimatedDepthCm: null,
        notes:
            'Inference completed in ${tfliteResult.inferenceTimeMs}ms. No potholes or cracks detected on road surface.',
        imagePath: permanentPath,
        detections: const [],
        imageWidth:
            tfliteResult.imageWidth > 0 ? tfliteResult.imageWidth : null,
        imageHeight:
            tfliteResult.imageHeight > 0 ? tfliteResult.imageHeight : null,
        division: region.division,
        district: region.district,
        upazilla: region.upazilla,
        roadName: region.roadName,
      );
    }

    return DetectionResult(
      report: report,
      confidence: report.confidenceScore,
      isRealLocation: loc.isReal,
      imageSource: source,
    );
  }

  /// Stage 2: Depth estimation via Depth Anything V2.
  /// Runs on a background isolate thread off the UI loop.
  /// Enriches the report with calibrated cavity depth and disparity heatmap.
  Future<DetectionResult> estimateDepthForReport(
    DetectionResult initialResult,
  ) async {
    final report = initialResult.report;
    final potholeHazards = report.detections.where((hazard) {
      final l = hazard.label.toLowerCase();
      return l.contains('pothole') || l == 'd40';
    }).toList();

    if (potholeHazards.isEmpty || report.imagePath == null) {
      debugPrint(
          '[DetectionService] No potholes detected or imagePath is null for report ${report.id}. Skipping depth estimation.');
      return initialResult;
    }

    debugPrint(
        '[DetectionService] Potholes detected (${potholeHazards.length}). Executing Depth Anything V2 on background isolate...');
    final imageFile = File(report.imagePath!);

    DepthEstimationResult? depthResult;
    try {
      depthResult = await DepthAnythingEstimator.instance.analyzePotholes(
        imageFile: imageFile,
        potholeBoxes: potholeHazards.map((h) => h.rect).toList(),
        reportId: report.id,
      );
      debugPrint(
          '[DetectionService] Depth estimation complete: ${depthResult?.depths}');
    } catch (depthErr) {
      debugPrint('[DetectionService] Depth estimation error: $depthErr');
    }

    if (depthResult == null) {
      return initialResult;
    }

    final depthMap = depthResult.depths;
    final primaryAnalysis = depthResult.primaryAnalysis;
    final double? overallDepthCm = depthResult.maxDepthCm;

    final updatedHazards = report.detections.map((hazard) {
      final d = depthMap[hazard.rect];
      if (d != null) {
        return hazard.copyWith(depthCm: d);
      }
      return hazard;
    }).toList();

    final depthSuffix = overallDepthCm != null
        ? ', Max depth: ${overallDepthCm.toStringAsFixed(1)} cm'
        : '';
    final existingNotes = report.notes ?? '';
    final updatedNotes = existingNotes.endsWith('.')
        ? '${existingNotes.substring(0, existingNotes.length - 1)}$depthSuffix.'
        : '$existingNotes$depthSuffix.';

    final updatedReport = report.copyWith(
      detections: updatedHazards,
      estimatedDepthCm: overallDepthCm,
      depthMapPath: depthResult.depthHeatmapPath,
      relativeDropPercent: primaryAnalysis?.relativeDropPercent,
      roadRimLevel: primaryAnalysis?.roadRimLevel,
      cavityFloorLevel: primaryAnalysis?.cavityFloor,
      depthRecommendedAction: primaryAnalysis?.recommendedAction,
      notes: updatedNotes,
    );

    return DetectionResult(
      report: updatedReport,
      confidence: initialResult.confidence,
      isRealLocation: initialResult.isRealLocation,
      imageSource: initialResult.imageSource,
    );
  }

  /// Two-stage pipeline: hazard detection followed by depth estimation.
  Future<DetectionResult> processImage(String imagePath, String source) async {
    final initial = await detectHazards(imagePath, source: source);
    return await estimateDepthForReport(initial);
  }

  /// Checks frame sharpness (Laplacian variance) and brightness on an isolate before running AI.
  Future<ImageQualityResult> assessCaptureQuality(String imagePath) async {
    try {
      final file = File(imagePath);
      if (!await file.exists()) {
        return const ImageQualityResult(
          isAcceptable: true,
          meanBrightness: 0.5,
          blurScore: 100.0,
        );
      }
      final bytes = await file.readAsBytes();
      return await compute(evaluateImageQualityFromBytes, bytes);
    } catch (e) {
      debugPrint('[DetectionService] Quality check skipped: $e');
      return const ImageQualityResult(
        isAcceptable: true,
        meanBrightness: 0.5,
        blurScore: 100.0,
      );
    }
  }

  /// Pure CPU quality scorer inspecting a 96x96 luminance grid for darkness, glare, or blur.
  @visibleForTesting
  static ImageQualityResult evaluateImageQualityFromBytes(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      return const ImageQualityResult(
        isAcceptable: true,
        meanBrightness: 0.5,
        blurScore: 100.0,
      );
    }

    const int size = 96;
    final small = img.copyResize(
      decoded,
      width: size,
      height: size,
      interpolation: img.Interpolation.linear,
    );
    final gray = img.grayscale(small);

    final luma = Float64List(size * size);
    double sumLuma = 0.0;
    for (int y = 0; y < size; y++) {
      for (int x = 0; x < size; x++) {
        final v = gray.getPixel(x, y).luminanceNormalized.toDouble() * 255.0;
        luma[y * size + x] = v;
        sumLuma += v;
      }
    }

    final double meanNorm = (sumLuma / (size * size)) / 255.0;

    // Compute 3x3 discrete Laplacian variance across interior pixels
    double lapSum = 0.0;
    double lapSqSum = 0.0;
    int lapCount = 0;
    for (int y = 1; y < size - 1; y++) {
      final row = y * size;
      for (int x = 1; x < size - 1; x++) {
        final center = luma[row + x];
        final lap = (4.0 * center) -
            luma[row + x - 1] -
            luma[row + x + 1] -
            luma[(y - 1) * size + x] -
            luma[(y + 1) * size + x];
        lapSum += lap;
        lapSqSum += lap * lap;
        lapCount++;
      }
    }

    final double lapMean = lapCount > 0 ? lapSum / lapCount : 0.0;
    final double blurVariance = lapCount > 0
        ? math.max(0.0, (lapSqSum / lapCount) - (lapMean * lapMean))
        : 100.0;

    final bool tooDark = meanNorm < 0.08;
    final bool overexposed = meanNorm > 0.94;
    final bool tooBlurry = blurVariance < 12.0;

    String? warning;
    if (tooDark) {
      warning = 'Photo is too dark. Enable torch flash or move to better light.';
    } else if (overexposed) {
      warning = 'Photo is overly bright/washed out. Tilt away from direct glare.';
    } else if (tooBlurry) {
      warning = 'Photo appears blurry. Hold steady and tap screen to focus before capturing.';
    }

    return ImageQualityResult(
      isAcceptable: !tooDark && !overexposed && !tooBlurry,
      isTooDark: tooDark,
      isOverexposed: overexposed,
      isTooBlurry: tooBlurry,
      meanBrightness: double.parse(meanNorm.toStringAsFixed(3)),
      blurScore: double.parse(blurVariance.toStringAsFixed(2)),
      warningMessage: warning,
    );
  }

  /// Perspective-calibrated physical defect surface area (m^2) and crack width (mm)
  /// derived from normalized YOLO bounding-box geometry.
  @visibleForTesting
  static ({double? damageAreaSqM, double? crackWidthMm}) estimateDefectMetrics(
    List<DetectedHazard> hazards,
  ) {
    if (hazards.isEmpty) {
      return (damageAreaSqM: null, crackWidthMm: null);
    }

    double totalAreaSqM = 0.0;
    double? maxCrackWidthMm;

    for (final h in hazards) {
      // Lower boxes in camera frame sit closer to the lens (~smaller real footprint per px^2)
      final perspFactor = (1.45 - h.rect.bottom * 0.65).clamp(0.65, 1.35);
      final boxAreaSqM = (h.areaFraction * 4.8 * perspFactor).clamp(0.03, 4.5);
      totalAreaSqM += boxAreaSqM;

      final label = h.label.toLowerCase();
      if (label.contains('crack')) {
        final isAlligator = label.contains('alligator');
        final minorSpan = math.min(h.rect.width, h.rect.height);
        final baseMm = isAlligator ? 14.0 : 5.0;
        final estWidth =
            (baseMm + minorSpan * 48.0 * perspFactor * (0.7 + 0.3 * h.confidence))
                .clamp(2.5, 45.0);
        if (maxCrackWidthMm == null || estWidth > maxCrackWidthMm) {
          maxCrackWidthMm = estWidth;
        }
      }
    }

    return (
      damageAreaSqM: double.parse(totalAreaSqM.clamp(0.03, 9.99).toStringAsFixed(2)),
      crackWidthMm: maxCrackWidthMm != null
          ? double.parse(maxCrackWidthMm.toStringAsFixed(1))
          : null,
    );
  }

  String _calculateSeverityFromDetections(List<DetectedHazard> hazards) {
    if (hazards.isEmpty) return 'Low';

    final maxConf = hazards.map((h) => h.confidence).reduce(math.max);
    final totalArea = hazards.fold(0.0, (sum, h) => sum + h.areaFraction);
    final count = hazards.length;

    if (count >= 3 || totalArea > 0.2 || maxConf > 0.80) {
      return 'Critical';
    } else if (count >= 2 || totalArea > 0.1 || maxConf > 0.60) {
      return 'High';
    } else if (totalArea > 0.05 || maxConf > 0.40) {
      return 'Medium';
    } else {
      return 'Low';
    }
  }
}
