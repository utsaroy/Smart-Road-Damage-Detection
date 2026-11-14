import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

/// Detailed quantitative and geometric depth analysis for a single pothole cavity
class PotholeDepthAnalysis {
  final Rect box;
  final double depthCm;
  final double roadRimLevel;
  final double cavityFloor;
  final double relativeDropPercent;
  final String severity; // 'Shallow', 'Moderate', 'Critical'
  final String recommendedAction;

  const PotholeDepthAnalysis({
    required this.box,
    required this.depthCm,
    required this.roadRimLevel,
    required this.cavityFloor,
    required this.relativeDropPercent,
    required this.severity,
    required this.recommendedAction,
  });

  Map<String, dynamic> toMap() => {
        'depthCm': depthCm,
        'roadRimLevel': roadRimLevel,
        'cavityFloor': cavityFloor,
        'relativeDropPercent': relativeDropPercent,
        'severity': severity,
        'recommendedAction': recommendedAction,
      };

  factory PotholeDepthAnalysis.fromMap(Map<String, dynamic> map, {Rect? box}) =>
      PotholeDepthAnalysis(
        box: box ?? Rect.zero,
        depthCm: (map['depthCm'] as num?)?.toDouble() ?? 0.0,
        roadRimLevel: (map['roadRimLevel'] as num?)?.toDouble() ?? 0.0,
        cavityFloor: (map['cavityFloor'] as num?)?.toDouble() ?? 0.0,
        relativeDropPercent:
            (map['relativeDropPercent'] as num?)?.toDouble() ?? 0.0,
        severity: map['severity'] as String? ?? 'Moderate',
        recommendedAction: map['recommendedAction'] as String? ??
            'Surface patch required to prevent vehicle impact damage',
      );
}

/// Complete depth estimation envelope returned by Depth Anything V2
class DepthEstimationResult {
  final Map<Rect, double> depths;
  final List<PotholeDepthAnalysis> analyses;
  final double? maxDepthCm;
  final String? depthHeatmapPath;
  final double minDisparity;
  final double maxDisparity;
  final String modelName;

  const DepthEstimationResult({
    required this.depths,
    required this.analyses,
    this.maxDepthCm,
    this.depthHeatmapPath,
    this.minDisparity = 0.0,
    this.maxDisparity = 1.0,
    this.modelName = 'Depth Anything V2',
  });

  PotholeDepthAnalysis? get primaryAnalysis =>
      analyses.isNotEmpty ? analyses.first : null;
}

// Backward-compatibility alias
typedef MidasEstimationResult = DepthEstimationResult;

/// Monocular depth estimation service supporting Depth Anything V2 (518x518)
/// with fallback to MiDaS Small (256x256).
/// Runs on-demand when potholes are detected to estimate relative cavity depth
/// and generate a 2D colorized disparity relief map.
class DepthAnythingEstimator {
  static final DepthAnythingEstimator instance =
      DepthAnythingEstimator._internal();
  DepthAnythingEstimator._internal();

  static const String primaryModelPath =
      'assets/models/depth_anything_v2.tflite';
  static const String fallbackModelPath = 'assets/models/midas_small.tflite';

  // Calibration factor K based on smartphone camera height (~1.2-1.6m) and downward pitch (~45 deg)
  static const double calibrationK = 18.5;

  Interpreter? _interpreter;
  bool _isInitialized = false;
  bool _isInitializing = false;
  String? _initError;
  String _activeModelName = 'Depth Anything V2';

  int _inputWidth = 518;
  int _inputHeight = 518;

  // ImageNet normalization constants
  static const List<double> mean = [0.485, 0.456, 0.406];
  static const List<double> std = [0.229, 0.224, 0.225];

  bool get isLoaded => _isInitialized && _interpreter != null;
  String? get initError => _initError;
  String get activeModelName => _activeModelName;

  /// Initializes Depth Anything V2 interpreter (falls back to MiDaS if unavailable)
  Future<bool> initialize() async {
    if (_isInitialized && _interpreter != null) return true;
    if (_isInitializing) {
      while (_isInitializing) {
        await Future.delayed(const Duration(milliseconds: 50));
      }
      return _isInitialized;
    }

    _isInitializing = true;
    _initError = null;

    final options = InterpreterOptions()..threads = 3;

    try {
      debugPrint(
          '[DepthAnythingEstimator] Initializing primary model from $primaryModelPath...');
      _interpreter =
          await Interpreter.fromAsset(primaryModelPath, options: options);
      _activeModelName = 'Depth Anything V2';
      _inputWidth = 518;
      _inputHeight = 518;
      _isInitialized = true;
      _isInitializing = false;
      debugPrint('[DepthAnythingEstimator] Depth Anything V2 loaded (518x518)!');
      return true;
    } catch (e) {
      debugPrint(
          '[DepthAnythingEstimator] Primary model load failed ($e), falling back to $fallbackModelPath...');
      try {
        _interpreter =
            await Interpreter.fromAsset(fallbackModelPath, options: options);
        _activeModelName = 'MiDaS Small';
        _inputWidth = 256;
        _inputHeight = 256;
        _isInitialized = true;
        _isInitializing = false;
        debugPrint('[DepthAnythingEstimator] Fallback MiDaS loaded (256x256)!');
        return true;
      } catch (fallbackErr, stack) {
        _initError = fallbackErr.toString();
        _isInitialized = false;
        _isInitializing = false;
        debugPrint(
            '[DepthAnythingEstimator] Both depth models failed to initialize: $fallbackErr\n$stack');
        return false;
      }
    }
  }

  /// Runs depth estimation on a captured image, computes the cavity depth
  /// for the provided bounding boxes, and generates a saved 2D depth relief heatmap.
  Future<DepthEstimationResult?> analyzePotholes({
    required File imageFile,
    required List<Rect> potholeBoxes,
    String? reportId,
  }) async {
    if (potholeBoxes.isEmpty) return null;

    final loaded = await initialize();
    if (!loaded || _interpreter == null) {
      debugPrint(
          '[DepthAnythingEstimator] Interpreter not ready, skipping depth estimation');
      return null;
    }

    try {
      // 1. Offload image reading, EXIF rotation & ImageNet scaling to background isolate
      final inputBuffer = await compute(
        _preprocessDepthImageWorker,
        _DepthPreprocessParams(
          imagePath: imageFile.path,
          targetWidth: _inputWidth,
          targetHeight: _inputHeight,
          mean: mean,
          std: std,
        ),
      );

      if (inputBuffer == null) return null;

      // 2. Output buffer allocated with flat Float32List
      final outputBuffer = Float32List(1 * _inputWidth * _inputHeight * 1);

      // 3. Multi-threaded LiteRT inference
      _interpreter!.run(inputBuffer.buffer, outputBuffer.buffer);

      // 4. Compute min and max disparity for normalization and color rendering
      double minVal = double.infinity;
      double maxVal = -double.infinity;
      for (int i = 0; i < outputBuffer.length; i++) {
        final v = outputBuffer[i];
        if (v < minVal) minVal = v;
        if (v > maxVal) maxVal = v;
      }
      final double range =
          (maxVal - minVal) > 1e-5 ? (maxVal - minVal) : 1.0;

      // 5. Offload heatmap PNG rendering & compression to isolate to avoid UI freeze
      String? savedHeatmapPath;
      try {
        final appDir = await getApplicationDocumentsDirectory();
        final heatmapsDir = Directory(p.join(appDir.path, 'depth_heatmaps'));
        if (!await heatmapsDir.exists()) {
          await heatmapsDir.create(recursive: true);
        }
        final filePrefix =
            reportId ?? 'depth_${DateTime.now().millisecondsSinceEpoch}';
        final targetPath = p.join(heatmapsDir.path, '${filePrefix}_relief.png');

        final pngBytes = await compute(
          _renderHeatmapWorker,
          _HeatmapRenderParams(
            depthMap: outputBuffer,
            width: _inputWidth,
            height: _inputHeight,
            minVal: minVal,
            range: range,
          ),
        );

        if (pngBytes != null) {
          await File(targetPath).writeAsBytes(pngBytes);
          savedHeatmapPath = targetPath;
        }
      } catch (imgErr) {
        debugPrint(
            '[DepthAnythingEstimator] Warning: could not render depth heatmap: $imgErr');
      }

      // 6. Sample depth analysis for each pothole bounding box
      final depths = <Rect, double>{};
      final analyses = <PotholeDepthAnalysis>[];

      for (final box in potholeBoxes) {
        final analysis = _calculatePotholeDepthAnalysis(outputBuffer, box, minVal, range);
        depths[box] = analysis.depthCm;
        analyses.add(analysis);
      }

      final maxDepth = depths.isNotEmpty
          ? depths.values.reduce(math.max)
          : null;

      return DepthEstimationResult(
        depths: depths,
        analyses: analyses,
        maxDepthCm: maxDepth,
        depthHeatmapPath: savedHeatmapPath,
        minDisparity: minVal,
        maxDisparity: maxVal,
        modelName: _activeModelName,
      );
    } catch (e, stack) {
      debugPrint('[DepthAnythingEstimator] Depth estimation failed: $e\n$stack');
      return null;
    }
  }

  /// Backward-compatible wrapper returning `Map<Rect, double>`
  Future<Map<Rect, double>> estimatePotholeDepths({
    required File imageFile,
    required List<Rect> potholeBoxes,
    String? reportId,
  }) async {
    final result = await analyzePotholes(
      imageFile: imageFile,
      potholeBoxes: potholeBoxes,
      reportId: reportId,
    );
    return result?.depths ?? {};
  }

  /// Calculates cavity depth and contrast vs. surrounding road rim
  // PotholeDepthAnalysis _calculatePotholeDepthAnalysis(
  //   Float32List depthMap,
  //   Rect box,
  // ) {
  //   // Map normalized box [0..1] to pixel coordinates [0..W-1, 0..H-1]
  //   final int x1 = (box.left * _inputWidth).clamp(0, _inputWidth - 1).toInt();
  //   final int y1 = (box.top * _inputHeight).clamp(0, _inputHeight - 1).toInt();
  //   final int x2 = (box.right * _inputWidth).clamp(0, _inputWidth - 1).toInt();
  //   final int y2 =
  //       (box.bottom * _inputHeight).clamp(0, _inputHeight - 1).toInt();
  //
  //   final int bw = x2 - x1;
  //   final int bh = y2 - y1;
  //   if (bw <= 2 || bh <= 2) {
  //     return PotholeDepthAnalysis(
  //       box: box,
  //       depthCm: 3.5,
  //       roadRimLevel: 2.2,
  //       cavityFloor: 2.0,
  //       relativeDropPercent: 8.0,
  //       severity: 'Shallow',
  //       recommendedAction: 'Minor depression. Monitor during next inspection.',
  //     );
  //   }
  //
  //   // 1. Cavity Floor: sample inside the cavity box
  //   double cavitySum = 0.0;
  //   int cavityCount = 0;
  //   for (int y = y1; y <= y2; y++) {
  //     final int rowOffset = y * _inputWidth;
  //     for (int x = x1; x <= x2; x++) {
  //       cavitySum += depthMap[rowOffset + x];
  //       cavityCount++;
  //     }
  //   }
  //   final double cavityMean = cavityCount > 0 ? (cavitySum / cavityCount) : 0.0;
  //
  //   // 2. Road Rim Collar: sample outer perimeter collar (margin around box)
  //   final int margin = (_inputWidth * 0.035).round().clamp(8, 25);
  //   final int rx1 = math.max(0, x1 - margin);
  //   final int ry1 = math.max(0, y1 - margin);
  //   final int rx2 = math.min(_inputWidth - 1, x2 + margin);
  //   final int ry2 = math.min(_inputHeight - 1, y2 + margin);
  //
  //   double rimSum = 0.0;
  //   int rimCount = 0;
  //   for (int y = ry1; y <= ry2; y++) {
  //     final int rowOffset = y * _inputWidth;
  //     for (int x = rx1; x <= rx2; x++) {
  //       // Exclude cavity pixels
  //       if (x < x1 || x > x2 || y < y1 || y > y2) {
  //         rimSum += depthMap[rowOffset + x];
  //         rimCount++;
  //       }
  //     }
  //   }
  //   final double rimMean = rimCount > 0 ? (rimSum / rimCount) : cavityMean;
  //
  //   // Depth dip delta
  //   final double dip = (rimMean - cavityMean).abs();
  //
  //   // Metric depth in cm: dip * calibrationK clamped to realistic road depth
  //   final double rawDepthCm = (dip * calibrationK).clamp(2.5, 25.0);
  //   final double depthCm = double.parse(rawDepthCm.toStringAsFixed(1));
  //
  //   final double relativeDropPercent = rimMean > 0
  //       ? double.parse(((dip / rimMean) * 100).toStringAsFixed(1))
  //       : 0.0;
  //
  //   String severity;
  //   String action;
  //   if (depthCm >= 10.0) {
  //     severity = 'Critical';
  //     action =
  //         'High rim impact danger. Full-depth milling and asphalt patch required urgently.';
  //   } else if (depthCm >= 5.5) {
  //     severity = 'Moderate';
  //     action =
  //         'Medium tire hazard. Cold-mix patching and compaction recommended.';
  //   } else {
  //     severity = 'Shallow';
  //     action =
  //         'Surface depression. Seal with asphalt emulsion to prevent water penetration.';
  //   }
  //
  //   return PotholeDepthAnalysis(
  //     box: box,
  //     depthCm: depthCm,
  //     roadRimLevel: double.parse(rimMean.toStringAsFixed(2)),
  //     cavityFloor: double.parse(cavityMean.toStringAsFixed(2)),
  //     relativeDropPercent: relativeDropPercent,
  //     severity: severity,
  //     recommendedAction: action,
  //   );
  // }


  /// Upgraded geometric analysis: cancels camera pitch via row-wise rim interpolation
  /// and finds true cavity floor using percentile filtering instead of box averaging.
  PotholeDepthAnalysis _calculatePotholeDepthAnalysis(
      Float32List depthMap,
      Rect box,
      double globalMin,
      double globalRange,
      ) {
    final int x1 = (box.left * _inputWidth).clamp(0, _inputWidth - 1).toInt();
    final int y1 = (box.top * _inputHeight).clamp(0, _inputHeight - 1).toInt();
    final int x2 = (box.right * _inputWidth).clamp(0, _inputWidth - 1).toInt();
    final int y2 = (box.bottom * _inputHeight).clamp(0, _inputHeight - 1).toInt();

    final int bw = x2 - x1;
    final int bh = y2 - y1;
    if (bw <= 4 || bh <= 4) {
      return PotholeDepthAnalysis(
        box: box,
        depthCm: 3.0,
        roadRimLevel: 0.5,
        cavityFloor: 0.45,
        relativeDropPercent: 5.0,
        severity: 'Shallow',
        recommendedAction: 'Minor depression. Monitor during next inspection.',
      );
    }

    final int margin = (_inputWidth * 0.035).round().clamp(8, 25);
    final int rx1 = math.max(0, x1 - margin);
    final int rx2 = math.min(_inputWidth - 1, x2 + margin);

    List<double> residuals = [];
    double rimSum = 0.0;
    int validRows = 0;

    // Scan row-by-row to eliminate vertical camera pitch gradient
    for (int y = y1; y <= y2; y++) {
      final int rowOffset = y * _inputWidth;

      // 1. Sample left and right road rim on the EXACT same horizontal line (same distance from lens)
      double rowRimSum = 0.0;
      int rowRimCount = 0;

      for (int x = rx1; x < x1; x++) {
        rowRimSum += (depthMap[rowOffset + x] - globalMin) / globalRange;
        rowRimCount++;
      }
      for (int x = x2 + 1; x <= rx2; x++) {
        rowRimSum += (depthMap[rowOffset + x] - globalMin) / globalRange;
        rowRimCount++;
      }

      if (rowRimCount == 0) continue;
      final double expectedRoadDisparity = rowRimSum / rowRimCount;
      rimSum += expectedRoadDisparity;
      validRows++;

      // 2. Focus on the inner 70% of the box width to ignore flat bounding-box corners
      final int innerPad = (bw * 0.15).round();
      for (int x = x1 + innerPad; x <= x2 - innerPad; x++) {
        final double normVal = (depthMap[rowOffset + x] - globalMin) / globalRange;
        // In disparity (inverse depth), road rim is closer (higher) than cavity floor (lower).
        // A positive drop means the pixel is recessed deeper than the surrounding road row.
        final double drop = expectedRoadDisparity - normVal;
        if (drop > 0) {
          residuals.add(drop);
        }
      }
    }

    if (residuals.isEmpty || validRows == 0) {
      return PotholeDepthAnalysis(
        box: box,
        depthCm: 2.5,
        roadRimLevel: 0.5,
        cavityFloor: 0.5,
        relativeDropPercent: 0.0,
        severity: 'Shallow',
        recommendedAction: 'Surface anomaly with negligible vertical drop.',
      );
    }

    // 3. Sort drops and take the 85th percentile (true deepest cavity floor without outlier noise)
    residuals.sort();
    final int p85Index = ((residuals.length - 1) * 0.85).round();
    final double dip = residuals[p85Index];

    final double rimMean = rimSum / validRows;
    final double cavityFloor = (rimMean - dip).clamp(0.0, 1.0);

    // 4. Perspective distance compensation: potholes higher up in the frame (smaller box.bottom)
    // are further away and appear compressed in disparity space.
    final double perspectiveScale = (1.3 - (box.bottom * 0.5)).clamp(0.8, 1.4);

    // Adjusted calibrationK for normalized [0..1] disparity drops (typically ~85.0 - 110.0)
    const double normalizedK = 95.0;
    final double rawDepthCm = (dip * normalizedK * perspectiveScale).clamp(2.5, 25.0);
    final double depthCm = double.parse(rawDepthCm.toStringAsFixed(1));

    final double relativeDropPercent = rimMean > 1e-4
        ? double.parse(((dip / rimMean) * 100).toStringAsFixed(1))
        : 0.0;

    String severity;
    String action;
    if (depthCm >= 10.0) {
      severity = 'Critical';
      action = 'High rim impact danger. Full-depth milling and asphalt patch required urgently.';
    } else if (depthCm >= 5.5) {
      severity = 'Moderate';
      action = 'Medium tire hazard. Cold-mix patching and compaction recommended.';
    } else {
      severity = 'Shallow';
      action = 'Surface depression. Seal with asphalt emulsion to prevent water penetration.';
    }

    return PotholeDepthAnalysis(
      box: box,
      depthCm: depthCm,
      roadRimLevel: double.parse(rimMean.toStringAsFixed(2)),
      cavityFloor: double.parse(cavityFloor.toStringAsFixed(2)),
      relativeDropPercent: relativeDropPercent,
      severity: severity,
      recommendedAction: action,
    );
  }
  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isInitialized = false;
  }
}

// Global backward-compatibility singleton reference
typedef MidasDepthEstimator = DepthAnythingEstimator;

class _DepthPreprocessParams {
  final String imagePath;
  final int targetWidth;
  final int targetHeight;
  final List<double> mean;
  final List<double> std;

  const _DepthPreprocessParams({
    required this.imagePath,
    required this.targetWidth,
    required this.targetHeight,
    required this.mean,
    required this.std,
  });
}

Float32List? _preprocessDepthImageWorker(_DepthPreprocessParams params) {
  try {
    final file = File(params.imagePath);
    if (!file.existsSync()) return null;
    final bytes = file.readAsBytesSync();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;

    final oriented = img.bakeOrientation(decoded);
    final resized = img.copyResize(
      oriented,
      width: params.targetWidth,
      height: params.targetHeight,
      interpolation: img.Interpolation.linear,
    );

    final int targetW = params.targetWidth;
    final int targetH = params.targetHeight;
    final mean = params.mean;
    final std = params.std;

    final inputBuffer = Float32List(1 * targetW * targetH * 3);
    int idx = 0;
    for (int y = 0; y < targetH; y++) {
      for (int x = 0; x < targetW; x++) {
        final pixel = resized.getPixel(x, y);
        inputBuffer[idx++] = (pixel.rNormalized.toDouble() - mean[0]) / std[0];
        inputBuffer[idx++] = (pixel.gNormalized.toDouble() - mean[1]) / std[1];
        inputBuffer[idx++] = (pixel.bNormalized.toDouble() - mean[2]) / std[2];
      }
    }

    return inputBuffer;
  } catch (e) {
    debugPrint('_preprocessDepthImageWorker error: $e');
    return null;
  }
}

class _HeatmapRenderParams {
  final Float32List depthMap;
  final int width;
  final int height;
  final double minVal;
  final double range;

  const _HeatmapRenderParams({
    required this.depthMap,
    required this.width,
    required this.height,
    required this.minVal,
    required this.range,
  });
}

Uint8List? _renderHeatmapWorker(_HeatmapRenderParams params) {
  try {
    // Generate 259x259 or width x height heatmap
    final step = params.width > 300 ? 2 : 1;
    final outW = params.width ~/ step;
    final outH = params.height ~/ step;

    final depthImg = img.Image(width: outW, height: outH);
    final depthMap = params.depthMap;
    final minVal = params.minVal;
    final range = params.range;
    final origW = params.width;

    for (int y = 0; y < outH; y++) {
      final srcY = y * step;
      final rowOffset = srcY * origW;
      for (int x = 0; x < outW; x++) {
        final srcX = x * step;
        final val = depthMap[rowOffset + srcX];
        final double t = ((val - minVal) / range).clamp(0.0, 1.0);
        final (r, g, b) = _disparityToRgb(t);
        depthImg.setPixelRgb(x, y, r, g, b);
      }
    }

    return Uint8List.fromList(img.encodePng(depthImg));
  } catch (e) {
    debugPrint('_renderHeatmapWorker error: $e');
    return null;
  }
}

(int, int, int) _disparityToRgb(double t) {
  t = t.clamp(0.0, 1.0);
  int r, g, b;
  if (t < 0.25) {
    final f = t / 0.25;
    r = (25 * (1 - f) + 15 * f).toInt();
    g = (10 * (1 - f) + 70 * f).toInt();
    b = (90 * (1 - f) + 225 * f).toInt();
  } else if (t < 0.50) {
    final f = (t - 0.25) / 0.25;
    r = (15 * (1 - f) + 20 * f).toInt();
    g = (70 * (1 - f) + 200 * f).toInt();
    b = (225 * (1 - f) + 120 * f).toInt();
  } else if (t < 0.75) {
    final f = (t - 0.50) / 0.25;
    r = (20 * (1 - f) + 250 * f).toInt();
    g = (200 * (1 - f) + 185 * f).toInt();
    b = (120 * (1 - f) + 20 * f).toInt();
  } else {
    final f = (t - 0.75) / 0.25;
    r = (250 * (1 - f) + 235 * f).toInt();
    g = (185 * (1 - f) + 35 * f).toInt();
    b = (20 * (1 - f) + 65 * f).toInt();
  }
  return (r, g, b);
}
