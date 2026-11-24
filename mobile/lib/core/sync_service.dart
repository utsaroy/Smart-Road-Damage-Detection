import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_config.dart';
import 'auth_service.dart';
import 'models.dart';
import 'report_repository.dart';
import 'location_service.dart';

/// Two-way synchronization engine between on-device SQLite and Supabase cloud.
/// Supports offline-first workflow: records and images captured without internet
/// are queued locally and automatically pushed to Supabase when connectivity is available.
class SyncService extends ChangeNotifier {
  static final SyncService instance = SyncService._internal();
  SyncService._internal();

  bool _isSyncing = false;
  DateTime? _lastSyncTime;
  String? _lastError;
  int _pendingUploads = 0;

  RealtimeChannel? _realtimeChannel;
  Timer? _periodicTimer;
  LatLng? _lastSyncedLocation;
  final Map<String, String> _lastSyncedSignatures = {};
  DateTime? _nearbyRpcUnavailableUntil;
  String? _cachedHealthKey;
  Future<UpazillaDensityStats?>? _cachedHealthFuture;

  static String _computeSyncSignature(DamageReport r) => [
        r.status,
        r.verificationCount,
        r.resolveVotesCount,
        r.imagePath ?? '',
        r.depthMapPath ?? '',
        r.galleryPhotos.join(','),
        r.engineerNotes ?? '',
        r.isFalseDetection,
        r.visualHash ?? '',
        r.estimatedDepthCm?.toStringAsFixed(1) ?? '',
      ].join('|');

  bool get isSyncing => _isSyncing;
  DateTime? get lastSyncTime => _lastSyncTime;
  String? get lastError => _lastError;
  int get pendingUploads => _pendingUploads;

  /// Start real-time WebSocket listening and periodic heartbeat synchronization
  void startAutoSync() {
    startRealtimeListener();
    _startPeriodicTimer();
  }

  /// Stop timers and unsubscribe from realtime channel
  void stopAutoSync() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
    _realtimeChannel?.unsubscribe();
    _realtimeChannel = null;
  }

  void _startPeriodicTimer() {
    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(const Duration(seconds: 40), (_) {
      final loc = LocationService.instance.lastKnownLocation;
      syncNow(userLocation: loc);
    });
  }

  /// Called when device location updates. Triggers sync if moved >= 150m
  void onLocationChanged(LatLng newLoc) {
    if (_lastSyncedLocation == null) {
      _lastSyncedLocation = newLoc;
      syncNow(userLocation: newLoc);
      return;
    }

    final distance = ReportRepository.distanceBetween(
      _lastSyncedLocation!.latitude,
      _lastSyncedLocation!.longitude,
      newLoc.latitude,
      newLoc.longitude,
    );

    if (distance >= 150) {
      _lastSyncedLocation = newLoc;
      syncNow(userLocation: newLoc);
    }
  }

  /// Subscribes to Supabase Realtime broadcasts on damage_reports table
  void startRealtimeListener() {
    final client = SupabaseConfig.clientOrNull;
    if (client == null) return;

    _realtimeChannel?.unsubscribe();
    _realtimeChannel = client
        .channel('public:damage_reports')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'damage_reports',
          callback: (payload) {
            _handleRealtimePayload(payload);
          },
        )
        .subscribe();
    debugPrint('[SyncService] Supabase Realtime channel active for damage_reports');
  }

  Future<void> _handleRealtimePayload(PostgresChangePayload payload) async {
    final eventType = payload.eventType;
    final record = payload.newRecord;
    if (record.isEmpty) return;

    final id = record['id']?.toString() ?? '';
    if (id.isEmpty) return;

    final repo = ReportRepository.instance;
    final existingIndex = repo.reports.indexWhere((r) => r.id == id);
    final report = _parseReportFromMap(record);
    _lastSyncedSignatures[id] = _computeSyncSignature(report);

    if (eventType == PostgresChangeEvent.insert) {
      if (existingIndex == -1 && !report.isRejected) {
        await repo.addReport(report);
        debugPrint(
            '[SyncService] Realtime: New hazard received from another device -> $id (${report.damageType})');
        notifyListeners();
      }
    } else if (eventType == PostgresChangeEvent.update) {
      if (existingIndex != -1) {
        final existing = repo.reports[existingIndex];
        final merged = _mergeRemoteReport(existing, report);
        if (merged != null) {
          await repo.updateReport(merged);
        }
        debugPrint(
            '[SyncService] Realtime: Hazard updated -> $id (status: ${report.status})');
        notifyListeners();
      }
    }
  }

  static bool _isRemoteUrl(String? path) =>
      path != null &&
      (path.startsWith('http://') || path.startsWith('https://'));

  static bool _hasLocalMedia(DamageReport report) {
    if (ReportRepository.isNoDamageType(report.damageType)) return false;
    if (report.imagePath != null &&
        report.imagePath!.isNotEmpty &&
        !_isRemoteUrl(report.imagePath)) {
      return true;
    }
    if (report.depthMapPath != null &&
        report.depthMapPath!.isNotEmpty &&
        !_isRemoteUrl(report.depthMapPath)) {
      return true;
    }
    return report.galleryPhotos
        .any((p) => p.isNotEmpty && !_isRemoteUrl(p));
  }

  /// Maps local status strings to canonical Supabase `damage_reports.status` values.
  @visibleForTesting
  static String toCloudStatus(DamageReport report) {
    if (report.isFalseDetection ||
        ReportRepository.isNoDamageType(report.damageType)) {
      return 'rejected';
    }
    switch (report.status.trim().toLowerCase()) {
      case 'detected':
      case 'processing':
      case 'pending_resolution':
        return 'pending';
      case 'resolved':
        return 'verified_repaired';
      case 'pending':
      case 'assigned':
      case 'under_repair':
      case 'repair_submitted':
      case 'verified_repaired':
      case 'rework_required':
      case 'rejected':
        return report.status.trim().toLowerCase();
      default:
        return 'pending';
    }
  }

  /// Count reports that still have local photos, depth maps, or gallery captures to upload
  int checkPendingUploads() {
    final repo = ReportRepository.instance;
    _pendingUploads = repo.reports.where(_hasLocalMedia).length;
    notifyListeners();
    return _pendingUploads;
  }

  /// Full two-way sync: uploads pending reports/photos, then pulls live nearby hazards
  Future<void> syncNow({LatLng? userLocation, double radiusMeters = 5000}) async {
    if (_isSyncing) return;
    if (SupabaseConfig.clientOrNull == null) return;
    _isSyncing = true;
    _lastError = null;
    notifyListeners();

    try {
      // 1. Upload local pending reports and media
      await _uploadPendingReports();

      // 2. Fetch nearby hazards from cloud using provided or last known location
      final targetLoc =
          userLocation ?? LocationService.instance.lastKnownLocation;
      await fetchNearbyHazards(targetLoc, radiusMeters);

      _lastSyncTime = DateTime.now();
      checkPendingUploads();
    } catch (e) {
      _lastError = e.toString();
      debugPrint('[SyncService] Sync error: $e');
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Uploads a local image file to Supabase Storage and returns its public URL.
  Future<String?> _uploadMediaToStorage(
    String localPath, {
    required String storageBaseName,
  }) async {
    if (_isRemoteUrl(localPath)) return localPath;
    if (localPath.isEmpty) return null;

    final localFile = File(localPath);
    if (!await localFile.exists()) return null;

    final isPng = localPath.toLowerCase().endsWith('.png');
    try {
      final Uint8List? payloadBytes =
          isPng ? await localFile.readAsBytes() : await _compressImage(localFile);
      if (payloadBytes == null) return null;

      final ext = isPng ? 'png' : 'jpg';
      final contentType = isPng ? 'image/png' : 'image/jpeg';
      final storagePath = 'reports/$storageBaseName.$ext';

      await SupabaseConfig.client.storage
          .from(SupabaseConfig.hazardsBucket)
          .uploadBinary(
            storagePath,
            payloadBytes,
            fileOptions: FileOptions(
              contentType: contentType,
              upsert: true,
            ),
          );

      return SupabaseConfig.client.storage
          .from(SupabaseConfig.hazardsBucket)
          .getPublicUrl(storagePath);
    } catch (e) {
      _lastError = 'Storage upload failed: $e';
      debugPrint('[SyncService] Storage upload failed ($localPath): $e');
      return null;
    }
  }

  /// Ensures primary photo, depth relief map, and historical gallery photos are
  /// uploaded to Supabase Storage and persists returned public URLs locally.
  Future<DamageReport> _ensureReportMediaUploaded(DamageReport report) async {
    final repo = ReportRepository.instance;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    bool changed = false;

    String? imagePath = report.imagePath;
    if (imagePath != null && imagePath.isNotEmpty && !_isRemoteUrl(imagePath)) {
      final url = await _uploadMediaToStorage(
        imagePath,
        storageBaseName: '${report.id}_primary_$stamp',
      );
      if (url != null) {
        imagePath = url;
        changed = true;
      }
    }

    String? depthMapPath = report.depthMapPath;
    if (depthMapPath != null &&
        depthMapPath.isNotEmpty &&
        !_isRemoteUrl(depthMapPath)) {
      final url = await _uploadMediaToStorage(
        depthMapPath,
        storageBaseName: '${report.id}_depth_$stamp',
      );
      if (url != null) {
        depthMapPath = url;
        changed = true;
      }
    }

    final updatedGallery = <String>[];
    for (int i = 0; i < report.galleryPhotos.length; i++) {
      final item = report.galleryPhotos[i];
      if (item.isEmpty) continue;
      if (_isRemoteUrl(item)) {
        if (!updatedGallery.contains(item)) updatedGallery.add(item);
        continue;
      }

      final url = await _uploadMediaToStorage(
        item,
        storageBaseName: '${report.id}_gallery_${i}_$stamp',
      );
      if (url != null) {
        if (!updatedGallery.contains(url)) updatedGallery.add(url);
        changed = true;
      } else {
        // Retain local path for future retry if offline/failed
        if (!updatedGallery.contains(item)) updatedGallery.add(item);
      }
    }

    if (!changed) return report;

    final updated = report.copyWith(
      imagePath: imagePath,
      depthMapPath: depthMapPath,
      galleryPhotos: updatedGallery,
    );
    await repo.updateReport(updated);
    return updated;
  }

  /// Builds the canonical Supabase column payload for [report].
  Map<String, dynamic> _buildSupabasePayload(
    DamageReport report, {
    String? currentUserId,
  }) {
    final publicImageUrl = _isRemoteUrl(report.imagePath) ? report.imagePath : null;
    final publicDepthUrl =
        _isRemoteUrl(report.depthMapPath) ? report.depthMapPath : null;
    final publicGallery =
        report.galleryPhotos.where(_isRemoteUrl).toList();
    final detectionsData = report.detections.map((d) => d.toMap()).toList();
    final reporterName = report.reportedBy.trim().toLowerCase() == 'you'
        ? AuthService.instance.displayName
        : report.reportedBy;

    return {
      'id': report.id,
      'user_id': report.userId ?? currentUserId,
      'damage_type': report.damageType,
      'severity': report.severity,
      'latitude': report.latitude,
      'longitude': report.longitude,
      'address': report.address,
      'confidence_score': report.confidenceScore,
      'damage_area_sq_m': report.damageAreaSqM,
      'crack_width_mm': report.crackWidthMm,
      'estimated_depth_cm': report.estimatedDepthCm,
      'relative_drop_percent': report.relativeDropPercent,
      'road_rim_level': report.roadRimLevel,
      'cavity_floor_level': report.cavityFloorLevel,
      'depth_recommended_action': report.depthRecommendedAction,
      'status': toCloudStatus(report),
      'image_url': publicImageUrl,
      'depth_map_url': publicDepthUrl,
      'detections': detectionsData,
      'notes': report.notes,
      'reported_by': reporterName,
      'created_at': report.timestamp.toUtc().toIso8601String(),
      'verification_count': report.verificationCount,
      'upvoted_user_ids': report.upvotedUserIds,
      'resolve_votes_count': report.resolveVotesCount,
      'resolve_voted_user_ids': report.resolveVotedUserIds,
      'last_verified_at':
          (report.lastVerifiedAt ?? report.timestamp).toUtc().toIso8601String(),
      'parent_report_id': report.parentReportId,
      'division': report.division,
      'district': report.district,
      'upazilla': report.upazilla,
      'road_name': report.roadName,
      'is_false_detection': report.isFalseDetection,
      'engineer_notes': report.engineerNotes,
      'visual_hash': report.visualHash,
      'gallery_photos': publicGallery,
    };
  }

  /// Uploads all pending local reports, media, and merged gallery photos to Supabase
  Future<int> _uploadPendingReports() async {
    final repo = ReportRepository.instance;
    final currentUserId = SupabaseConfig.client.auth.currentUser?.id;
    final all = List<DamageReport>.from(repo.reports);
    int uploadedCount = 0;

    for (final report in all) {
      if (ReportRepository.isNoDamageType(report.damageType)) continue;
      final isLocalOwnCapture = report.userId == null ||
          report.userId == currentUserId ||
          report.reportedBy.trim().toLowerCase() == 'you';
      final hasPendingMedia = _hasLocalMedia(report);

      // Avoid re-upserting unchanged community reports or already-synced records every 40s
      if (!isLocalOwnCapture && !hasPendingMedia) continue;
      if (!hasPendingMedia &&
          _lastSyncedSignatures[report.id] == _computeSyncSignature(report)) {
        continue;
      }

      final syncedMediaReport = await _ensureReportMediaUploaded(report);

      try {
        await SupabaseConfig.client
            .from('damage_reports')
            .upsert(_buildSupabasePayload(
              syncedMediaReport,
              currentUserId: currentUserId,
            ));
        _lastSyncedSignatures[syncedMediaReport.id] =
            _computeSyncSignature(syncedMediaReport);
        uploadedCount++;
      } catch (e) {
        debugPrint('[SyncService] Database upsert failed for ${report.id}: $e');
      }
    }

    return uploadedCount;
  }

  /// Immediately push an updated or voted report (plus any new local photos) to Supabase
  Future<void> syncReport(DamageReport report) async {
    final client = SupabaseConfig.clientOrNull;
    if (client == null) return;
    try {
      final currentUserId = client.auth.currentUser?.id;
      final syncedMediaReport = await _ensureReportMediaUploaded(report);
      await client.from('damage_reports').upsert(
            _buildSupabasePayload(
              syncedMediaReport,
              currentUserId: currentUserId,
            ),
          );
      _lastSyncedSignatures[syncedMediaReport.id] =
          _computeSyncSignature(syncedMediaReport);
      debugPrint('[SyncService] Synced report & media to Supabase: ${report.id}');
    } catch (e) {
      debugPrint('[SyncService] Error syncing report to Supabase: $e');
    }
  }

  /// Query nearby road hazards submitted by other users or web authority
  Future<int> fetchNearbyHazards(LatLng userLocation, double radiusMeters) async {
    try {
      List<dynamic> records = [];
      final bool tryRpc = _nearbyRpcUnavailableUntil == null ||
          DateTime.now().isAfter(_nearbyRpcUnavailableUntil!);

      if (tryRpc) {
        try {
          records = await SupabaseConfig.client.rpc(
            'get_nearby_hazards',
            params: {
              'user_lat': userLocation.latitude,
              'user_lon': userLocation.longitude,
              'radius_meters': radiusMeters,
            },
          );
          _nearbyRpcUnavailableUntil = null;
        } on PostgrestException catch (e) {
          if (e.code == 'PGRST202' ||
              e.message.contains('get_nearby_hazards')) {
            // Avoid repeating 404 RPC calls every 40s if function isn't deployed yet
            _nearbyRpcUnavailableUntil =
                DateTime.now().add(const Duration(minutes: 10));
          }
          records = await _fetchNearbyFallback(userLocation, radiusMeters);
        } catch (_) {
          records = await _fetchNearbyFallback(userLocation, radiusMeters);
        }
      } else {
        records = await _fetchNearbyFallback(userLocation, radiusMeters);
      }

      final repo = ReportRepository.instance;
      int newCount = 0;

      for (final raw in records) {
        final map = Map<String, dynamic>.from(raw as Map);
        final id = map['id']?.toString() ?? '';
        if (id.isEmpty) continue;

        final report = _parseReportFromMap(map);
        _lastSyncedSignatures[id] = _computeSyncSignature(report);
        final existingIndex = repo.reports.indexWhere((r) => r.id == id);
        if (existingIndex == -1) {
          await repo.addReport(report);
          newCount++;
        } else {
          final existing = repo.reports[existingIndex];
          final merged = _mergeRemoteReport(existing, report);
          if (merged != null) {
            await repo.updateReport(merged);
          }
        }
      }

      return newCount;
    } catch (e) {
      debugPrint('[SyncService] Fetch nearby error: $e');
      return 0;
    }
  }

  Future<List<dynamic>> _fetchNearbyFallback(
    LatLng userLocation,
    double radiusMeters,
  ) async {
    final latDelta = radiusMeters / 111320.0;
    final cosLat =
        math.cos(userLocation.latitude * math.pi / 180.0).abs().clamp(0.01, 1.0);
    final lonDelta = radiusMeters / (111320.0 * cosLat);

    return await SupabaseConfig.client
        .from('damage_reports')
        .select('*')
        .neq('status', 'rejected')
        .gte('latitude', userLocation.latitude - latDelta)
        .lte('latitude', userLocation.latitude + latDelta)
        .gte('longitude', userLocation.longitude - lonDelta)
        .lte('longitude', userLocation.longitude + lonDelta)
        .order('created_at', ascending: false)
        .limit(200);
  }

  /// Merges authoritative remote fields into [existing] without overwriting
  /// un-uploaded local media paths. Returns `null` when nothing changed.
  DamageReport? _mergeRemoteReport(DamageReport existing, DamageReport remote) {
    final mergedGallery = <String>[];
    for (final p in remote.galleryPhotos) {
      if (p.isNotEmpty && !mergedGallery.contains(p)) mergedGallery.add(p);
    }
    for (final p in existing.galleryPhotos) {
      // Preserve local un-uploaded photos; drop stale local paths only once synced remotely
      if (p.isNotEmpty && !_isRemoteUrl(p) && !mergedGallery.contains(p)) {
        mergedGallery.add(p);
      }
    }

    final mergedImage = _isRemoteUrl(remote.imagePath)
        ? remote.imagePath
        : (existing.imagePath ?? remote.imagePath);
    final mergedDepthMap = _isRemoteUrl(remote.depthMapPath)
        ? remote.depthMapPath
        : (existing.depthMapPath ?? remote.depthMapPath);

    final galleryChanged = mergedGallery.length != existing.galleryPhotos.length ||
        !mergedGallery.every(existing.galleryPhotos.contains);

    final changed = existing.status != remote.status ||
        existing.verificationCount != remote.verificationCount ||
        existing.resolveVotesCount != remote.resolveVotesCount ||
        existing.imagePath != mergedImage ||
        existing.depthMapPath != mergedDepthMap ||
        existing.estimatedDepthCm != (remote.estimatedDepthCm ?? existing.estimatedDepthCm) ||
        existing.visualHash != (remote.visualHash ?? existing.visualHash) ||
        existing.engineerNotes != (remote.engineerNotes ?? existing.engineerNotes) ||
        existing.priorityScore != remote.priorityScore ||
        existing.isFalseDetection != remote.isFalseDetection ||
        galleryChanged;

    if (!changed) return null;

    return existing.copyWith(
      status: remote.status,
      verificationCount: math.max(existing.verificationCount, remote.verificationCount),
      resolveVotesCount: math.max(existing.resolveVotesCount, remote.resolveVotesCount),
      upvotedUserIds: remote.upvotedUserIds.isNotEmpty
          ? remote.upvotedUserIds
          : existing.upvotedUserIds,
      resolveVotedUserIds: remote.resolveVotedUserIds.isNotEmpty
          ? remote.resolveVotedUserIds
          : existing.resolveVotedUserIds,
      lastVerifiedAt: remote.lastVerifiedAt ?? existing.lastVerifiedAt,
      imagePath: mergedImage,
      depthMapPath: mergedDepthMap,
      estimatedDepthCm: remote.estimatedDepthCm ?? existing.estimatedDepthCm,
      relativeDropPercent:
          remote.relativeDropPercent ?? existing.relativeDropPercent,
      roadRimLevel: remote.roadRimLevel ?? existing.roadRimLevel,
      cavityFloorLevel: remote.cavityFloorLevel ?? existing.cavityFloorLevel,
      depthRecommendedAction:
          remote.depthRecommendedAction ?? existing.depthRecommendedAction,
      detections: remote.detections.isNotEmpty
          ? remote.detections
          : existing.detections,
      division: remote.division ?? existing.division,
      district: remote.district ?? existing.district,
      upazilla: remote.upazilla ?? existing.upazilla,
      roadName: remote.roadName ?? existing.roadName,
      priorityScore: remote.priorityScore,
      isFalseDetection: remote.isFalseDetection,
      engineerNotes: remote.engineerNotes ?? existing.engineerNotes,
      visualHash: remote.visualHash ?? existing.visualHash,
      galleryPhotos: mergedGallery,
    );
  }

  DamageReport _parseReportFromMap(Map<String, dynamic> map) {
    final detectionsList = (map['detections'] as List<dynamic>?)
            ?.map((d) => DetectedHazard.fromMap(
                Map<String, dynamic>.from(d as Map)))
            .toList() ??
        const [];

    return DamageReport(
      id: map['id']?.toString() ?? '',
      userId: map['user_id']?.toString(),
      damageType: map['damage_type']?.toString() ?? 'Pothole',
      severity: map['severity']?.toString() ?? 'Medium',
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      address: map['address']?.toString() ?? 'Reported Hazard',
      timestamp: (DateTime.tryParse(map['created_at']?.toString() ?? '') ??
              DateTime.now())
          .toLocal(),
      status: map['status']?.toString() ?? 'pending',
      confidenceScore:
          (map['confidence_score'] as num?)?.toDouble() ?? 0.85,
      reportedBy: map['reported_by']?.toString() ?? 'Community',
      damageAreaSqM: (map['damage_area_sq_m'] as num?)?.toDouble(),
      crackWidthMm: (map['crack_width_mm'] as num?)?.toDouble(),
      estimatedDepthCm: (map['estimated_depth_cm'] as num?)?.toDouble(),
      depthMapPath: (map['depth_map_url'] ?? map['depthMapPath'])?.toString(),
      relativeDropPercent: (map['relative_drop_percent'] as num?)?.toDouble(),
      roadRimLevel: (map['road_rim_level'] as num?)?.toDouble(),
      cavityFloorLevel: (map['cavity_floor_level'] as num?)?.toDouble(),
      depthRecommendedAction:
          (map['depth_recommended_action'] ?? map['depthRecommendedAction'])
              ?.toString(),
      notes: map['notes']?.toString(),
      imagePath: map['image_url']?.toString(),
      detections: detectionsList,
      verificationCount: (map['verification_count'] as num?)?.toInt() ?? 1,
      upvotedUserIds: (map['upvoted_user_ids'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      resolveVotesCount: (map['resolve_votes_count'] as num?)?.toInt() ?? 0,
      resolveVotedUserIds: (map['resolve_voted_user_ids'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      lastVerifiedAt:
          DateTime.tryParse(map['last_verified_at']?.toString() ?? '')
              ?.toLocal(),
      parentReportId: map['parent_report_id']?.toString(),
      division: map['division']?.toString(),
      district: map['district']?.toString(),
      upazilla: map['upazilla']?.toString(),
      roadName: (map['road_name'] ?? map['roadName'])?.toString(),
      priorityScore: ((map['priority_score'] ?? map['priorityScore']) as num?)?.toDouble() ?? 0.0,
      isFalseDetection: map['is_false_detection'] == true || map['isFalseDetection'] == 1,
      engineerNotes: (map['engineer_notes'] ?? map['engineerNotes'])?.toString(),
      visualHash: (map['visual_hash'] ?? map['visualHash'])?.toString(),
      galleryPhotos: (map['gallery_photos'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }

  /// Fetches the latest municipal field-crew repair proof and engineer verification
  /// for a hazard report from Supabase (`repair_proofs` + `engineer_verifications`).
  Future<RepairProofRecord?> fetchRepairProofForReport(String reportId) async {
    final client = SupabaseConfig.clientOrNull;
    if (client == null || reportId.isEmpty) return null;
    try {
      final proofRow = await client
          .from('repair_proofs')
          .select()
          .eq('report_id', reportId)
          .order('submitted_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (proofRow == null) return null;

      final verifRow = await client
          .from('engineer_verifications')
          .select()
          .eq('report_id', reportId)
          .order('verified_at', ascending: false)
          .limit(1)
          .maybeSingle();

      return RepairProofRecord.fromMaps(
        proofMap: Map<String, dynamic>.from(proofRow),
        verificationMap:
            verifRow != null ? Map<String, dynamic>.from(verifRow) : null,
      );
    } catch (e) {
      debugPrint('[SyncService] fetchRepairProofForReport error: $e');
      return null;
    }
  }

  /// Fetches cached road hazard density metrics for an Upazilla/District from
  /// Supabase `view_upazilla_hazard_density`.
  Future<UpazillaDensityStats?> fetchUpazillaRoadHealth({
    required String upazilla,
    required String district,
    bool forceRefresh = false,
  }) {
    final key = '${upazilla.toLowerCase()}|${district.toLowerCase()}';
    if (!forceRefresh && _cachedHealthKey == key && _cachedHealthFuture != null) {
      return _cachedHealthFuture!;
    }
    _cachedHealthKey = key;
    _cachedHealthFuture = _loadUpazillaRoadHealth(
      upazilla: upazilla,
      district: district,
    );
    return _cachedHealthFuture!;
  }

  Future<UpazillaDensityStats?> _loadUpazillaRoadHealth({
    required String upazilla,
    required String district,
  }) async {
    final client = SupabaseConfig.clientOrNull;
    if (client == null) return null;
    try {
      final exact = await client
          .from('view_upazilla_hazard_density')
          .select()
          .ilike('upazilla_en', upazilla)
          .limit(1)
          .maybeSingle();

      if (exact != null) {
        return UpazillaDensityStats.fromMap(Map<String, dynamic>.from(exact));
      }

      final fallback = await client
          .from('view_upazilla_hazard_density')
          .select()
          .ilike('district_en', district)
          .limit(1)
          .maybeSingle();

      if (fallback != null) {
        return UpazillaDensityStats.fromMap(Map<String, dynamic>.from(fallback));
      }
      return null;
    } catch (e) {
      debugPrint('[SyncService] fetchUpazillaRoadHealth error: $e');
      return null;
    }
  }

  /// Compress camera image to max 1280px and JPEG quality 80 for fast cloud storage
  Future<Uint8List?> _compressImage(File file) async {
    try {
      final rawBytes = await file.readAsBytes();
      final decoded = img.decodeImage(rawBytes);
      if (decoded == null) return rawBytes;

      img.Image resized = decoded;
      if (decoded.width > 1280 || decoded.height > 1280) {
        resized = img.copyResize(
          decoded,
          width: decoded.width > decoded.height ? 1280 : null,
          height: decoded.height >= decoded.width ? 1280 : null,
        );
      }

      return Uint8List.fromList(img.encodeJpg(resized, quality: 80));
    } catch (e) {
      debugPrint('[SyncService] Compression failed, using raw: $e');
      try {
        return await file.readAsBytes();
      } catch (_) {
        return null;
      }
    }
  }
}
