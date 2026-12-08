import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:amar_path/core/auth_service.dart';
import 'package:amar_path/core/database_service.dart';
import 'package:amar_path/core/models.dart';
import 'package:amar_path/core/sync_service.dart';
import 'package:amar_path/core/report_repository.dart';

void main() {
  setUpAll(() {
    DatabaseService.enableInMemoryForTest();
  });

  tearDownAll(() {
    ReportRepository.instance.disposeTimersForTest();
  });

  group('Database & Model Serialization Tests', () {
    test('DamageReport toDatabaseMap and fromMap round-trip', () {
      final now = DateTime.now();
      final report = DamageReport(
        id: 'test-123',
        damageType: 'Pothole Cluster (2 Defects)',
        severity: 'Critical',
        latitude: 23.8103,
        longitude: 90.4125,
        address: 'Mirpur Road, Dhaka',
        timestamp: now,
        status: 'detected',
        confidenceScore: 0.94,
        reportedBy: 'You',
        damageAreaSqM: 0.42,
        notes: 'Deep road cavity',
        imagePath: '/data/user/0/road_captures/img1.jpg',
        crackWidthMm: 12.5,
        estimatedDepthCm: 6.0,
        depthMapPath: '/data/user/0/depth_heatmaps/img1_relief.png',
        visualHash: '0123456789abcdef',
        galleryPhotos: const [
          '/data/user/0/road_captures/img1.jpg',
          '/data/user/0/road_captures/img2.jpg',
        ],
        detections: const [
          DetectedHazard(
            rect: Rect.fromLTWH(0.1, 0.2, 0.3, 0.4),
            confidence: 0.95,
            label: 'Pothole',
            depthCm: 6.0,
          ),
          DetectedHazard(
            rect: Rect.fromLTWH(0.5, 0.6, 0.2, 0.3),
            confidence: 0.88,
            label: 'Pothole',
          ),
        ],
        userId: 'user-uuid-456',
        imageWidth: 640,
        imageHeight: 640,
      );

      final dbMap = report.toDatabaseMap();

      expect(dbMap['id'], 'test-123');
      expect(dbMap['userId'], 'user-uuid-456');
      expect(dbMap['damageType'], 'Pothole Cluster (2 Defects)');
      expect(dbMap['severity'], 'Critical');
      expect(dbMap['detections'], isA<String>()); // Serialized as JSON string in DB
      expect(dbMap['galleryPhotos'], isA<String>());
      expect(dbMap['visualHash'], '0123456789abcdef');

      // Deserialize back from DB map
      final restored = DamageReport.fromMap(dbMap);

      expect(restored.id, 'test-123');
      expect(restored.userId, 'user-uuid-456');
      expect(restored.damageType, 'Pothole Cluster (2 Defects)');
      expect(restored.severity, 'Critical');
      expect(restored.latitude, 23.8103);
      expect(restored.longitude, 90.4125);
      expect(restored.visualHash, '0123456789abcdef');
      expect(restored.depthMapPath, '/data/user/0/depth_heatmaps/img1_relief.png');
      expect(restored.allPhotos, [
        '/data/user/0/road_captures/img1.jpg',
        '/data/user/0/road_captures/img2.jpg',
      ]);
      expect(restored.detections.length, 2);
      expect(restored.detections[0].label, 'Pothole');
      expect(restored.detections[0].confidence, 0.95);
      expect(restored.detections[0].depthCm, 6.0);
      expect(restored.detections[1].confidence, 0.88);
    });

    test('DamageReport parses snake_case cloud fields correctly', () {
      final cloudMap = {
        'id': 'cloud-99',
        'user_id': 'other-device-user-789',
        'damage_type': 'Longitudinal Crack',
        'severity': 'Medium',
        'latitude': 23.75,
        'longitude': 90.38,
        'address': 'Dhanmondi, Dhaka',
        'created_at': DateTime.now().toIso8601String(),
        'status': 'verified_repaired',
        'confidence_score': 0.87,
        'reported_by': 'Rahim',
        'image_url': 'https://example.com/primary.jpg',
        'depth_map_url': 'https://example.com/depth.png',
        'estimated_depth_cm': 7.5,
        'relative_drop_percent': 24.0,
        'visual_hash': 'fedcba9876543210',
        'gallery_photos': ['https://example.com/followup1.jpg'],
        'engineer_notes': 'Cold-mix patched and verified.',
      };

      final parsed = DamageReport.fromMap(cloudMap);
      expect(parsed.id, 'cloud-99');
      expect(parsed.userId, 'other-device-user-789');
      expect(parsed.reportedBy, 'Rahim');
      expect(parsed.imagePath, 'https://example.com/primary.jpg');
      expect(parsed.depthMapPath, 'https://example.com/depth.png');
      expect(parsed.estimatedDepthCm, 7.5);
      expect(parsed.relativeDropPercent, 24.0);
      expect(parsed.visualHash, 'fedcba9876543210');
      expect(parsed.allPhotos, [
        'https://example.com/primary.jpg',
        'https://example.com/followup1.jpg',
      ]);
      expect(parsed.isResolved, true);
      expect(parsed.isClosed, true);
      expect(parsed.isPendingResolution, false);
    });

    test('SyncService maps mobile statuses to canonical Supabase statuses', () {
      DamageReport makeReport({
        required String status,
        String damageType = 'Pothole',
        bool isFalseDetection = false,
      }) =>
          DamageReport(
            id: 's-1',
            damageType: damageType,
            severity: 'High',
            latitude: 23.81,
            longitude: 90.41,
            address: 'Dhaka',
            timestamp: DateTime.now(),
            status: status,
            confidenceScore: 0.9,
            reportedBy: 'You',
            isFalseDetection: isFalseDetection,
          );

      expect(SyncService.toCloudStatus(makeReport(status: 'detected')), 'pending');
      expect(SyncService.toCloudStatus(makeReport(status: 'pending_resolution')), 'pending');
      expect(SyncService.toCloudStatus(makeReport(status: 'resolved')), 'verified_repaired');
      expect(SyncService.toCloudStatus(makeReport(status: 'assigned')), 'assigned');
      expect(SyncService.toCloudStatus(makeReport(status: 'under_repair')), 'under_repair');
      expect(SyncService.toCloudStatus(makeReport(status: 'rework_required')), 'rework_required');
      expect(
        SyncService.toCloudStatus(
          makeReport(status: 'resolved', damageType: 'No Damage Detected'),
        ),
        'rejected',
      );
      expect(
        SyncService.toCloudStatus(
          makeReport(status: 'detected', isFalseDetection: true),
        ),
        'rejected',
      );
    });

    test('ReportRepository keeps pending/active hazards visible, hides rejected, and stacks gallery on upvote', () async {
      final repo = ReportRepository.instance;
      repo.clearAllReports();

      final activePending = DamageReport(
        id: 'rep-pending',
        damageType: 'Potholes',
        severity: 'High',
        latitude: 23.8103,
        longitude: 90.4125,
        address: 'Road 1',
        timestamp: DateTime.now(),
        status: 'pending',
        confidenceScore: 0.91,
        reportedBy: 'Community',
        imagePath: 'https://example.com/a.jpg',
      );

      final verifiedRepaired = DamageReport(
        id: 'rep-fixed',
        damageType: 'Potholes',
        severity: 'Medium',
        latitude: 23.81031,
        longitude: 90.41251,
        address: 'Road 1',
        timestamp: DateTime.now(),
        status: 'verified_repaired',
        confidenceScore: 0.85,
        reportedBy: 'Community',
      );

      final rejected = DamageReport(
        id: 'rep-false',
        damageType: 'Potholes',
        severity: 'Low',
        latitude: 23.81032,
        longitude: 90.41252,
        address: 'Road 1',
        timestamp: DateTime.now(),
        status: 'rejected',
        confidenceScore: 0.50,
        reportedBy: 'Community',
      );

      await repo.addReport(activePending);
      await repo.addReport(verifiedRepaired);
      await repo.addReport(rejected);

      expect(repo.detectedReports.map((r) => r.id), containsAll(['rep-pending', 'rep-fixed']));
      expect(repo.detectedReports.map((r) => r.id), isNot(contains('rep-false')));

      final nearbyCandidates = repo.findNearbyHazards(
        latitude: 23.8103,
        longitude: 90.4125,
        damageType: 'Potholes',
        thresholdMeters: 18.0,
      );
      expect(nearbyCandidates.map((c) => c.id).toList(), ['rep-pending']);

      final voted = await repo.upvoteHazard(
        'rep-pending',
        userId: 'user-2',
        photoPath: '/local/followup.jpg',
        syncRemote: false,
      );
      expect(voted, true);
      final updated = repo.getReportById('rep-pending')!;
      expect(updated.verificationCount, 2);
      expect(updated.allPhotos, ['https://example.com/a.jpg', '/local/followup.jpg']);

      repo.clearAllReports();
    });

    test('ReportRepository.savedCaptures and stats include only own valid primary hazards', () async {
      final repo = ReportRepository.instance;
      repo.clearAllReports();

      DamageReport makeReport({
        required String id,
        String damageType = 'Potholes',
        String status = 'detected',
        String reportedBy = 'You',
        String? parentReportId,
        bool isFalseDetection = false,
      }) =>
          DamageReport(
            id: id,
            damageType: damageType,
            severity: 'High',
            latitude: 23.81,
            longitude: 90.41,
            address: 'Road 1',
            timestamp: DateTime.now(),
            status: status,
            confidenceScore: 0.90,
            reportedBy: reportedBy,
            parentReportId: parentReportId,
            isFalseDetection: isFalseDetection,
          );

      await repo.addReport(makeReport(id: 'own-active', status: 'pending'));
      await repo.addReport(makeReport(id: 'own-resolved', status: 'verified_repaired'));
      await repo.addReport(makeReport(id: 'community-hazard', reportedBy: 'Community'));
      await repo.addReport(makeReport(id: 'own-clean-road', damageType: 'No Damage Detected', status: 'resolved'));
      await repo.addReport(makeReport(id: 'own-rejected', status: 'rejected'));
      await repo.addReport(makeReport(id: 'own-false', isFalseDetection: true));
      await repo.addReport(makeReport(id: 'own-child-merge', parentReportId: 'own-active'));

      expect(repo.savedCaptures.map((r) => r.id).toSet(), {'own-active', 'own-resolved'});
      expect(repo.stats.totalCaptures, 2);
      expect(repo.stats.resolvedIssues, 1);
      expect(repo.stats.detectedDamages, 2);

      final defaultResult = DetectionResult(report: makeReport(id: 'res-default'));
      expect(defaultResult.saveOutcome, DetectionSaveOutcome.savedNew);

      repo.clearAllReports();
    });

    test('HazardAlert toMap and fromMap round-trip', () {
      final now = DateTime.now();
      final alert = HazardAlert(
        id: 'HZD-001',
        title: 'Critical Pothole',
        severity: 'Critical',
        distanceMeters: 45.0,
        address: 'Airport Road',
        damageType: 'Pothole',
        lastReported: now,
        latitude: 23.85,
        longitude: 90.40,
        isActive: true,
      );

      final map = alert.toMap();
      expect(map['isActive'], 1);

      final restored = HazardAlert.fromMap(map);
      expect(restored.id, 'HZD-001');
      expect(restored.title, 'Critical Pothole');
      expect(restored.isActive, true);
    });

    test('ReportRepository.updateReport syncs alert active state and voteResolveHazard preserves active repair status', () async {
      final repo = ReportRepository.instance;
      repo.clearAllReports();

      final underRepair = DamageReport(
        id: 'rep-work-1',
        damageType: 'Potholes',
        severity: 'High',
        latitude: 23.8103,
        longitude: 90.4125,
        address: 'Banani Road 11',
        timestamp: DateTime.now(),
        status: 'under_repair',
        confidenceScore: 0.90,
        reportedBy: 'Community',
      );
      await repo.addReport(underRepair);
      expect(DamageReport.isActiveRepairWorkStatus(underRepair.status), true);
      expect(underRepair.isPendingResolution, false);

      final voted = await repo.voteResolveHazard(
        'rep-work-1',
        userId: 'citizen-voter-1',
        syncRemote: false,
      );
      expect(voted, true);
      expect(repo.getReportById('rep-work-1')!.status, 'under_repair');

      // Closing the report remotely/locally should deactivate its HZD-<id> alert
      await repo.updateReport(
        repo.getReportById('rep-work-1')!.copyWith(status: 'verified_repaired'),
      );
      final alert = repo.alerts.firstWhere((a) => a.id == 'HZD-rep-work-1');
      expect(alert.isActive, false);

      repo.clearAllReports();
    });

    test('SyncService parent-first ordering, voter union merge, and signature coverage', () {
      final t1 = DateTime.utc(2026, 12, 1, 10, 0);
      final t2 = DateTime.utc(2026, 12, 1, 10, 5);
      final child = DamageReport(
        id: 'child-1',
        parentReportId: 'parent-1',
        damageType: 'Potholes',
        severity: 'High',
        latitude: 23.81,
        longitude: 90.41,
        address: 'Dhaka',
        timestamp: t1,
        status: 'pending',
        confidenceScore: 0.88,
        reportedBy: 'You',
        upvotedUserIds: const ['u-local'],
        resolveVotedUserIds: const ['r-local'],
        galleryPhotos: const ['/local/un-uploaded.jpg'],
      );
      final parent = DamageReport(
        id: 'parent-1',
        damageType: 'Potholes',
        severity: 'High',
        latitude: 23.81,
        longitude: 90.41,
        address: 'Dhaka',
        timestamp: t2,
        status: 'pending',
        confidenceScore: 0.92,
        reportedBy: 'You',
      );

      final sorted = SyncService.sortPendingReportsForTest([child, parent]);
      expect(sorted.map((r) => r.id).toList(), ['parent-1', 'child-1']);

      final remoteUpdate = child.copyWith(
        status: 'assigned',
        upvotedUserIds: const ['u-remote'],
        resolveVotedUserIds: const ['r-remote'],
        verificationCount: 2,
        resolveVotesCount: 2,
        galleryPhotos: const ['https://example.com/remote.jpg'],
        isFalseDetection: false,
      );

      final merged =
          SyncService.instance.mergeRemoteReportForTest(child, remoteUpdate)!;
      expect(merged.status, 'assigned');
      expect(merged.upvotedUserIds.toSet(), {'u-local', 'u-remote'});
      expect(merged.resolveVotedUserIds.toSet(), {'r-local', 'r-remote'});
      expect(
        merged.galleryPhotos,
        ['https://example.com/remote.jpg', '/local/un-uploaded.jpg'],
      );

      final sigBase = SyncService.instance.computeSyncSignatureForTest(merged);
      final sigFalse = SyncService.instance.computeSyncSignatureForTest(
        merged.copyWith(isFalseDetection: true),
      );
      expect(sigFalse, isNot(sigBase));
    });

    test('AuthService.signOut triggers ReportRepository session cleanup', () async {
      final repo = ReportRepository.instance;
      repo.clearAllReports();

      await repo.addReport(DamageReport(
        id: 'signout-local-1',
        damageType: 'Potholes',
        severity: 'Medium',
        latitude: 23.81,
        longitude: 90.41,
        address: 'Dhaka',
        timestamp: DateTime.now(),
        status: 'detected',
        confidenceScore: 0.8,
        reportedBy: 'You',
      ));
      expect(repo.reports.length, 1);

      await AuthService.instance.signOut();
      expect(repo.reports, isEmpty);
      expect(repo.alerts, isEmpty);
      expect(repo.stats.kmCovered, 0.0);
    });

    test('ReportRepository radar toggle bumps alertSettingsVersion without rebuilding captures', () {
      final repo = ReportRepository.instance;
      final beforeCaptures = repo.capturesVersion.value;
      final beforeSettings = repo.alertSettingsVersion.value;
      final initialRadar = repo.radarActive;

      repo.toggleRadarActive(!initialRadar);
      expect(repo.radarActive, !initialRadar);
      expect(repo.alertSettingsVersion.value, beforeSettings + 1);
      expect(repo.capturesVersion.value, beforeCaptures);

      // Repeated call with same value should be a no-op
      repo.toggleRadarActive(!initialRadar);
      expect(repo.alertSettingsVersion.value, beforeSettings + 1);

      repo.toggleRadarActive(initialRadar);
      expect(repo.radarActive, initialRadar);
      expect(repo.alertSettingsVersion.value, beforeSettings + 2);
      expect(repo.capturesVersion.value, beforeCaptures);
    });
  });
}
