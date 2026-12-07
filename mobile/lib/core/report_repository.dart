import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'database_service.dart';
import 'models.dart';
import 'auth_service.dart';
import 'compass_service.dart';
import 'sync_service.dart';

/// Repository managing reports, alerts, user stats, and app settings.
/// Uses in-memory state with ChangeNotifier for reactive UI updates across screens.
class ReportRepository extends ChangeNotifier {
  static final ReportRepository instance = ReportRepository._internal();

  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  ReportRepository._internal() {
    _initializeSampleData();
    AuthService.instance.addListener(_onAuthChanged);
    init();
  }

  void _onAuthChanged() {
    _recalculateStats();
    notifyListeners();
  }

  late List<DamageReport> _reports;
  late List<HazardAlert> _alerts;
  late UserStats _stats;

  // Settings
  double _alertRadius = 300.0;
  bool _radarActive = true;
  bool _soundAlertsEnabled = true;
  bool _vibrationEnabled = true;
  bool _pushNotificationsEnabled = true;
  bool _criticalOnlyAlerts = false;
  String _aiModel = 'RTT_float32.tflite (YOLOv8 On-Device)';
  bool _autoGpsTagging = true;
  bool _highResCapture = true;
  double _kmCovered = 0.0;
  Timer? _kmDebounce;

  // Getters
  List<DamageReport> get reports => List.unmodifiable(_reports);

  DamageReport? getReportById(String id) {
    try {
      final cleanId = id.startsWith('HZD-') ? id.substring(4) : id;
      return _reports.firstWhere(
        (r) => r.id == id || r.id == cleanId || 'HZD-${r.id}' == id,
      );
    } catch (_) {
      return null;
    }
  }

  List<HazardAlert> get alerts => List.unmodifiable(_alerts);
  UserStats get stats => _stats;

  double get alertRadius => _alertRadius;
  bool get radarActive => _radarActive;
  bool get soundAlertsEnabled => _soundAlertsEnabled;
  bool get vibrationEnabled => _vibrationEnabled;
  bool get pushNotificationsEnabled => _pushNotificationsEnabled;
  bool get criticalOnlyAlerts => _criticalOnlyAlerts;
  String get aiModel => _aiModel;
  bool get autoGpsTagging => _autoGpsTagging;
  bool get highResCapture => _highResCapture;

  List<DamageReport> get userCaptures {
    final currentUserId = AuthService.instance.currentUser?.id;
    final currentUserName =
        AuthService.instance.displayName.trim().toLowerCase();
    final currentUserEmail =
        AuthService.instance.displayEmail.trim().toLowerCase();
    return _reports.where((r) {
      if (currentUserId != null && r.userId != null && r.userId!.isNotEmpty) {
        return r.userId == currentUserId;
      }
      final repBy = r.reportedBy.trim().toLowerCase();
      if (repBy == 'you') return true;
      if (currentUserName.isNotEmpty &&
          currentUserName != 'citizen' &&
          repBy == currentUserName) {
        return true;
      }
      if (currentUserEmail.isNotEmpty && repBy == currentUserEmail) {
        return true;
      }
      return false;
    }).toList();
  }

  /// Returns whether a defect label represents a clean/safe road rather than an actual hazard.
  static bool isNoDamageType(String damageType) {
    final lower = damageType.trim().toLowerCase();
    return lower.contains('no damage') ||
        lower.contains('clear road') ||
        lower == 'none' ||
        lower == 'safe' ||
        lower.contains('no_damage');
  }

  /// Returns only the current user's valid hazard reports for the Saved page
  /// and Profile stats: excludes community reports, clean-road scans,
  /// child merge duplicates, and rejected/false detections.
  List<DamageReport> get savedCaptures => userCaptures.where((r) {
        if (r.isRejected || r.isFalseDetection) return false;
        if (isNoDamageType(r.damageType)) return false;
        if (r.parentReportId != null && r.parentReportId!.isNotEmpty) {
          return false;
        }
        return true;
      }).toList();

  List<DamageReport> get detectedReports => _reports
      .where((r) => !r.isRejected && !isNoDamageType(r.damageType))
      .toList();

  List<HazardAlert> get alertsInRadius {
    return _alerts.where((a) {
      if (a.distanceMeters <= 0) return false;
      if (isNoDamageType(a.damageType)) return false;
      final matchesRadius = a.distanceMeters <= _alertRadius;
      if (_criticalOnlyAlerts) {
        return matchesRadius && (a.severity == 'Critical' || a.severity == 'High');
      }
      return matchesRadius;
    }).toList();
  }

  /// Returns active road hazards physically within [alertRadius] of [userLocation].
  /// When [headingDegrees] is provided and [forwardOnly] is enabled, hazards
  /// beyond 15m behind the driver's forward [coneHalfAngleDeg] cone are filtered out.
  List<MapHazardItem> getAlertsNearLocation(
    LatLng userLocation, {
    double? headingDegrees,
    double coneHalfAngleDeg = 65.0,
    bool forwardOnly = false,
  }) {
    if (!_radarActive) return [];

    final all = getMapHazardItems(userLocation);
    final inRadius = all.where((item) {
      // Clean roads or non-hazards must never trigger alerts
      if (isNoDamageType(item.damageType)) return false;

      // Must not be resolved or closed
      if (item.isResolved || (item.sourceReport?.isClosed ?? false)) {
        return false;
      }

      // Must be physically within the configured alert radius
      if (item.distanceMeters > _alertRadius) return false;

      // Filter critical-only if setting enabled
      if (_criticalOnlyAlerts &&
          item.severity != 'Critical' &&
          item.severity != 'High') {
        return false;
      }

      // Optional forward-cone filtering when compass/GPS course is reliable
      if (forwardOnly &&
          headingDegrees != null &&
          item.distanceMeters > 15.0) {
        final ahead = CompassService.isAheadInCone(
          userLat: userLocation.latitude,
          userLng: userLocation.longitude,
          targetLat: item.latitude,
          targetLng: item.longitude,
          headingDeg: headingDegrees,
          halfConeDeg: coneHalfAngleDeg,
        );
        if (!ahead) return false;
      }

      return true;
    }).toList();

    inRadius.sort((a, b) {
      if (headingDegrees != null) {
        final aAhead = a.distanceMeters <= 15.0 ||
            CompassService.isAheadInCone(
              userLat: userLocation.latitude,
              userLng: userLocation.longitude,
              targetLat: a.latitude,
              targetLng: a.longitude,
              headingDeg: headingDegrees,
              halfConeDeg: coneHalfAngleDeg,
            );
        final bAhead = b.distanceMeters <= 15.0 ||
            CompassService.isAheadInCone(
              userLat: userLocation.latitude,
              userLng: userLocation.longitude,
              targetLat: b.latitude,
              targetLng: b.longitude,
              headingDeg: headingDegrees,
              halfConeDeg: coneHalfAngleDeg,
            );
        if (aAhead != bAhead) return aAhead ? -1 : 1;
      }
      return a.distanceMeters.compareTo(b.distanceMeters);
    });
    return inRadius;
  }

  /// Calculates geodesic distance between two coordinates in meters (Haversine formula)
  static double distanceBetween(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double p = 0.017453292519943295; // Pi / 180
    final double a = 0.5 -
        math.cos((lat2 - lat1) * p) / 2 +
        math.cos(lat1 * p) *
            math.cos(lat2 * p) *
            (1 - math.cos((lon2 - lon1) * p)) /
            2;
    return 12742000 * math.asin(math.sqrt(math.max(0.0, a))); // 2 * R * 1000 m
  }

  /// Finds existing active hazards within [thresholdMeters] (default 18m).
  /// Used before saving a new capture to suggest verifying an existing hazard.
  List<MapHazardItem> findNearbyHazards({
    required double latitude,
    required double longitude,
    String? damageType,
    double thresholdMeters = 18.0,
  }) {
    final all = getMapHazardItems(LatLng(latitude, longitude));
    return all.where((item) {
      if (item.isResolved || (item.sourceReport?.isClosed ?? false)) {
        return false;
      }
      if (item.distanceMeters > thresholdMeters) return false;
      if (damageType != null && damageType.isNotEmpty) {
        final d1 = item.damageType.toLowerCase().replaceAll(' ', '');
        final d2 = damageType.toLowerCase().replaceAll(' ', '');
        if (!d1.contains(d2) && !d2.contains(d1)) {
          final isCrack1 = d1.contains('crack');
          final isCrack2 = d2.contains('crack');
          final isPothole1 = d1.contains('pothole');
          final isPothole2 = d2.contains('pothole');
          if ((isCrack1 && isCrack2) || (isPothole1 && isPothole2)) {
            // compatible types
          } else {
            return false;
          }
        }
      }
      return true;
    }).toList();
  }

  /// Returns unified map hazard items combining detected reports and active alerts,
  /// with live distances calculated from userLocation if provided.
  /// Deduplicates reports within proximity so exactly ONE pin represents a physical defect.
  List<MapHazardItem> getMapHazardItems([LatLng? userLocation]) {
    final rawItems = <MapHazardItem>[];
    final seenReportIds = <String>{};

    final currentUserId = AuthService.instance.currentUser?.id;
    final currentUserName =
        AuthService.instance.displayName.trim().toLowerCase();
    final currentUserEmail =
        AuthService.instance.displayEmail.trim().toLowerCase();

    // 1. Add all detected road damage reports
    for (final report in detectedReports) {
      seenReportIds.add(report.id);
      seenReportIds.add('HZD-${report.id}');
      bool isUser = false;
      if (currentUserId != null &&
          report.userId != null &&
          report.userId!.isNotEmpty) {
        isUser = report.userId == currentUserId;
      } else {
        final repBy = report.reportedBy.trim().toLowerCase();
        isUser = repBy == 'you' ||
            (currentUserName.isNotEmpty &&
                currentUserName != 'citizen' &&
                repBy == currentUserName) ||
            (currentUserEmail.isNotEmpty && repBy == currentUserEmail);
      }
      double dist = 0.0;
      if (userLocation != null) {
        dist = distanceBetween(
          userLocation.latitude,
          userLocation.longitude,
          report.latitude,
          report.longitude,
        );
      }

      rawItems.add(
        MapHazardItem(
          id: report.id,
          title: '${report.damageType} Detected',
          damageType: report.damageType,
          severity: report.severity,
          latitude: report.latitude,
          longitude: report.longitude,
          address: report.address,
          timestamp: report.timestamp,
          confidence: report.confidenceScore,
          imagePath: report.imagePath,
          isUserCapture: isUser,
          sourceReport: report,
          distanceMeters: dist,
          verificationCount: report.verificationCount,
          resolveVotesCount: report.resolveVotesCount,
          parentReportId: report.parentReportId,
          visualHash: report.visualHash,
          galleryPhotos: report.galleryPhotos,
        ),
      );
    }

    // 2. Add alerts that are not already from reports
    for (final alert in _alerts) {
      if (isNoDamageType(alert.damageType)) continue;
      if (!seenReportIds.contains(alert.id)) {
        double dist = alert.distanceMeters;
        if (userLocation != null) {
          dist = distanceBetween(
            userLocation.latitude,
            userLocation.longitude,
            alert.latitude,
            alert.longitude,
          );
        }

        rawItems.add(
          MapHazardItem(
            id: alert.id,
            title: alert.title,
            damageType: alert.damageType,
            severity: alert.severity,
            latitude: alert.latitude,
            longitude: alert.longitude,
            address: alert.address,
            timestamp: alert.lastReported,
            confidence: 0.90,
            imagePath: null,
            isUserCapture: false,
            sourceReport: null,
            distanceMeters: dist,
            verificationCount: 1,
            resolveVotesCount: 0,
          ),
        );
      }
    }

    // 3. Proximity Clustering & Single-Pin Deduplication
    final clustered = <MapHazardItem>[];
    for (final item in rawItems) {
      final matchIdx = clustered.indexWhere((c) {
        if (item.parentReportId != null && item.parentReportId == c.id) return true;
        if (c.parentReportId != null && c.parentReportId == item.id) return true;

        // Active hazards must never be swallowed into already-repaired/resolved pins
        if (c.isResolved != item.isResolved) return false;

        final dist = distanceBetween(c.latitude, c.longitude, item.latitude, item.longitude);
        if (dist <= 18.0) {
          final t1 = c.damageType.toLowerCase();
          final t2 = item.damageType.toLowerCase();
          if (t1 == t2 ||
              (t1.contains('pothole') && t2.contains('pothole')) ||
              (t1.contains('crack') && t2.contains('crack'))) {
            return true;
          }
        }
        return false;
      });

      if (matchIdx == -1) {
        clustered.add(item);
      } else {
        final existingCluster = clustered[matchIdx];
        // Prefer root parent report over child verification duplicate as canonical pin
        final preferItemAsMaster =
            existingCluster.parentReportId == item.id && item.parentReportId == null;
        final target = preferItemAsMaster ? item : existingCluster;
        final secondary = preferItemAsMaster ? existingCluster : item;

        // Accurate vote count: take true maximum rather than blind addition,
        // avoiding artificial vote inflation from linked duplicate captures and synthesized alerts.
        final finalVerifications =
            math.max(target.verificationCount, secondary.verificationCount);
        final finalResolves =
            math.max(target.resolveVotesCount, secondary.resolveVotesCount);
        final isUser = target.isUserCapture || secondary.isUserCapture;
        final bestImage = (target.imagePath != null && target.imagePath!.isNotEmpty)
            ? target.imagePath
            : secondary.imagePath;

        final combinedGallery = <String>[];
        for (final p in [...target.galleryPhotos, ...secondary.galleryPhotos]) {
          if (p.isNotEmpty && !combinedGallery.contains(p) && p != bestImage) {
            combinedGallery.add(p);
          }
        }

        final baseSource = target.sourceReport ?? secondary.sourceReport;
        final bestSourceReport = baseSource?.copyWith(
          verificationCount: finalVerifications,
          resolveVotesCount: finalResolves,
          galleryPhotos: combinedGallery,
        );

        clustered[matchIdx] = MapHazardItem(
          id: target.id,
          title: target.title,
          damageType: target.damageType,
          severity: target.severity,
          latitude: target.latitude,
          longitude: target.longitude,
          address: target.address,
          timestamp: target.timestamp.isAfter(secondary.timestamp)
              ? target.timestamp
              : secondary.timestamp,
          confidence: math.max(target.confidence, secondary.confidence),
          imagePath: bestImage,
          isUserCapture: isUser,
          sourceReport: bestSourceReport,
          distanceMeters: target.distanceMeters,
          verificationCount: finalVerifications,
          resolveVotesCount: finalResolves,
          parentReportId: target.parentReportId,
          visualHash: target.visualHash ?? secondary.visualHash,
          galleryPhotos: combinedGallery,
        );
      }
    }

    return clustered;
  }

  /// Returns hazards & detections near user location within alert radius,
  /// with user's real captures always prioritized at the top.
  List<MapHazardItem> getNearbyHazards(LatLng userLocation) {
    final all = getMapHazardItems(userLocation);
    final filtered = all.where((item) {
      if (item.isUserCapture) return true;
      final matchesRadius = item.distanceMeters <= _alertRadius;
      if (_criticalOnlyAlerts) {
        return matchesRadius && (item.severity == 'Critical' || item.severity == 'High');
      }
      return matchesRadius;
    }).toList();

    // Sort: user captures first, then by nearest distance
    filtered.sort((a, b) {
      if (a.isUserCapture && !b.isUserCapture) return -1;
      if (!a.isUserCapture && b.isUserCapture) return 1;
      return a.distanceMeters.compareTo(b.distanceMeters);
    });

    return filtered;
  }

  void _initializeSampleData() {
    _reports = [];
    _alerts = [];
    _recalculateStats();
  }

  /// Hydrates the repository from the local SQLite database.
  Future<void> init() async {
    if (_isInitialized) return;
    try {
      final db = DatabaseService.instance;
      final savedReports = await db.getAllReports();
      final savedAlerts = await db.getAllAlerts();
      final savedSettings = await db.getAllSettings();

      if (savedReports.isNotEmpty) {
        _reports = savedReports;
      }

      if (savedAlerts.isNotEmpty) {
        _alerts = savedAlerts;
      } else if (savedReports.isNotEmpty) {
        // Synthesize alerts for active reports if none stored
        _alerts = savedReports
            .where((r) => !r.isClosed && !isNoDamageType(r.damageType))
            .map(
              (r) => HazardAlert(
                id: 'HZD-${r.id}',
                title: '${r.severity} ${r.damageType}',
                severity: r.severity,
                distanceMeters: 0,
                address: r.address,
                damageType: r.damageType,
                lastReported: r.timestamp,
                latitude: r.latitude,
                longitude: r.longitude,
                isActive: true,
              ),
            )
            .toList();
      }

      if (savedSettings.containsKey('alertRadius')) {
        _alertRadius =
            double.tryParse(savedSettings['alertRadius']!) ?? _alertRadius;
      }
      if (savedSettings.containsKey('radarActive')) {
        _radarActive = savedSettings['radarActive'] == 'true';
      }
      if (savedSettings.containsKey('soundAlertsEnabled')) {
        _soundAlertsEnabled = savedSettings['soundAlertsEnabled'] == 'true';
      }
      if (savedSettings.containsKey('vibrationEnabled')) {
        _vibrationEnabled = savedSettings['vibrationEnabled'] == 'true';
      }
      if (savedSettings.containsKey('pushNotificationsEnabled')) {
        _pushNotificationsEnabled =
            savedSettings['pushNotificationsEnabled'] == 'true';
      }
      if (savedSettings.containsKey('criticalOnlyAlerts')) {
        _criticalOnlyAlerts = savedSettings['criticalOnlyAlerts'] == 'true';
      }
      if (savedSettings.containsKey('aiModel')) {
        _aiModel = savedSettings['aiModel']!;
      }
      if (savedSettings.containsKey('autoGpsTagging')) {
        _autoGpsTagging = savedSettings['autoGpsTagging'] == 'true';
      }
      if (savedSettings.containsKey('highResCapture')) {
        _highResCapture = savedSettings['highResCapture'] == 'true';
      }
      if (savedSettings.containsKey('kmCovered')) {
        _kmCovered =
            double.tryParse(savedSettings['kmCovered']!) ?? _kmCovered;
      }

      _recalculateStats();
      _isInitialized = true;
      notifyListeners();
    } catch (e) {
      debugPrint('[ReportRepository] Error initializing from database: $e');
    }
  }

  void _recalculateStats() {
    final mine = savedCaptures;
    final resolvedCount = mine.where((r) => r.isResolved).length;
    final detectedCount = mine.where((r) => !r.isClosed).length;
    final pendingCount = mine.where((r) {
      if (r.isClosed) return false;
      final s = r.status.toLowerCase();
      return r.isPendingResolution ||
          s == 'pending' ||
          s == 'processing' ||
          s == 'assigned' ||
          s == 'under_repair' ||
          s == 'rework_required';
    }).length;

    _stats = UserStats(
      totalCaptures: mine.length,
      detectedDamages: detectedCount + resolvedCount,
      pendingProcessing: pendingCount,
      resolvedIssues: resolvedCount,
      alertsTriggered: _alerts.length,
      kmCovered: double.parse(_kmCovered.toStringAsFixed(2)),
    );
  }

  /// Accumulates realistic road movement deltas (filtering GPS jitter & teleport jumps)
  void recordDistanceTraveled(double deltaMeters) {
    if (deltaMeters < 4.0 || deltaMeters > 400.0 || !deltaMeters.isFinite) {
      return;
    }
    _kmCovered += deltaMeters / 1000.0;
    _recalculateStats();
    notifyListeners();

    _kmDebounce?.cancel();
    _kmDebounce = Timer(const Duration(seconds: 3), () {
      DatabaseService.instance.saveSetting(
        'kmCovered',
        _kmCovered.toStringAsFixed(4),
      );
    });
  }

  Timer? _radiusDebounce;

  void setAlertRadius(double radius, {bool persistImmediately = false}) {
    _alertRadius = radius.clamp(10.0, 500.0);
    notifyListeners();

    _radiusDebounce?.cancel();
    if (persistImmediately) {
      DatabaseService.instance.saveSetting('alertRadius', _alertRadius.toString());
    } else {
      _radiusDebounce = Timer(const Duration(milliseconds: 600), () {
        DatabaseService.instance.saveSetting('alertRadius', _alertRadius.toString());
      });
    }
  }

  void toggleRadarActive(bool val) {
    _radarActive = val;
    notifyListeners();
    DatabaseService.instance.saveSetting('radarActive', val.toString());
  }

  void toggleSoundAlerts(bool val) {
    _soundAlertsEnabled = val;
    notifyListeners();
    DatabaseService.instance.saveSetting('soundAlertsEnabled', val.toString());
  }

  void toggleVibration(bool val) {
    _vibrationEnabled = val;
    notifyListeners();
    DatabaseService.instance.saveSetting('vibrationEnabled', val.toString());
  }

  void togglePushNotifications(bool val) {
    _pushNotificationsEnabled = val;
    notifyListeners();
    DatabaseService.instance
        .saveSetting('pushNotificationsEnabled', val.toString());
  }

  void toggleCriticalOnly(bool val) {
    _criticalOnlyAlerts = val;
    notifyListeners();
    DatabaseService.instance.saveSetting('criticalOnlyAlerts', val.toString());
  }

  void toggleAutoGps(bool val) {
    _autoGpsTagging = val;
    notifyListeners();
    DatabaseService.instance.saveSetting('autoGpsTagging', val.toString());
  }

  void toggleHighRes(bool val) {
    _highResCapture = val;
    notifyListeners();
    DatabaseService.instance.saveSetting('highResCapture', val.toString());
  }

  void setAiModel(String model) {
    _aiModel = model;
    notifyListeners();
    DatabaseService.instance.saveSetting('aiModel', model);
  }

  Future<void> addReport(DamageReport report) async {
    _reports.insert(0, report);
    HazardAlert? alert;
    if (!report.isClosed && !isNoDamageType(report.damageType)) {
      alert = HazardAlert(
        id: 'HZD-${report.id}',
        title: '${report.severity} ${report.damageType}',
        severity: report.severity,
        distanceMeters: 0,
        address: report.address,
        damageType: report.damageType,
        lastReported: report.timestamp,
        latitude: report.latitude,
        longitude: report.longitude,
        isActive: true,
      );
      _alerts.insert(0, alert);
    }
    _recalculateStats();
    notifyListeners();

    // Persist to local SQLite database
    await DatabaseService.instance.insertReport(report);
    if (alert != null) {
      await DatabaseService.instance.insertAlert(alert);
    }
  }

  /// Upvotes / confirms that an existing hazard is still present.
  /// Prevents double voting by checking [upvotedUserIds].
  Future<bool> upvoteHazard(
    String hazardId, {
    String? userId,
    String? photoPath,
    bool syncRemote = true,
  }) async {
    final voterId = userId ??
        AuthService.instance.currentUser?.id ??
        AuthService.instance.displayName;

    final cleanId = hazardId.startsWith('HZD-') ? hazardId.substring(4) : hazardId;
    var idx = _reports.indexWhere(
      (r) => r.id == hazardId || r.id == cleanId || 'HZD-${r.id}' == hazardId,
    );

    if (idx == -1) {
      // If hazardId is only in _alerts, promote to _reports so voting persists
      final alertIdx = _alerts.indexWhere(
        (a) => a.id == hazardId || a.id == cleanId || a.id == 'HZD-$cleanId',
      );
      if (alertIdx != -1) {
        final alert = _alerts[alertIdx];
        final synthesized = DamageReport(
          id: alert.id.startsWith('HZD-') ? alert.id.substring(4) : alert.id,
          damageType: alert.damageType,
          severity: alert.severity,
          latitude: alert.latitude,
          longitude: alert.longitude,
          address: alert.address,
          timestamp: alert.lastReported,
          status: 'detected',
          confidenceScore: 0.90,
          reportedBy: 'Community',
          verificationCount: 1,
          resolveVotesCount: 0,
        );
        _reports.add(synthesized);
        await DatabaseService.instance.insertReport(synthesized);
        idx = _reports.length - 1;
      }
    }

    if (idx != -1) {
      final current = _reports[idx];
      final currentVoters = List<String>.from(current.upvotedUserIds);
      if (voterId.isNotEmpty && currentVoters.contains(voterId)) {
        return false; // Already voted
      }
      if (voterId.isNotEmpty) currentVoters.add(voterId);

      final updatedGallery = List<String>.from(current.galleryPhotos);
      if (photoPath != null &&
          photoPath.isNotEmpty &&
          !updatedGallery.contains(photoPath) &&
          photoPath != current.imagePath) {
        updatedGallery.add(photoPath);
      }

      final updated = current.copyWith(
        verificationCount: current.verificationCount + 1,
        upvotedUserIds: currentVoters,
        lastVerifiedAt: DateTime.now(),
        imagePath: (current.imagePath == null || current.imagePath!.isEmpty)
            ? photoPath
            : current.imagePath,
        galleryPhotos: updatedGallery,
      );

      _reports[idx] = updated;
      _recalculateStats();
      notifyListeners();
      await DatabaseService.instance.updateReport(updated);
      if (syncRemote) {
        SyncService.instance.syncReport(updated);
      }
      return true;
    }
    return false;
  }

  /// Casts a citizen vote that this hazard defect has been repaired/fixed.
  /// Marks status as 'pending_resolution' for municipal authority confirmation.
  Future<bool> voteResolveHazard(
    String hazardId, {
    String? userId,
    bool syncRemote = true,
  }) async {
    final voterId = userId ??
        AuthService.instance.currentUser?.id ??
        AuthService.instance.displayName;

    final cleanId = hazardId.startsWith('HZD-') ? hazardId.substring(4) : hazardId;
    var idx = _reports.indexWhere(
      (r) => r.id == hazardId || r.id == cleanId || 'HZD-${r.id}' == hazardId,
    );

    if (idx == -1) {
      final alertIdx = _alerts.indexWhere(
        (a) => a.id == hazardId || a.id == cleanId || a.id == 'HZD-$cleanId',
      );
      if (alertIdx != -1) {
        final alert = _alerts[alertIdx];
        final synthesized = DamageReport(
          id: alert.id.startsWith('HZD-') ? alert.id.substring(4) : alert.id,
          damageType: alert.damageType,
          severity: alert.severity,
          latitude: alert.latitude,
          longitude: alert.longitude,
          address: alert.address,
          timestamp: alert.lastReported,
          status: 'detected',
          confidenceScore: 0.90,
          reportedBy: 'Community',
          verificationCount: 1,
          resolveVotesCount: 0,
        );
        _reports.add(synthesized);
        await DatabaseService.instance.insertReport(synthesized);
        idx = _reports.length - 1;
      }
    }

    if (idx != -1) {
      final current = _reports[idx];
      final resolveVoters = List<String>.from(current.resolveVotedUserIds);
      if (voterId.isNotEmpty && resolveVoters.contains(voterId)) {
        return false; // Already voted resolved
      }
      if (voterId.isNotEmpty) resolveVoters.add(voterId);

      final updated = current.copyWith(
        resolveVotesCount: current.resolveVotesCount + 1,
        resolveVotedUserIds: resolveVoters,
        status: current.isResolved ? current.status : 'pending_resolution',
        lastVerifiedAt: DateTime.now(),
      );

      _reports[idx] = updated;
      _recalculateStats();
      notifyListeners();
      await DatabaseService.instance.updateReport(updated);
      if (syncRemote) {
        SyncService.instance.syncReport(updated);
      }
      return true;
    }
    return false;
  }

  Future<void> updateReport(DamageReport report) async {
    final idx = _reports.indexWhere((r) => r.id == report.id);
    if (idx != -1) {
      _reports[idx] = report;
      _recalculateStats();
      notifyListeners();
    }
    await DatabaseService.instance.insertReport(report);
  }

  void toggleResolve(String reportId) {
    final idx = _reports.indexWhere((r) => r.id == reportId);
    if (idx != -1) {
      final current = _reports[idx];
      final newStatus = current.isResolved ? 'detected' : 'resolved';
      _reports[idx] = current.copyWith(status: newStatus);

      final alertIdx = _alerts.indexWhere((a) => a.id == 'HZD-$reportId');
      if (alertIdx != -1) {
        _alerts[alertIdx] = _alerts[alertIdx].copyWith(
          isActive: newStatus == 'detected',
        );
      }
      _recalculateStats();
      notifyListeners();

      // Persist to SQLite
      DatabaseService.instance.updateReportStatus(reportId, newStatus);
      if (alertIdx != -1) {
        DatabaseService.instance
            .updateAlertActive('HZD-$reportId', newStatus == 'detected');
      }
    }
  }

  void deleteReport(String reportId) {
    _reports.removeWhere((r) => r.id == reportId);
    _alerts.removeWhere((a) => a.id == 'HZD-$reportId');
    _recalculateStats();
    notifyListeners();

    // Persist to SQLite
    DatabaseService.instance.deleteReport(reportId);
    DatabaseService.instance.deleteAlert('HZD-$reportId');
  }

  void clearAllReports() {
    _reports.clear();
    _alerts.clear();
    _recalculateStats();
    notifyListeners();

    // Persist to SQLite
    DatabaseService.instance.clearAllReports();
    DatabaseService.instance.clearAllAlerts();
  }
}
