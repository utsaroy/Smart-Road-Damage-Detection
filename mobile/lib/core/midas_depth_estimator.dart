import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

/// Depth estimation service using midas_small.tflite (256x256).
/// Runs on-demand when potholes are detected to estimate relative cavity depth.
class MidasDepthEstimator {
  static final MidasDepthEstimator instance = MidasDepthEstimator._internal();
  MidasDepthEstimator._internal();

  static const String modelAssetPath = 'assets/models/midas_small.tflite';

  Interpreter? _interpreter;
  bool _isInitialized = false;
  bool _isInitializing = false;
  String? _initError;

  // ImageNet normalization constants for MiDaS
  static const List<double> mean = [0.485, 0.456, 0.406];
  static const List<double> std = [0.229, 0.224, 0.225];

  static const int inputWidth = 256;
  static const int inputHeight = 256;

  bool get isLoaded => _isInitialized && _interpreter != null;
  String? get initError => _initError;

  /// Initializes the MiDaS depth model from assets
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

    try {
      final options = InterpreterOptions()..threads = 3;
      debugPrint('[MidasDepthEstimator] Loading model from $modelAssetPath...');
      _interpreter = await Interpreter.fromAsset(modelAssetPath, options: options);
      _isInitialized = true;
      _isInitializing = false;
      debugPrint('[MidasDepthEstimator] Model successfully loaded!');
      return true;
    } catch (e, stack) {
      _initError = e.toString();
      _isInitialized = false;
      _isInitializing = false;
      debugPrint('[MidasDepthEstimator] Error loading model: $e\n$stack');
      return false;
    }
  }

  /// Runs depth estimation on a captured image and computes the cavity depth
  /// (in centimeters) for the provided bounding boxes.
  ///
  /// Pipeline:
  /// 1. Preprocesses image to 256x256 with standard-scaling:
  ///    pixel_norm = (RGB / 255.0 - mean) / std
  /// 2. Executes midas_small.tflite -> produces 256x256 dense depth map.
  /// 3. For each box:
  ///    Samples Road Rim Level vs Cavity Floor:
  ///    Δ Depth = Road Rim Level - Cavity Floor
  ///    Maps relative drop to realistic physical depth (cm).
  Future<Map<Rect, double>> estimatePotholeDepths({
    required File imageFile,
    required List<Rect> potholeBoxes,
  }) async {
    if (potholeBoxes.isEmpty) return {};

    final loaded = await initialize();
    if (!loaded || _interpreter == null) {
      debugPrint('[MidasDepthEstimator] Interpreter not ready, skipping depth estimation');
      return {};
    }

    try {
      final bytes = await imageFile.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return {};

      final oriented = img.bakeOrientation(decoded);
      final resized = img.copyResize(oriented, width: inputWidth, height: inputHeight);

      // Preprocess: Standard-scaled Float32List [1, 256, 256, 3]
      final inputBuffer = Float32List(1 * inputWidth * inputHeight * 3);
      int idx = 0;
      for (int y = 0; y < inputHeight; y++) {
        for (int x = 0; x < inputWidth; x++) {
          final pixel = resized.getPixel(x, y);
          final double r = pixel.rNormalized.toDouble();
          final double g = pixel.gNormalized.toDouble();
          final double b = pixel.bNormalized.toDouble();

          inputBuffer[idx++] = (r - mean[0]) / std[0];
          inputBuffer[idx++] = (g - mean[1]) / std[1];
          inputBuffer[idx++] = (b - mean[2]) / std[2];
        }
      }

      // Output buffer: [1, 256, 256, 1]
      final outputBuffer = Float32List(1 * inputWidth * inputHeight * 1);

      // Execute MiDaS
      _interpreter!.run(inputBuffer.buffer, outputBuffer.buffer);

      // Sample depth for each pothole bounding box
      final results = <Rect, double>{};
      for (final box in potholeBoxes) {
        final depthCm = _calculatePotholeDepth(outputBuffer, box);
        results[box] = depthCm;
      }

      return results;
    } catch (e, stack) {
      debugPrint('[MidasDepthEstimator] Depth estimation failed: $e\n$stack');
      return {};
    }
  }

  /// Samples relative depth inside bounding box vs surrounding road rim.
  /// Δ Depth = Road Rim Level - Cavity Floor
  double _calculatePotholeDepth(Float32List depthMap, Rect box) {
    // Map normalized box [0..1] to 256x256 pixel coordinates
    final int bx1 = (box.left * inputWidth).clamp(0, inputWidth - 1).toInt();
    final int by1 = (box.top * inputHeight).clamp(0, inputHeight - 1).toInt();
    final int bx2 = (box.right * inputWidth).clamp(0, inputWidth - 1).toInt();
    final int by2 = (box.bottom * inputHeight).clamp(0, inputHeight - 1).toInt();

    final int bw = bx2 - bx1;
    final int bh = by2 - by1;
    if (bw <= 2 || bh <= 2) return 3.5;

    // 1. Cavity Floor: sample inner 70% core of the box (avoiding rim slope)
    final int cx1 = (bx1 + bw * 0.15).toInt().clamp(0, inputWidth - 1);
    final int cx2 = (bx2 - bw * 0.15).toInt().clamp(cx1 + 1, inputWidth);
    final int cy1 = (by1 + bh * 0.15).toInt().clamp(0, inputHeight - 1);
    final int cy2 = (by2 - bh * 0.15).toInt().clamp(cy1 + 1, inputHeight);

    final List<double> innerValues = [];
    for (int y = cy1; y < cy2; y++) {
      final int rowOffset = y * inputWidth;
      for (int x = cx1; x < cx2; x++) {
        innerValues.add(depthMap[rowOffset + x]);
      }
    }

    if (innerValues.isEmpty) return 3.5;
    innerValues.sort();
    // 20th percentile represents deep cavity floor (lower disparity in MiDaS)
    final int floorIndex = (innerValues.length * 0.20).clamp(0, innerValues.length - 1).toInt();
    final double cavityFloor = innerValues[floorIndex];

    // 2. Road Rim Level: sample outer band surrounding the box (25% expansion)
    final int rx1 = math.max(0, (bx1 - bw * 0.25).toInt());
    final int rx2 = math.min(inputWidth - 1, (bx2 + bw * 0.25).toInt());
    final int ry1 = math.max(0, (by1 - bh * 0.25).toInt());
    final int ry2 = math.min(inputHeight - 1, (by2 + bh * 0.25).toInt());

    final List<double> rimValues = [];
    for (int y = ry1; y <= ry2; y++) {
      final int rowOffset = y * inputWidth;
      for (int x = rx1; x <= rx2; x++) {
        // Exclude inside of the pothole box
        if (x >= bx1 && x <= bx2 && y >= by1 && y <= by2) continue;
        rimValues.add(depthMap[rowOffset + x]);
      }
    }

    if (rimValues.isEmpty) return 3.5;
    rimValues.sort();
    // Median of surrounding rim represents baseline road surface level
    final double roadRimLevel = rimValues[rimValues.length ~/ 2];

    // Δ Depth = Road Rim Level - Cavity Floor
    final double delta = roadRimLevel - cavityFloor;

    if (delta > 0 && roadRimLevel > 0) {
      final double relativeDrop = delta / roadRimLevel;
      // Physical scale: typical road potholes range 3.0cm - 18.0cm
      final double depthCm = (relativeDrop * 45.0).clamp(2.5, 25.0);
      return double.parse(depthCm.toStringAsFixed(1));
    }

    // Default shallow minimum
    return 2.5;
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isInitialized = false;
  }
}
