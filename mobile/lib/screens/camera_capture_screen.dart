import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../core/models.dart';
import '../core/report_repository.dart';
import '../core/detection_service.dart';
import '../core/sync_service.dart';
import '../core/locale_service.dart';
import '../core/hazard_matcher.dart';
import '../widgets/report_image.dart';
import '../widgets/depth_analysis_view.dart';

/// Full-screen in-app camera capture and AI scanner HUD.
class CameraCaptureScreen extends StatefulWidget {
  const CameraCaptureScreen({super.key});

  @override
  State<CameraCaptureScreen> createState() => _CameraCaptureScreenState();
}

class _CameraCaptureScreenState extends State<CameraCaptureScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  List<CameraDescription> _cameras = [];
  int _selectedCameraIndex = 0;
  bool _isInitializing = true;
  bool _isSwitchingCamera = false;
  bool _isCapturing = false;
  bool _isTorchOn = false;
  String? _initError;
  String _statusMessage = 'Processing Frame...';
  String _subStatusMessage = 'Inspecting road surface for damage...';
  String? _capturedImagePath;
  Offset? _focusPointScreen;
  Timer? _focusHideTimer;
  bool _isExiting = false;
  bool _isStoppingController = false;
  Future<void>? _setupLock;
  Future<void>? _inFlightInitFuture;
  Future<XFile>? _inFlightCaptureFuture;

  bool get _hasFlash {
    if (_cameras.isEmpty || _selectedCameraIndex >= _cameras.length) return false;
    return _cameras[_selectedCameraIndex].lensDirection ==
        CameraLensDirection.back;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCameras();
  }

  Future<void> _initCameras() async {
    try {
      _cameras = await availableCameras();
      if (!mounted || _isExiting) return;
      if (_cameras.isEmpty) {
        setState(() {
          _isInitializing = false;
          _initError = 'No camera found on this device.';
        });
        return;
      }

      // Default to primary back-facing road camera
      _selectedCameraIndex = _cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
      );
      if (_selectedCameraIndex == -1) _selectedCameraIndex = 0;

      await _setupController(_cameras[_selectedCameraIndex]);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _initError = 'Could not access camera: $e';
        });
      }
    }
  }

  Future<void> _disposeControllerSafely(CameraController? ctrl) async {
    if (ctrl == null) return;
    if (_inFlightInitFuture != null) {
      try {
        await _inFlightInitFuture!.timeout(const Duration(seconds: 4));
      } catch (_) {}
    }
    if (_inFlightCaptureFuture != null) {
      try {
        await _inFlightCaptureFuture!.timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
    if (_isTorchOn && ctrl.value.isInitialized) {
      try {
        await ctrl.setFlashMode(FlashMode.off);
      } catch (_) {}
    }
    try {
      await ctrl.dispose();
    } catch (_) {}
  }

  Future<void> _popSafely([DetectionResult? result]) async {
    if (_isStoppingController) return;
    _isExiting = true;
    _isStoppingController = true;
    _focusHideTimer?.cancel();

    final ctrl = _controller;
    if (mounted) {
      setState(() {
        _controller = null;
        _isTorchOn = false;
        if (_inFlightCaptureFuture != null || _isCapturing) {
          _isCapturing = true;
          _statusMessage = 'Closing Camera...';
          _subStatusMessage = 'Finishing capture safely...';
        }
      });
    } else {
      _controller = null;
      _isTorchOn = false;
    }

    await _disposeControllerSafely(ctrl);

    if (mounted) {
      Navigator.of(context).pop(result);
    }
  }

  Future<void> _setupController(CameraDescription camera) async {
    if (_setupLock != null) {
      await _setupLock;
    }
    final completer = Completer<void>();
    _setupLock = completer.future;
    try {
      await _setupControllerImpl(camera);
    } finally {
      if (identical(_setupLock, completer.future)) {
        _setupLock = null;
      }
      if (!completer.isCompleted) {
        completer.complete();
      }
    }
  }

  Future<void> _setupControllerImpl(CameraDescription camera) async {
    if (!mounted || _isExiting) return;
    final prevController = _controller;

    if (mounted) {
      setState(() {
        _controller = null;
        _isTorchOn = false;
        _isInitializing = true;
        _initError = null;
      });
    } else {
      _controller = null;
      _isTorchOn = false;
    }

    await _disposeControllerSafely(prevController);
    if (!mounted || _isExiting) return;

    final controller = CameraController(
      camera,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    setState(() {
      _controller = controller;
      _isInitializing = true;
      _initError = null;
    });

    final initFuture = controller.initialize();
    _inFlightInitFuture = initFuture;
    try {
      await initFuture;
    } catch (e) {
      if (identical(_inFlightInitFuture, initFuture)) {
        _inFlightInitFuture = null;
      }
      if (!mounted || _isExiting) {
        await _disposeControllerSafely(controller);
        return;
      }
      setState(() {
        _isInitializing = false;
        _initError = 'Camera initialization failed: $e';
      });
      return;
    }

    if (identical(_inFlightInitFuture, initFuture)) {
      _inFlightInitFuture = null;
    }

    if (!mounted || _isExiting) {
      await _disposeControllerSafely(controller);
      return;
    }

    try {
      await controller.setFlashMode(FlashMode.off);
    } catch (_) {}

    if (mounted && !_isExiting) {
      setState(() {
        _isInitializing = false;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      final ctrl = _controller;
      _controller = null;
      _isTorchOn = false;
      unawaited(_disposeControllerSafely(ctrl));
    } else if (state == AppLifecycleState.resumed) {
      if (!_isExiting &&
          _capturedImagePath == null &&
          !_isCapturing &&
          _cameras.isNotEmpty &&
          _controller == null &&
          !_isSwitchingCamera &&
          _setupLock == null) {
        _setupController(_cameras[_selectedCameraIndex]);
      }
    }
  }

  @override
  void dispose() {
    _isExiting = true;
    _focusHideTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    final ctrl = _controller;
    _controller = null;
    _isTorchOn = false;
    unawaited(_disposeControllerSafely(ctrl));
    super.dispose();
  }

  Future<void> _toggleTorch() async {
    if (_isCapturing || _isExiting) return;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    if (!_hasFlash) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Flash is not supported on this camera.'),
          duration: Duration(seconds: 1),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    try {
      final nextState = !_isTorchOn;
      await controller.setFlashMode(
        nextState ? FlashMode.torch : FlashMode.off,
      );
      if (mounted) {
        setState(() => _isTorchOn = nextState);
        HapticFeedback.selectionClick();
      }
    } catch (e) {
      debugPrint('Error toggling torch: $e');
      if (mounted) {
        setState(() => _isTorchOn = false);
      }
    }
  }

  Future<void> _flipCamera() async {
    if (_isCapturing || _isSwitchingCamera) return;

    if (_cameras.length < 2) {
      HapticFeedback.selectionClick();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Single camera detected on device.'),
          duration: Duration(seconds: 1),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSwitchingCamera = true);
    HapticFeedback.selectionClick();

    try {
      if (_isTorchOn && _controller != null && _controller!.value.isInitialized) {
        try {
          await _controller!.setFlashMode(FlashMode.off);
        } catch (_) {}
      }
      if (mounted) {
        setState(() => _isTorchOn = false);
      }

      final nextIndex = (_selectedCameraIndex + 1) % _cameras.length;
      _selectedCameraIndex = nextIndex;
      await _setupController(_cameras[nextIndex]);
    } finally {
      if (mounted) {
        setState(() => _isSwitchingCamera = false);
      }
    }
  }

  Future<bool> _confirmQualityOrRetake(ImageQualityResult quality) async {
    if (quality.isAcceptable || !mounted) return true;
    final loc = LocaleService.instance;
    final String localizedReason;
    if (quality.isTooDark) {
      localizedReason = loc.isBangla
          ? 'ছবিটি অনেক অন্ধকার। ভালো আলোয় বা ফ্ল্যাশ চালু করে আবার তুলুন।'
          : quality.warningMessage!;
    } else if (quality.isOverexposed) {
      localizedReason = loc.isBangla
          ? 'অতিরিক্ত আলোর কারণে ছবি অস্পষ্ট হয়েছে।'
          : quality.warningMessage!;
    } else {
      localizedReason = loc.isBangla
          ? 'ছবিটি ঝাপসা দেখাচ্ছে। পরিষ্কার সনাক্তকরণের জন্য ক্যামেরা স্থির রেখে ফোকাস করুন।'
          : quality.warningMessage!;
    }

    final choice = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.blur_on_rounded, color: AppTheme.accentAmber),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                loc.isBangla ? 'ছবির মান কম' : 'Low Capture Quality',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          localizedReason,
          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              loc.isBangla ? 'তবুও বিশ্লেষণ করুন' : 'Analyze Anyway',
              style: const TextStyle(color: AppTheme.textMuted),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accentOrange,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(loc.isBangla ? 'আবার তুলুন' : 'Retake'),
          ),
        ],
      ),
    );
    return choice ?? false;
  }

  Future<void> _onViewfinderTap(
    TapDownDetails details,
    BoxConstraints constraints,
  ) async {
    final controller = _controller;
    if (_isCapturing ||
        _capturedImagePath != null ||
        controller == null ||
        !controller.value.isInitialized) {
      return;
    }

    final local = details.localPosition;
    final normX = (local.dx / math.max(1.0, constraints.maxWidth)).clamp(0.0, 1.0);
    final normY = (local.dy / math.max(1.0, constraints.maxHeight)).clamp(0.0, 1.0);

    setState(() => _focusPointScreen = local);
    HapticFeedback.selectionClick();
    _focusHideTimer?.cancel();
    _focusHideTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _focusPointScreen = null);
    });

    try {
      await controller.setFocusPoint(Offset(normX, normY));
      await controller.setExposurePoint(Offset(normX, normY));
    } catch (_) {
      // Some camera HALs do not support manual focus/exposure points
    }
  }

  Future<void> _runDetectionPipeline(
    String imagePath, {
    required String source,
  }) async {
    if (!mounted || _isExiting) return;
    final loc = LocaleService.instance;
    setState(() {
      _capturedImagePath = imagePath;
      _statusMessage = loc.isBangla
          ? 'ছবির মান যাচাই করা হচ্ছে...'
          : 'Checking Image Clarity...';
      _subStatusMessage = loc.isBangla
          ? 'আলো ও স্পষ্টতা পরীক্ষা করা হচ্ছে...'
          : 'Validating exposure and sharpness...';
    });

    final quality =
        await DetectionService.instance.assessCaptureQuality(imagePath);
    if (!mounted || _isExiting) return;
    if (!quality.isAcceptable) {
      final proceed = await _confirmQualityOrRetake(quality);
      if (!mounted || _isExiting) return;
      if (!proceed) {
        await _resetViewfinderState(loc);
        return;
      }
    }

    // Stage 1: Fast hazard detection (~100-150ms)
    setState(() {
      _capturedImagePath = imagePath;
      _statusMessage = loc.isBangla
          ? 'রাস্তার ক্ষতি সনাক্ত হচ্ছে...'
          : 'Detecting Road Hazards...';
      _subStatusMessage = loc.isBangla
          ? 'YOLOv8 নিউরাল নেটওয়ার্ক চলছে...'
          : 'Running YOLOv8 neural network...';
    });

    final initialResult = await DetectionService.instance.detectHazards(
      imagePath,
      source: source,
    );
    if (!mounted || _isExiting) return;

    if (initialResult.hasError) {
      await _resetViewfinderState(loc);
      if (mounted && !_isExiting) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              loc.isBangla
                  ? 'এআই সনাক্তকরণ ব্যর্থ হয়েছে। অনুগ্রহ করে আবার চেষ্টা করুন।'
                  : (initialResult.errorMessage ??
                      'Road AI detection failed. Please try again.'),
            ),
            backgroundColor: AppTheme.severityCritical,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    final report = initialResult.report;
    final potholeHazards = report.detections.where((d) {
      final l = d.label.toLowerCase();
      return l.contains('pothole') || l == 'd40';
    }).toList();

    DetectionResult finalResult = initialResult;
    final translatedType = loc.translateDamageType(report.damageType);

    if (potholeHazards.isNotEmpty) {
      setState(() {
        _statusMessage = loc.isBangla
            ? '$translatedType সনাক্ত হয়েছে!'
            : '${report.damageType} Detected!';
        _subStatusMessage = loc.isBangla
            ? 'Depth Anything V2 দিয়ে গর্তের গভীরতা নির্ণয় হচ্ছে...'
            : 'Estimating cavity depth with Depth Anything V2...';
      });
      HapticFeedback.lightImpact();

      await Future.delayed(const Duration(milliseconds: 350));
      if (!mounted || _isExiting) return;

      // Stage 2: Depth estimation on background isolate thread with camera paused
      finalResult =
          await DetectionService.instance.estimateDepthForReport(initialResult);
    } else if (report.detections.isNotEmpty) {
      setState(() {
        _statusMessage = loc.isBangla
            ? '$translatedType সনাক্ত হয়েছে!'
            : '${report.damageType} Detected!';
        _subStatusMessage = loc.isBangla
            ? 'ক্ষতির রিপোর্ট প্রস্তুত হচ্ছে...'
            : 'Finalizing hazard report...';
      });
      HapticFeedback.lightImpact();
      await Future.delayed(const Duration(milliseconds: 350));
    }

    if (!mounted || _isExiting) return;
    await _handlePostDetection(finalResult);
  }

  Future<void> _resetViewfinderState(LocaleService loc) async {
    if (!mounted || _isExiting) return;
    setState(() {
      _isCapturing = false;
      _capturedImagePath = null;
      _statusMessage = loc.isBangla ? 'রাস্তার দিকে ক্যামেরা ধরুন' : 'Point camera at road';
      _subStatusMessage = loc.isBangla
          ? 'ক্ষতি সনাক্তকরণের জন্য প্রস্তুত...'
          : 'Inspecting road surface for damage...';
    });
    try {
      await _controller?.resumePreview();
    } catch (_) {}
  }

  Future<void> _takePicture() async {
    if (_isCapturing || _isExiting) return;

    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isTakingPicture) return;

    try {
      // Safely ensure preview is active before taking next shot
      if (controller.value.isPreviewPaused) {
        try {
          await controller.resumePreview();
        } catch (_) {}
      }
      if (!mounted || _isExiting) return;

      setState(() {
        _isCapturing = true;
        _statusMessage = 'Capturing photo...';
        _subStatusMessage = 'Stabilizing sensor exposure...';
      });
      HapticFeedback.mediumImpact();

      final captureFuture = controller.takePicture();
      _inFlightCaptureFuture = captureFuture;
      final XFile photo;
      try {
        photo = await captureFuture;
      } finally {
        if (identical(_inFlightCaptureFuture, captureFuture)) {
          _inFlightCaptureFuture = null;
        }
      }
      if (!mounted || _isExiting) return;

      // Pause camera preview during AI inference & depth estimation to free GPU/thermal bandwidth.
      try {
        await controller.pausePreview();
      } catch (_) {}
      if (!mounted || _isExiting) return;

      await _runDetectionPipeline(photo.path, source: 'camera');
    } catch (e) {
      debugPrint('Error capturing/analyzing photo: $e');
      if (mounted && !_isExiting) {
        setState(() {
          _isCapturing = false;
          _capturedImagePath = null;
          _statusMessage = 'Point camera at road';
          _subStatusMessage = 'Inspecting road surface for damage...';
        });
        try {
          await _controller?.resumePreview();
        } catch (_) {}
        if (mounted && !_isExiting) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to analyze photo: $e'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Future<void> _pickFromGallery() async {
    if (_isCapturing || _isExiting) return;

    try {
      final path = await DetectionService.instance.pickGalleryPhoto();
      if (path != null && mounted && !_isExiting) {
        try {
          await _controller?.pausePreview();
        } catch (_) {}
        if (!mounted || _isExiting) return;
        setState(() {
          _isCapturing = true;
        });
        await _runDetectionPipeline(path, source: 'gallery');
      }
    } catch (e) {
      debugPrint('Error analyzing gallery image: $e');
      if (mounted && !_isExiting) {
        setState(() {
          _isCapturing = false;
          _capturedImagePath = null;
          _statusMessage = 'Point camera at road';
          _subStatusMessage = 'Inspecting road surface for damage...';
        });
        try {
          await _controller?.resumePreview();
        } catch (_) {}
        if (mounted && !_isExiting) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to analyze gallery photo: $e'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Future<void> _handlePostDetection(DetectionResult result) async {
    if (!mounted || _isExiting) return;
    final report = result.report;
    final isNoDamage = report.damageType.toLowerCase().contains('no damage') ||
        report.damageType.toLowerCase().contains('clear');

    if (!isNoDamage) {
      final nearby = ReportRepository.instance.findNearbyHazards(
        latitude: report.latitude,
        longitude: report.longitude,
        damageType: report.damageType,
        thresholdMeters: 18.0,
      );

      if (nearby.isNotEmpty && mounted && !_isExiting) {
        // Multi-factor re-identification using HazardMatcher
        HazardMatchResult? bestResult;
        MapHazardItem? bestCandidate;

        for (final candidate in nearby) {
          final res = HazardMatcher.instance.evaluateMatch(report, candidate);
          if (bestResult == null || res.similarityScore > bestResult.similarityScore) {
            bestResult = res;
            bestCandidate = candidate;
          }
        }

        // Auto-merge silently when HSI indicates a strong match (>= 0.75).
        // Show confirmation prompt for moderate candidates (0.48 <= HSI < 0.75).
        // Below 0.48, automatically separate as a distinct hazard.
        if (bestCandidate != null && bestResult != null && bestResult.isCandidate) {
          final String? action = bestResult.isStrongMatch
              ? 'confirm'
              : await _showDuplicateMatchSheet(report, bestCandidate, bestResult);
          if (!mounted || _isExiting) return;

          if (action == 'confirm') {
            final bool addedVote = await ReportRepository.instance.upvoteHazard(
              bestCandidate.id,
              photoPath: report.imagePath,
              syncRemote: false,
            );
            await DetectionService.instance.deleteUnusedDepthMap(report);
            if (addedVote) {
              SyncService.instance.syncNow();
            } else {
              await DetectionService.instance.deleteUnusedCaptureImage(report);
            }

            await _popSafely(DetectionResult(
              report: report.copyWith(parentReportId: bestCandidate.id),
              confidence: result.confidence,
              isRealLocation: result.isRealLocation,
              imageSource: result.imageSource,
              saveOutcome: addedVote
                  ? DetectionSaveOutcome.verifiedExisting
                  : DetectionSaveOutcome.alreadyVerified,
            ));
            return;
          } else if (action == 'resolve_vote') {
            final bool voted = await ReportRepository.instance.voteResolveHazard(
              bestCandidate.id,
              syncRemote: false,
            );
            await DetectionService.instance.deleteReportFiles(report);
            if (voted) {
              SyncService.instance.syncNow();
            }

            if (mounted && !_isExiting) {
              final loc = LocaleService.instance;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    voted
                        ? loc.t('resolve_vote_recorded')
                        : (loc.isBangla
                            ? 'আপনি ইতিমধ্যেই সমাধানের জন্য ভোট দিয়েছেন।'
                            : 'You have already voted this hazard as fixed.'),
                  ),
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 3),
                ),
              );
            }
            await _popSafely(DetectionResult(
              report: report,
              confidence: result.confidence,
              isRealLocation: result.isRealLocation,
              imageSource: result.imageSource,
              saveOutcome: DetectionSaveOutcome.votedResolve,
            ));
            return;
          }
        }
      }
    }

    // Show interactive Depth & Hazard Analysis Sheet
    if (!isNoDamage && mounted && !_isExiting) {
      final shouldSave = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => HazardDepthAnalysisSheet(report: report),
      );
      if (!mounted || _isExiting) return;

      if (shouldSave != true) {
        // User tapped 'Retake' or dismissed sheet -> delete unconfirmed files & resume camera
        await DetectionService.instance.deleteReportFiles(report);
        await _resetViewfinderState(LocaleService.instance);
        return;
      }
    }

    if (!mounted || _isExiting) return;
    if (isNoDamage) {
      await DetectionService.instance.deleteReportFiles(report);
      // Do not persist clean-road scans into Saved or SQLite.
      await _popSafely(DetectionResult(
        report: report,
        confidence: 0.0,
        isRealLocation: result.isRealLocation,
        imageSource: result.imageSource,
        saveOutcome: DetectionSaveOutcome.noDamage,
      ));
      return;
    }

    // Default: Save new report & sync with Supabase
    await ReportRepository.instance.addReport(report);
    SyncService.instance.syncNow();

    await _popSafely(result);
  }

  Future<String?> _showDuplicateMatchSheet(
    DamageReport newReport,
    MapHazardItem existing,
    HazardMatchResult matchResult,
  ) {
    final loc = LocaleService.instance;
    final severityColor = AppTheme.getSeverityColor(existing.severity);
    final distance = existing.distanceMeters.toInt();

    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.borderMedium,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Title Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: matchResult.isStrongMatch
                          ? Colors.green.withValues(alpha: 0.15)
                          : AppTheme.accentAmber.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      matchResult.isStrongMatch
                          ? Icons.auto_awesome
                          : Icons.warning_amber_rounded,
                      color: matchResult.isStrongMatch
                          ? Colors.green.shade700
                          : AppTheme.accentAmber,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          matchResult.isStrongMatch
                              ? (loc.isBangla
                                  ? 'অনুরূপ ত্রুটি সনাক্ত (${loc.toBengaliDigits(matchResult.similarityPercentage)}% মিল)'
                                  : 'Likely Duplicate (${matchResult.similarityPercentage}% Match)')
                              : loc.t('hazard_already_reported'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          loc.isBangla
                              ? '${loc.toBengaliDigits(distance)} মিটার দূরে একটি ${loc.translateDamageType(existing.damageType)} পাওয়া গেছে'
                              : 'A ${existing.damageType} was reported ${distance}m away',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Match Similarity Metrics Breakdown Bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: matchResult.isStrongMatch
                      ? Colors.green.shade50
                      : Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: matchResult.isStrongMatch
                        ? Colors.green.shade200
                        : Colors.amber.shade200,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      matchResult.isStrongMatch ? Icons.verified : Icons.info_outline,
                      size: 15,
                      color: matchResult.isStrongMatch
                          ? Colors.green.shade800
                          : Colors.amber.shade900,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        matchResult.explanation,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: matchResult.isStrongMatch
                              ? Colors.green.shade900
                              : Colors.amber.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Comparison Cards Side-by-Side
              Row(
                children: [
                  // Existing Hazard Card
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.chipBackground,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTheme.borderLight),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: existing.imagePath != null && existing.imagePath!.isNotEmpty
                                ? ReportImage(
                                    imagePath: existing.imagePath,
                                    width: double.infinity,
                                    height: 80,
                                  )
                                : Container(
                                    width: double.infinity,
                                    height: 80,
                                    color: severityColor.withValues(alpha: 0.12),
                                    child: Icon(
                                      AppTheme.getDamageTypeIcon(existing.damageType),
                                      color: severityColor,
                                      size: 32,
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            loc.isBangla ? 'পূর্ববর্তী রিপোর্ট' : 'Existing Report',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            loc.translateDamageType(existing.damageType),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: severityColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              loc.isBangla
                                  ? '👍 ${loc.toBengaliDigits(existing.verificationCount)} জন নিশ্চিত'
                                  : '👍 ${existing.verificationCount} verified',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: severityColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Your New Capture Card
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.chipBackground,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppTheme.obsidianBlack.withValues(alpha: 0.2),
                          width: 1.2,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: ReportImage(
                              imagePath: newReport.imagePath,
                              width: double.infinity,
                              height: 80,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            loc.isBangla ? 'আপনার নতুন ছবি' : 'Your New Capture',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            loc.translateDamageType(newReport.damageType),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.blue.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              loc.isBangla
                                  ? 'নিশ্চয়তা: ${loc.toBengaliDigits((newReport.confidenceScore * 100).toInt())}%'
                                  : '${(newReport.confidenceScore * 100).toInt()}% Conf',
                              style: const TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.blueAccent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Button 1: Confirm Hazard / Merge into History (+1 Vote)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.of(ctx).pop('confirm'),
                  icon: Icon(
                    matchResult.isStrongMatch
                        ? Icons.merge_type_rounded
                        : Icons.thumb_up_alt_rounded,
                    size: 16,
                  ),
                  label: Text(
                    matchResult.isStrongMatch
                        ? (loc.isBangla
                            ? 'পূর্ববর্তী রিপোর্টে যুক্ত করুন (+১ ভোট)'
                            : 'Confirm & Merge into History (+1)')
                        : loc.t('confirm_hazard_vote'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: matchResult.isStrongMatch
                        ? AppTheme.accentOrange
                        : AppTheme.obsidianBlack,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // Button 2: No, This is a Different Hazard
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(ctx).pop('new'),
                  icon: const Icon(Icons.add_location_alt_outlined, size: 16),
                  label: Text(
                    loc.isBangla
                        ? 'না, এটি নতুন ও ভিন্ন ত্রুটি'
                        : 'No, Save as Separate New Hazard',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.textPrimary,
                    side: const BorderSide(color: AppTheme.borderMedium),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),

              // Button 3: Report as Fixed
              Center(
                child: TextButton.icon(
                  onPressed: () => Navigator.of(ctx).pop('resolve_vote'),
                  icon: const Icon(Icons.build_circle_outlined, size: 15, color: AppTheme.severityLow),
                  label: Text(
                    loc.t('vote_as_fixed'),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.severityLow,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _popSafely();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          top: false,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Camera Preview or Frozen Photo
              _buildCameraPreview(),

              // AI Target Reticle HUD Overlay (only while scanning live feed)
              if (_capturedImagePath == null &&
                  !_isExiting &&
                  _controller != null &&
                  _controller!.value.isInitialized)
                _buildTargetReticle(),

              // Bottom Shutter & Controls
              if (!_isCapturing)
                Positioned(
                  bottom: 28,
                  left: 0,
                  right: 0,
                  child: _buildBottomControls(),
                ),

              // Capturing & Analyzing Spinner Overlay
              if (_isCapturing)
                Container(
                  color: Colors.black.withValues(alpha: 0.40),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 22,
                      ),
                      margin: const EdgeInsets.symmetric(horizontal: 32),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: AppTheme.accentOrange.withValues(alpha: 0.4),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.6),
                            blurRadius: 24,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 38,
                            height: 38,
                            child: CircularProgressIndicator(
                              color: AppTheme.accentOrange,
                              strokeWidth: 3.2,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            _statusMessage,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _subStatusMessage,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // Top Bar Controls (kept accessible above overlays so user can safely exit anytime)
              Positioned(
                top: MediaQuery.of(context).padding.top + 10,
                left: 16,
                right: 16,
                child: _buildTopBar(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCameraPreview() {
    if (_isExiting) {
      return const ColoredBox(color: Colors.black);
    }
    if (_capturedImagePath != null && File(_capturedImagePath!).existsSync()) {
      return Image.file(
        File(_capturedImagePath!),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black),
      );
    }
    if (_initError != null) {
      final loc = LocaleService.instance;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.videocam_off_rounded,
                color: Colors.white54,
                size: 56,
              ),
              const SizedBox(height: 16),
              Text(
                _initError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accentOrange,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                ),
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(
                  loc.isBangla ? 'গ্যালারি থেকে বাছাই করুন' : 'Choose from Gallery',
                ),
                onPressed: _pickFromGallery,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: AppTheme.borderDark),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded),
                label: Text(
                  loc.isBangla ? 'ক্যামেরা পুনরায় চালু করুন' : 'Retry Camera',
                ),
                onPressed: _initCameras,
              ),
            ],
          ),
        ),
      );
    }

    if (_isInitializing ||
        _controller == null ||
        !_controller!.value.isInitialized) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppTheme.accentAmber),
            SizedBox(height: 16),
            Text(
              'Starting Road Camera...',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => _onViewfinderTap(details, constraints),
          child: Stack(
            fit: StackFit.expand,
            children: [
              FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: _controller!.value.previewSize?.height ?? 1080,
                  height: _controller!.value.previewSize?.width ?? 1920,
                  child: CameraPreview(_controller!),
                ),
              ),
              if (_focusPointScreen != null)
                Positioned(
                  left: _focusPointScreen!.dx - 28,
                  top: _focusPointScreen!.dy - 28,
                  child: IgnorePointer(
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: AppTheme.accentAmber,
                          width: 2.2,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTargetReticle() {
    return Center(
      child: IgnorePointer(
        child: Container(
          width: 260,
          height: 260,
          decoration: BoxDecoration(
            border: Border.all(
              color: AppTheme.accentAmber.withValues(alpha: 0.6),
              width: 1.5,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Stack(
            children: [
              // Corner Accents
              Positioned(
                top: 8,
                left: 8,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: AppTheme.accentAmber, width: 3),
                      left: BorderSide(color: AppTheme.accentAmber, width: 3),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: AppTheme.accentAmber, width: 3),
                      right: BorderSide(color: AppTheme.accentAmber, width: 3),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 8,
                left: 8,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: AppTheme.accentAmber, width: 3),
                      left: BorderSide(color: AppTheme.accentAmber, width: 3),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 8,
                right: 8,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: AppTheme.accentAmber, width: 3),
                      right: BorderSide(color: AppTheme.accentAmber, width: 3),
                    ),
                  ),
                ),
              ),
              // AI Detection Helper Text
              Positioned(
                bottom: -26,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      LocaleService.instance.isBangla
                          ? 'ক্ষতি ফ্রেমে রেখে ছবি তুলুন'
                          : 'FRAME ROAD DAMAGE & SNAP PHOTO',
                      style: const TextStyle(
                        color: AppTheme.accentAmber,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Back Button
        IconButton(
          style: IconButton.styleFrom(
            backgroundColor: Colors.black.withValues(alpha: 0.5),
          ),
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: _popSafely,
        ),

        // Camera Title Badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppTheme.accentOrange.withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.camera_alt_rounded,
                color: AppTheme.accentOrange,
                size: 14,
              ),
              const SizedBox(width: 6),
              Text(
                LocaleService.instance.isBangla ? 'সড়ক স্ক্যানার' : 'ROAD SCANNER',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),

        // Torch Toggle
        IconButton(
          style: IconButton.styleFrom(
            backgroundColor: Colors.black.withValues(alpha: 0.5),
          ),
          icon: Icon(
            _isTorchOn ? Icons.flash_on : Icons.flash_off,
            color: _isTorchOn
                ? AppTheme.accentAmber
                : (_hasFlash ? Colors.white : Colors.white38),
          ),
          onPressed: (_isCapturing || _isExiting)
              ? null
              : (_hasFlash ? _toggleTorch : () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        LocaleService.instance.isBangla
                            ? 'এই ক্যামেরায় ফ্ল্যাশ সুবিধা নেই।'
                            : 'Flash is not available on this camera.',
                      ),
                      duration: const Duration(seconds: 1),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }),
        ),
      ],
    );
  }

  Widget _buildBottomControls() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Gallery Shortcut
          GestureDetector(
            onTap: (_isCapturing || _isSwitchingCamera) ? null : _pickFromGallery,
            child: Opacity(
              opacity: (_isCapturing || _isSwitchingCamera) ? 0.4 : 1.0,
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                ),
                child: const Icon(
                  Icons.photo_library_outlined,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ),
          ),

          // Big Shutter Button
          GestureDetector(
            onTap: (_isCapturing || _isSwitchingCamera) ? null : _takePicture,
            child: Opacity(
              opacity: (_isCapturing || _isSwitchingCamera) ? 0.6 : 1.0,
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 4),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.accentOrange.withValues(alpha: 0.5),
                      blurRadius: 18,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      color: AppTheme.accentOrange,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.camera_alt_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Flip Camera
          GestureDetector(
            onTap: (_isCapturing || _isSwitchingCamera) ? null : _flipCamera,
            child: Opacity(
              opacity: (_isCapturing || _isSwitchingCamera) ? 0.4 : 1.0,
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                ),
                child: const Icon(
                  Icons.flip_camera_android_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
