import 'dart:async';
import 'dart:io';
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

    if (eventType == PostgresChangeEvent.insert) {
      if (existingIndex == -1) {
        await repo.addReport(report);
        debugPrint(
            '[SyncService] Realtime: New hazard received from another device -> $id (${report.damageType})');
        notifyListeners();
      }
    } else if (eventType == PostgresChangeEvent.update) {
      if (existingIndex != -1) {
        await repo.updateReport(report);
        debugPrint(
            '[SyncService] Realtime: Hazard updated -> $id (status: ${report.status})');
        notifyListeners();
      }
    }
  }

  /// Count reports that have local file photos and have not yet been uploaded to cloud
  int checkPendingUploads() {
    final repo = ReportRepository.instance;
    _pendingUploads = repo.reports.where((r) {
      if (r.imagePath == null || r.imagePath!.isEmpty) return false;
      return !r.imagePath!.startsWith('http://') &&
          !r.imagePath!.startsWith('https://');
    }).length;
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
      // 1. Upload local pending reports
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

  /// Uploads all pending local reports and their capture photos to Supabase
  Future<int> _uploadPendingReports() async {
    final repo = ReportRepository.instance;
    final all = List<DamageReport>.from(repo.reports);
    int uploadedCount = 0;

    for (final report in all) {
      String? cloudImageUrl = report.imagePath;

      // If photo is local, upload to Supabase Storage first
      if (report.imagePath != null &&
          report.imagePath!.isNotEmpty &&
          !report.imagePath!.startsWith('http://') &&
          !report.imagePath!.startsWith('https://')) {
        final localFile = File(report.imagePath!);
        if (await localFile.exists()) {
          try {
            final compressed = await _compressImage(localFile);
            if (compressed != null) {
              final fileName =
                  '${report.id}_${DateTime.now().millisecondsSinceEpoch}.jpg';
              final storagePath = 'reports/$fileName';

              await SupabaseConfig.client.storage
                  .from(SupabaseConfig.hazardsBucket)
                  .uploadBinary(
                    storagePath,
                    compressed,
                    fileOptions: const FileOptions(
                      contentType: 'image/jpeg',
                      upsert: true,
                    ),
                  );

              cloudImageUrl = SupabaseConfig.client.storage
                  .from(SupabaseConfig.hazardsBucket)
                  .getPublicUrl(storagePath);

              // Update in-memory repository and local SQLite with the new cloud URL
              final updated = report.copyWith(imagePath: cloudImageUrl);
              await repo.updateReport(updated);
              debugPrint('[SyncService] Photo uploaded successfully for ${report.id} -> $cloudImageUrl');
            }
          } catch (e) {
            _lastError = 'Storage upload failed: $e';
            debugPrint('[SyncService] Storage upload failed for ${report.id}: $e');
          }
        }
      }

      // Only pass public HTTP URLs to remote database, never raw local device file paths
      final publicImageUrl = (cloudImageUrl != null &&
              (cloudImageUrl.startsWith('http://') ||
                  cloudImageUrl.startsWith('https://')))
          ? cloudImageUrl
          : null;

      // Upsert report row into Supabase PostgreSQL
      try {
        final userId = SupabaseConfig.client.auth.currentUser?.id;
        final detectionsData =
            report.detections.map((d) => d.toMap()).toList();

        await SupabaseConfig.client.from('damage_reports').upsert({
          'id': report.id,
          'user_id': userId,
          'damage_type': report.damageType,
          'severity': report.severity,
          'latitude': report.latitude,
          'longitude': report.longitude,
          'address': report.address,
          'confidence_score': report.confidenceScore,
          'damage_area_sq_m': report.damageAreaSqM,
          'crack_width_mm': report.crackWidthMm,
          'estimated_depth_cm': report.estimatedDepthCm,
          'status': report.status,
          'image_url': publicImageUrl,
          'detections': detectionsData,
          'reported_by': AuthService.instance.displayName,
          'created_at': report.timestamp.toUtc().toIso8601String(),
          'verification_count': report.verificationCount,
          'upvoted_user_ids': report.upvotedUserIds,
          'resolve_votes_count': report.resolveVotesCount,
          'resolve_voted_user_ids': report.resolveVotedUserIds,
          'last_verified_at': (report.lastVerifiedAt ?? report.timestamp).toUtc().toIso8601String(),
          'parent_report_id': report.parentReportId,
          'division': report.division,
          'district': report.district,
          'upazilla': report.upazilla,
          'road_name': report.roadName,
          'is_false_detection': report.isFalseDetection,
          'engineer_notes': report.engineerNotes,
        });
        uploadedCount++;
      } catch (e) {
        debugPrint('[SyncService] Database upsert failed for ${report.id}: $e');
      }
    }

    return uploadedCount;
  }

  /// Immediately push an updated or voted report to Supabase
  Future<void> syncReport(DamageReport report) async {
    final client = SupabaseConfig.clientOrNull;
    if (client == null) return;
    try {
      final userId = client.auth.currentUser?.id;
      final detectionsData = report.detections.map((d) => d.toMap()).toList();
      await client.from('damage_reports').upsert({
        'id': report.id,
        'user_id': userId,
        'damage_type': report.damageType,
        'severity': report.severity,
        'latitude': report.latitude,
        'longitude': report.longitude,
        'address': report.address,
        'confidence_score': report.confidenceScore,
        'status': report.status,
        'verification_count': report.verificationCount,
        'upvoted_user_ids': report.upvotedUserIds,
        'resolve_votes_count': report.resolveVotesCount,
        'resolve_voted_user_ids': report.resolveVotedUserIds,
        'last_verified_at': (report.lastVerifiedAt ?? report.timestamp).toUtc().toIso8601String(),
        'parent_report_id': report.parentReportId,
        'detections': detectionsData,
        'division': report.division,
        'district': report.district,
        'upazilla': report.upazilla,
        'road_name': report.roadName,
        'is_false_detection': report.isFalseDetection,
        'engineer_notes': report.engineerNotes,
      });
      debugPrint('[SyncService] Synced report vote to Supabase: ${report.id}');
    } catch (e) {
      debugPrint('[SyncService] Error syncing report to Supabase: $e');
    }
  }

  /// Query nearby road hazards submitted by other users or web authority
  Future<int> fetchNearbyHazards(LatLng userLocation, double radiusMeters) async {
    try {
      List<dynamic> records = [];
      try {
        records = await SupabaseConfig.client.rpc(
          'get_nearby_hazards',
          params: {
            'user_lat': userLocation.latitude,
            'user_lon': userLocation.longitude,
            'radius_meters': radiusMeters,
          },
        );
      } catch (_) {
        // Fallback: direct table select for active non-rejected reports
        records = await SupabaseConfig.client
            .from('damage_reports')
            .select('*')
            .neq('status', 'rejected')
            .order('created_at', ascending: false)
            .limit(100);
      }

      final repo = ReportRepository.instance;
      int newCount = 0;

      for (final raw in records) {
        final map = Map<String, dynamic>.from(raw as Map);
        final id = map['id']?.toString() ?? '';
        if (id.isEmpty) continue;

        final report = _parseReportFromMap(map);
        final existingIndex = repo.reports.indexWhere((r) => r.id == id);
        if (existingIndex == -1) {
          await repo.addReport(report);
          newCount++;
        } else {
          final existing = repo.reports[existingIndex];
          if (existing.status != report.status ||
              existing.verificationCount != report.verificationCount ||
              existing.resolveVotesCount != report.resolveVotesCount ||
              (existing.imagePath == null && report.imagePath != null) ||
              existing.engineerNotes != report.engineerNotes) {
            await repo.updateReport(existing.copyWith(
              status: report.status,
              verificationCount: report.verificationCount,
              resolveVotesCount: report.resolveVotesCount,
              upvotedUserIds: report.upvotedUserIds,
              resolveVotedUserIds: report.resolveVotedUserIds,
              lastVerifiedAt: report.lastVerifiedAt,
              imagePath: report.imagePath ?? existing.imagePath,
              division: report.division ?? existing.division,
              district: report.district ?? existing.district,
              upazilla: report.upazilla ?? existing.upazilla,
              roadName: report.roadName ?? existing.roadName,
              priorityScore: report.priorityScore,
              isFalseDetection: report.isFalseDetection,
              engineerNotes: report.engineerNotes ?? existing.engineerNotes,
            ));
          }
        }
      }

      return newCount;
    } catch (e) {
      debugPrint('[SyncService] Fetch nearby error: $e');
      return 0;
    }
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
      timestamp: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now(),
      status: map['status']?.toString() ?? 'detected',
      confidenceScore:
          (map['confidence_score'] as num?)?.toDouble() ?? 0.85,
      reportedBy: map['reported_by']?.toString() ?? 'Community',
      damageAreaSqM: (map['damage_area_sq_m'] as num?)?.toDouble(),
      crackWidthMm: (map['crack_width_mm'] as num?)?.toDouble(),
      estimatedDepthCm: (map['estimated_depth_cm'] as num?)?.toDouble(),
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
      lastVerifiedAt: DateTime.tryParse(map['last_verified_at']?.toString() ?? ''),
      parentReportId: map['parent_report_id']?.toString(),
      division: map['division']?.toString(),
      district: map['district']?.toString(),
      upazilla: map['upazilla']?.toString(),
      roadName: (map['road_name'] ?? map['roadName'])?.toString(),
      priorityScore: ((map['priority_score'] ?? map['priorityScore']) as num?)?.toDouble() ?? 0.0,
      isFalseDetection: map['is_false_detection'] == true || map['isFalseDetection'] == 1,
      engineerNotes: (map['engineer_notes'] ?? map['engineerNotes'])?.toString(),
    );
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
