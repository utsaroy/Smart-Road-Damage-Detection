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

  bool get isSyncing => _isSyncing;
  DateTime? get lastSyncTime => _lastSyncTime;
  String? get lastError => _lastError;
  int get pendingUploads => _pendingUploads;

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

      // 2. Fetch nearby hazards from cloud if user location is available
      if (userLocation != null) {
        await fetchNearbyHazards(userLocation, radiusMeters);
      }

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
        });
        uploadedCount++;
      } catch (e) {
        debugPrint('[SyncService] Database upsert failed for ${report.id}: $e');
      }
    }

    return uploadedCount;
  }

  /// Query nearby road hazards submitted by other users or web authority
  Future<int> fetchNearbyHazards(LatLng userLocation, double radiusMeters) async {
    try {
      final List<dynamic> records = await SupabaseConfig.client.rpc(
        'get_nearby_hazards',
        params: {
          'user_lat': userLocation.latitude,
          'user_lon': userLocation.longitude,
          'radius_meters': radiusMeters,
        },
      );

      final repo = ReportRepository.instance;
      int newCount = 0;

      for (final raw in records) {
        final map = Map<String, dynamic>.from(raw as Map);
        final id = map['id']?.toString() ?? '';
        if (id.isEmpty) continue;

        // Check if report already exists locally
        final existingIndex = repo.reports.indexWhere((r) => r.id == id);
        if (existingIndex == -1) {
          final detectionsList = (map['detections'] as List<dynamic>?)
                  ?.map((d) => DetectedHazard.fromMap(
                      Map<String, dynamic>.from(d as Map)))
                  .toList() ??
              const [];

          final report = DamageReport(
            id: id,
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
          );

          await repo.addReport(report);
          newCount++;
        }
      }

      return newCount;
    } catch (e) {
      debugPrint('[SyncService] Fetch nearby error: $e');
      return 0;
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
