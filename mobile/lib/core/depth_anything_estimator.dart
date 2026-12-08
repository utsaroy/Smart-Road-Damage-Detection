import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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

/// Monocular depth estimation service powered by Depth Anything V2 (518x518).
/// Runs on-demand when potholes are detected to estimate relative cavity depth
/// and generate a 2D colorized disparity relief map.
class DepthAnythingEstimator {
  static final DepthAnythingEstimator instance =
      DepthAnythingEstimator._internal();
  DepthAnythingEstimator._internal();

  static const String primaryModelPath =
      'assets/models/depth_anything_v2.tflite';

  /// Empirically chosen scale factor converting normalized [0..1] disparity drops to cm.
  static const double normalizedK = 95.0;

  Interpreter? _interpreter;
  bool _isInitialized = false;
  bool _isInitializing = false;
  String? _initError;
  String? _cachedModelPath;
  String _activeModelName = 'Depth Anything V2';

  int _inputWidth = 518;
  int _inputHeight = 518;

  // ImageNet normalization constants
  static const List<double> mean = [0.485, 0.456, 0.406];
  static const List<double> std = [0.229, 0.224, 0.225];

  bool get isLoaded => _isInitialized && _interpreter != null;
  String? get initError => _initError;
  String get activeModelName => _activeModelName;

  /// Initializes Depth Anything V2 interpreter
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

    final options = InterpreterOptions()..threads = 4;

    try {
      debugPrint(
          '[DepthAnythingEstimator] Initializing primary model from $primaryModelPath...');
      _interpreter =
          await Interpreter.fromAsset(primaryModelPath, options: options);
      _activeModelName = 'Depth Anything V2';
      _inputWidth = 518;
      _inputHeight = 518;

      // Cache model to application directory for isolate background execution
      try {
        final appDir = await getApplicationDocumentsDirectory();
        final modelDir = Directory(p.join(appDir.path, 'models'));
        if (!modelDir.existsSync()) modelDir.createSync(recursive: true);
        final cached = File(p.join(modelDir.path, 'depth_anything_v2.tflite'));
        if (!cached.existsSync() || cached.lengthSync() < 1000) {
          final data = await rootBundle.load(primaryModelPath);
          await cached.writeAsBytes(data.buffer.asUint8List(), flush: true);
        }
        _cachedModelPath = cached.path;
      } catch (cacheErr) {
        debugPrint('[DepthAnythingEstimator] Cache model to disk: $cacheErr');
      }

      _isInitialized = true;
      _isInitializing = false;
      debugPrint('[DepthAnythingEstimator] Depth Anything V2 loaded (518x518)!');
      return true;
    } catch (e, stack) {
      _initError = e.toString();
      _isInitialized = false;
      _isInitializing = false;
      debugPrint(
          '[DepthAnythingEstimator] Depth Anything V2 failed to initialize: $e\n$stack');
      return false;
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

      // 2. Multi-threaded LiteRT inference (offloaded to background isolate thread to eliminate UI freezing)
      Float32List? outputBuffer;
      if (_cachedModelPath != null && File(_cachedModelPath!).existsSync()) {
        try {
          outputBuffer = await compute(
            _depthInferenceWorker,
            _DepthInferenceParams(
              modelPath: _cachedModelPath!,
              inputBuffer: inputBuffer,
              outputSize: 1 * _inputWidth * _inputHeight * 1,
            ),
          );
        } catch (isoErr) {
          debugPrint(
              '[DepthAnythingEstimator] Background isolate inference fallback: $isoErr');
        }
      }

      // Fallback to main interpreter if isolate worker is unavailable
      if (outputBuffer == null) {
        outputBuffer = Float32List(1 * _inputWidth * _inputHeight * 1);
        _interpreter!.run(inputBuffer.buffer, outputBuffer.buffer);
      }

      // 3. Compute finite min and max disparity for normalization and color rendering
      double minVal = double.infinity;
      double maxVal = -double.infinity;
      for (int i = 0; i < outputBuffer.length; i++) {
        final v = outputBuffer[i];
        if (!v.isFinite) continue;
        if (v < minVal) minVal = v;
        if (v > maxVal) maxVal = v;
      }
      if (!minVal.isFinite || !maxVal.isFinite) {
        debugPrint('[DepthAnythingEstimator] Non-finite model output.');
        return null;
      }
      final double range =
          (maxVal - minVal) > 1e-5 ? (maxVal - minVal) : 1.0;

      // 4. Offload heatmap PNG rendering & compression to isolate using OpenCV INFERNO colormap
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

      // 5. Sample depth analysis for each pothole bounding box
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

  /// Analyzes a single pothole normalized bounding box on a raw depth disparity buffer.
  @visibleForTesting
  PotholeDepthAnalysis calculatePotholeDepthAnalysisForTest(
    Float32List depthMap,
    Rect box,
    double globalMin,
    double globalRange,
  ) =>
      _calculatePotholeDepthAnalysis(depthMap, box, globalMin, globalRange);

  /// Renders a PNG heatmap from a raw depth disparity buffer (exposed for unit tests).
  @visibleForTesting
  static Uint8List? renderHeatmapBytesForTest(
    Float32List depthMap, {
    int width = 518,
    int height = 518,
  }) =>
      _renderHeatmapWorker(
        _HeatmapRenderParams(
          depthMap: depthMap,
          width: width,
          height: height,
          minVal: 0.0,
          range: 1.0,
        ),
      );

  /// Upgraded geometric analysis: cancels camera pitch via row-wise rim interpolation
  /// and finds true cavity floor using percentile filtering instead of box averaging.
  PotholeDepthAnalysis _calculatePotholeDepthAnalysis(
    Float32List depthMap,
    Rect box,
    double globalMin,
    double globalRange,
  ) {
    final safeRange = globalRange > 1e-5 ? globalRange : 1.0;
    if (depthMap.length < _inputWidth * _inputHeight) {
      return PotholeDepthAnalysis(
        box: box,
        depthCm: 0.0,
        roadRimLevel: 0.5,
        cavityFloor: 0.5,
        relativeDropPercent: 0.0,
        severity: 'Shallow',
        recommendedAction: 'Insufficient depth buffer data.',
      );
    }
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

    // Fallback vertical rim reference if box touches both horizontal frame edges
    double fallbackTopBottomRim = 0.0;
    int fallbackRimCount = 0;
    final int ry1 = math.max(0, y1 - margin);
    final int ry2 = math.min(_inputHeight - 1, y2 + margin);
    for (int y in [for (int r = ry1; r < y1; r++) r, for (int r = y2 + 1; r <= ry2; r++) r]) {
      final int rowOffset = y * _inputWidth;
      for (int x = x1; x <= x2; x += 2) {
        final raw = depthMap[rowOffset + x];
        if (!raw.isFinite) continue;
        fallbackTopBottomRim += (raw - globalMin) / safeRange;
        fallbackRimCount++;
      }
    }
    final double? verticalFallbackRim = fallbackRimCount > 0
        ? (fallbackTopBottomRim / fallbackRimCount)
        : null;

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
        final raw = depthMap[rowOffset + x];
        if (!raw.isFinite) continue;
        rowRimSum += (raw - globalMin) / safeRange;
        rowRimCount++;
      }
      for (int x = x2 + 1; x <= rx2; x++) {
        final raw = depthMap[rowOffset + x];
        if (!raw.isFinite) continue;
        rowRimSum += (raw - globalMin) / safeRange;
        rowRimCount++;
      }

      double expectedRoadDisparity;
      if (rowRimCount > 0) {
        expectedRoadDisparity = rowRimSum / rowRimCount;
      } else if (verticalFallbackRim != null) {
        expectedRoadDisparity = verticalFallbackRim;
      } else {
        continue;
      }
      rimSum += expectedRoadDisparity;
      validRows++;

      // 2. Focus on the inner 70% of the box width to ignore flat bounding-box corners
      final int innerPad = (bw * 0.15).round();
      for (int x = x1 + innerPad; x <= x2 - innerPad; x++) {
        final raw = depthMap[rowOffset + x];
        if (!raw.isFinite) continue;
        final double normVal = (raw - globalMin) / safeRange;
        // Include non-positive samples at 0.0 so minor sensor jitter on flat roads doesn't inflate 85th pct
        final double drop = math.max(0.0, expectedRoadDisparity - normVal);
        residuals.add(drop);
      }
    }

    if (residuals.isEmpty || validRows == 0) {
      return PotholeDepthAnalysis(
        box: box,
        depthCm: 0.0,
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
    if (dip <= 0.005) {
      return PotholeDepthAnalysis(
        box: box,
        depthCm: 0.0,
        roadRimLevel: double.parse(rimMean.toStringAsFixed(2)),
        cavityFloor: double.parse(rimMean.toStringAsFixed(2)),
        relativeDropPercent: 0.0,
        severity: 'Shallow',
        recommendedAction: 'Surface anomaly with negligible vertical drop.',
      );
    }

    final double cavityFloor = (rimMean - dip).clamp(0.0, 1.0);

    // 4. Perspective distance compensation: potholes higher up in the frame (smaller box.bottom)
    // are further away and appear compressed in disparity space.
    final double perspectiveScale = (1.3 - (box.bottom * 0.5)).clamp(0.8, 1.4);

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

class _DepthInferenceParams {
  final String modelPath;
  final Float32List inputBuffer;
  final int outputSize;

  const _DepthInferenceParams({
    required this.modelPath,
    required this.inputBuffer,
    required this.outputSize,
  });
}

Float32List? _depthInferenceWorker(_DepthInferenceParams params) {
  Interpreter? interpreter;
  try {
    final options = InterpreterOptions()..threads = 4;
    interpreter =
        Interpreter.fromFile(File(params.modelPath), options: options);
    final output = Float32List(params.outputSize);
    interpreter.run(params.inputBuffer.buffer, output.buffer);
    return output;
  } catch (e) {
    debugPrint('_depthInferenceWorker isolate error: $e');
    return null;
  } finally {
    interpreter?.close();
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
    final depthMap = params.depthMap;
    if (depthMap.isEmpty || params.width <= 0 || params.height <= 0) {
      return null;
    }
    if (depthMap.length < params.width * params.height) return null;

    final step = params.width > 300 ? 2 : 1;
    final outW = params.width ~/ step;
    final outH = params.height ~/ step;
    if (outW <= 0 || outH <= 0) return null;

    final depthImg = img.Image(width: outW, height: outH);
    final origW = params.width;

    // Fast 2nd to 98th percentile contrast stretching over finite values
    final int sampleSize = math.min(depthMap.length, 2500);
    final int sampleInterval = math.max(1, depthMap.length ~/ sampleSize);
    final samplesList = <double>[];
    for (int i = 0; i < depthMap.length && samplesList.length < sampleSize; i += sampleInterval) {
      final s = depthMap[i];
      if (s.isFinite) samplesList.add(s);
    }
    if (samplesList.isEmpty) return null;
    samplesList.sort();
    final double robustMin = samplesList[(samplesList.length * 0.02).toInt()];
    final double robustMax =
        samplesList[math.min(samplesList.length - 1, (samplesList.length * 0.98).toInt())];
    final double robustRange =
        (robustMax - robustMin) > 1e-4 ? (robustMax - robustMin) : 1.0;

    for (int y = 0; y < outH; y++) {
      final srcY = y * step;
      final rowOffset = srcY * origW;
      for (int x = 0; x < outW; x++) {
        final srcX = x * step;
        final rawVal = depthMap[rowOffset + srcX];
        final val = rawVal.isFinite ? rawVal : robustMin;
        final double t = ((val - robustMin) / robustRange).clamp(0.0, 1.0);
        final int lutIndex = (t * 255.0).round().clamp(0, 255);
        final int color = _infernoLut[lutIndex];
        final int r = (color >> 16) & 0xFF;
        final int g = (color >> 8) & 0xFF;
        final int b = color & 0xFF;
        depthImg.setPixelRgb(x, y, r, g, b);
      }
    }

    return Uint8List.fromList(img.encodePng(depthImg));
  } catch (e) {
    debugPrint('_renderHeatmapWorker error: $e');
    return null;
  }
}

/// Official OpenCV COLORMAP_INFERNO 256-color lookup table
/// Identical to Python cv2.COLORMAP_INFERNO (Deep Purple -> Warm Red -> Bright Yellow)
const List<int> _infernoLut = [
  0xFF000004, 0xFF010005, 0xFF010106, 0xFF010108, 0xFF02010A, 0xFF02020C, 0xFF02020E, 0xFF030210,
  0xFF040312, 0xFF040314, 0xFF050417, 0xFF060419, 0xFF07051B, 0xFF08051D, 0xFF09061F, 0xFF0A0722,
  0xFF0B0724, 0xFF0C0826, 0xFF0D0829, 0xFF0E092B, 0xFF10092D, 0xFF110A30, 0xFF120A32, 0xFF140B34,
  0xFF150B37, 0xFF160B39, 0xFF180C3C, 0xFF190C3E, 0xFF1B0C41, 0xFF1C0C43, 0xFF1E0C45, 0xFF1F0C48,
  0xFF210C4A, 0xFF230C4C, 0xFF240C4F, 0xFF260C51, 0xFF280B53, 0xFF290B55, 0xFF2B0B57, 0xFF2D0B59,
  0xFF2F0A5B, 0xFF310A5C, 0xFF320A5E, 0xFF340A5F, 0xFF360961, 0xFF380962, 0xFF390963, 0xFF3B0964,
  0xFF3D0965, 0xFF3E0966, 0xFF400A67, 0xFF420A68, 0xFF440A68, 0xFF450A69, 0xFF470B6A, 0xFF490B6A,
  0xFF4A0C6B, 0xFF4C0C6B, 0xFF4D0D6C, 0xFF4F0D6C, 0xFF510E6C, 0xFF520E6D, 0xFF540F6D, 0xFF550F6D,
  0xFF57106E, 0xFF59106E, 0xFF5A116E, 0xFF5C126E, 0xFF5D126E, 0xFF5F136E, 0xFF61136E, 0xFF62146E,
  0xFF64156E, 0xFF65156E, 0xFF67166E, 0xFF69166E, 0xFF6A176E, 0xFF6C186E, 0xFF6D186E, 0xFF6F196E,
  0xFF71196E, 0xFF721A6E, 0xFF741A6E, 0xFF751B6E, 0xFF771C6D, 0xFF781C6D, 0xFF7A1D6D, 0xFF7C1D6D,
  0xFF7D1E6D, 0xFF7F1E6C, 0xFF801F6C, 0xFF82206C, 0xFF84206B, 0xFF85216B, 0xFF87216B, 0xFF88226A,
  0xFF8A226A, 0xFF8C2369, 0xFF8D2369, 0xFF8F2469, 0xFF902568, 0xFF922568, 0xFF932667, 0xFF952667,
  0xFF972766, 0xFF982766, 0xFF9A2865, 0xFF9B2964, 0xFF9D2964, 0xFF9F2A63, 0xFFA02A63, 0xFFA22B62,
  0xFFA32C61, 0xFFA52C60, 0xFFA62D60, 0xFFA82E5F, 0xFFA92E5E, 0xFFAB2F5E, 0xFFAD305D, 0xFFAE305C,
  0xFFB0315B, 0xFFB1325A, 0xFFB3325A, 0xFFB43359, 0xFFB63458, 0xFFB73557, 0xFFB93556, 0xFFBA3655,
  0xFFBC3754, 0xFFBD3853, 0xFFBF3952, 0xFFC03A51, 0xFFC13A50, 0xFFC33B4F, 0xFFC43C4E, 0xFFC63D4D,
  0xFFC73E4C, 0xFFC83F4B, 0xFFCA404A, 0xFFCB4149, 0xFFCC4248, 0xFFCE4347, 0xFFCF4446, 0xFFD04545,
  0xFFD24644, 0xFFD34743, 0xFFD44842, 0xFFD54A41, 0xFFD74B3F, 0xFFD84C3E, 0xFFD94D3D, 0xFFDA4E3C,
  0xFFDB503B, 0xFFDD513A, 0xFFDE5238, 0xFFDF5337, 0xFFE05536, 0xFFE15635, 0xFFE25734, 0xFFE35933,
  0xFFE45A31, 0xFFE55C30, 0xFFE65D2F, 0xFFE75E2E, 0xFFE8602D, 0xFFE9612B, 0xFFEA632A, 0xFFEB6429,
  0xFFEB6628, 0xFFEC6726, 0xFFED6925, 0xFFEE6A24, 0xFFEF6C23, 0xFFEF6E21, 0xFFF06F20, 0xFFF1711F,
  0xFFF1731D, 0xFFF2741C, 0xFFF3761B, 0xFFF37819, 0xFFF47918, 0xFFF57B17, 0xFFF57D15, 0xFFF67E14,
  0xFFF68013, 0xFFF78212, 0xFFF78410, 0xFFF8850F, 0xFFF8870E, 0xFFF8890C, 0xFFF98B0B, 0xFFF98C0A,
  0xFFF98E09, 0xFFFA9008, 0xFFFA9207, 0xFFFA9407, 0xFFFB9606, 0xFFFB9706, 0xFFFB9906, 0xFFFB9B06,
  0xFFFB9D07, 0xFFFC9F07, 0xFFFCA108, 0xFFFCA309, 0xFFFCA50A, 0xFFFCA60C, 0xFFFCA80D, 0xFFFCAA0F,
  0xFFFCAC11, 0xFFFCAE12, 0xFFFCB014, 0xFFFCB216, 0xFFFCB418, 0xFFFBB61A, 0xFFFBB81D, 0xFFFBBA1F,
  0xFFFBBC21, 0xFFFBBE23, 0xFFFAC026, 0xFFFAC228, 0xFFFAC42A, 0xFFFAC62D, 0xFFF9C72F, 0xFFF9C932,
  0xFFF9CB35, 0xFFF8CD37, 0xFFF8CF3A, 0xFFF7D13D, 0xFFF7D340, 0xFFF6D543, 0xFFF6D746, 0xFFF5D949,
  0xFFF5DB4C, 0xFFF4DD4F, 0xFFF4DF53, 0xFFF4E156, 0xFFF3E35A, 0xFFF3E55D, 0xFFF2E661, 0xFFF2E865,
  0xFFF2EA69, 0xFFF1EC6D, 0xFFF1ED71, 0xFFF1EF75, 0xFFF1F179, 0xFFF2F27D, 0xFFF2F482, 0xFFF3F586,
  0xFFF3F68A, 0xFFF4F88E, 0xFFF5F992, 0xFFF6FA96, 0xFFF8FB9A, 0xFFF9FC9D, 0xFFFAFDA1, 0xFFFCFFA4,
];
