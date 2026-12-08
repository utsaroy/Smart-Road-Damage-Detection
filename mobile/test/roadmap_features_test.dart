import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';
import 'package:amar_path/core/compass_service.dart';
import 'package:amar_path/core/database_service.dart';
import 'package:amar_path/core/depth_anything_estimator.dart';
import 'package:amar_path/core/detection_service.dart';
import 'package:amar_path/core/geo_tagger.dart';
import 'package:amar_path/core/models.dart';
import 'package:amar_path/core/report_repository.dart';

Uint8List _encodeCheckerboardPng({int brightness = 200, bool uniform = false}) {
  final canvas = img.Image(width: 96, height: 96);
  for (int y = 0; y < 96; y++) {
    for (int x = 0; x < 96; x++) {
      final int v;
      if (uniform) {
        v = brightness;
      } else {
        v = ((x ~/ 4 + y ~/ 4) % 2 == 0) ? brightness : (brightness ~/ 4);
      }
      canvas.setPixelRgba(x, y, v, v, v, 255);
    }
  }
  return Uint8List.fromList(img.encodePng(canvas));
}

void main() {
  setUpAll(() {
    DatabaseService.enableInMemoryForTest();
  });

  tearDownAll(() {
    ReportRepository.instance.disposeTimersForTest();
  });

  group('Roadmap Features Tests', () {
    test('estimateDefectMetrics computes area for potholes and width for cracks', () {
      final potholeMetrics = DetectionService.estimateDefectMetrics(const [
        DetectedHazard(
          rect: Rect.fromLTWH(0.2, 0.3, 0.3, 0.25),
          confidence: 0.91,
          label: 'Potholes',
        ),
      ]);
      expect(potholeMetrics.damageAreaSqM, isNotNull);
      expect(potholeMetrics.damageAreaSqM!, greaterThan(0.05));
      expect(potholeMetrics.crackWidthMm, isNull);

      final multiMetrics = DetectionService.estimateDefectMetrics(const [
        DetectedHazard(
          rect: Rect.fromLTWH(0.1, 0.2, 0.2, 0.2),
          confidence: 0.85,
          label: 'Potholes',
        ),
        DetectedHazard(
          rect: Rect.fromLTWH(0.4, 0.3, 0.15, 0.45),
          confidence: 0.88,
          label: 'Alligator Crack',
        ),
      ]);
      expect(multiMetrics.damageAreaSqM, isNotNull);
      expect(multiMetrics.damageAreaSqM!, greaterThan(potholeMetrics.damageAreaSqM!));
      expect(multiMetrics.crackWidthMm, isNotNull);
      expect(multiMetrics.crackWidthMm!, greaterThanOrEqualTo(10.0));
    });

    test('evaluateImageQualityFromBytes accepts sharp patterns and flags dark/blurry frames', () {
      final sharpBytes = _encodeCheckerboardPng(brightness: 210);
      final sharpRes = DetectionService.evaluateImageQualityFromBytes(sharpBytes);
      expect(sharpRes.isAcceptable, true);
      expect(sharpRes.blurScore, greaterThan(12.0));

      final darkBytes = _encodeCheckerboardPng(brightness: 8, uniform: true);
      final darkRes = DetectionService.evaluateImageQualityFromBytes(darkBytes);
      expect(darkRes.isAcceptable, false);
      expect(darkRes.isTooDark, true);

      final blurryFlatBytes = _encodeCheckerboardPng(brightness: 120, uniform: true);
      final blurryRes =
          DetectionService.evaluateImageQualityFromBytes(blurryFlatBytes);
      expect(blurryRes.isAcceptable, false);
      expect(blurryRes.isTooBlurry, true);
    });

    test('CompassService forward cone filters out hazards behind driver', () async {
      final repo = ReportRepository.instance;
      repo.clearAllReports();

      const userLoc = LatLng(23.8103, 90.4125);
      // ~60m North of user (bearing ~0 deg)
      await repo.addReport(DamageReport(
        id: 'north-ahead',
        damageType: 'Potholes',
        severity: 'Critical',
        latitude: 23.81085,
        longitude: 90.4125,
        address: 'Northbound Lane',
        timestamp: DateTime.now(),
        status: 'pending',
        confidenceScore: 0.94,
        reportedBy: 'You',
      ));

      // ~55m South of user (bearing ~180 deg)
      await repo.addReport(DamageReport(
        id: 'south-behind',
        damageType: 'Potholes',
        severity: 'High',
        latitude: 23.8098,
        longitude: 90.4125,
        address: 'Behind Vehicle',
        timestamp: DateTime.now(),
        status: 'pending',
        confidenceScore: 0.89,
        reportedBy: 'You',
      ));

      final brngNorth = CompassService.bearingBetween(
        userLoc.latitude,
        userLoc.longitude,
        23.81085,
        90.4125,
      );
      expect(brngNorth < 5 || brngNorth > 355, true);

      // Driving heading North (0 deg): only north-ahead stays in forwardOnly mode
      final forwardOnlyAlerts = repo.getAlertsNearLocation(
        userLoc,
        headingDegrees: 0.0,
        forwardOnly: true,
      );
      expect(forwardOnlyAlerts.map((a) => a.id).toList(), ['north-ahead']);

      // Without forwardOnly: both appear, with ahead hazard prioritized first
      final allAlerts = repo.getAlertsNearLocation(
        userLoc,
        headingDegrees: 0.0,
        forwardOnly: false,
      );
      expect(allAlerts.first.id, 'north-ahead');
      expect(allAlerts.length, 2);

      repo.clearAllReports();
    });

    test('ReportRepository recordDistanceTraveled accumulates valid deltas and ignores spikes', () {
      final repo = ReportRepository.instance;
      final beforeKm = repo.stats.kmCovered;

      // Ignore tiny jitter (<4m) and GPS jumps (>400m)
      repo.recordDistanceTraveled(1.5);
      repo.recordDistanceTraveled(950.0);
      expect(repo.stats.kmCovered, beforeKm);

      // Accumulate realistic 250m segment
      repo.recordDistanceTraveled(250.0);
      expect(repo.stats.kmCovered, closeTo(beforeKm + 0.25, 0.01));
    });

    test('RepairProofRecord and UpazillaDensityStats deserialize cloud rows accurately', () {
      final proof = RepairProofRecord.fromMaps(
        proofMap: {
          'id': 'prf-1',
          'report_id': 'RPT-100',
          'before_image_url': 'https://example.com/before.jpg',
          'after_image_url': 'https://example.com/after.jpg',
          'materials_used': ['Cold-mix asphalt 50kg', 'Bitumen 10L'],
          'repair_cost_bdt': 8500,
          'crew_notes': 'Compacted and sealed',
          'submitted_at': '2026-11-24T12:00:00Z',
        },
        verificationMap: {
          'status': 'certified_repaired',
          'engineer_remarks': 'Surface flush and meets spec',
          'verified_at': '2026-11-24T16:00:00Z',
        },
      );
      expect(proof.materialsUsed.length, 2);
      expect(proof.repairCostBdt, 8500.0);
      expect(proof.engineerDecision, 'certified_repaired');

      final density = UpazillaDensityStats.fromMap({
        'division_en': 'Dhaka',
        'division_bn': 'ঢাকা',
        'district_en': 'Dhaka',
        'district_bn': 'ঢাকা',
        'upazilla_en': 'Dhanmondi',
        'upazilla_bn': 'ধানমন্ডি',
        'road_network_km': 142.5,
        'total_hazards': 18,
        'critical_hazards': 4,
        'pending_repairs': 7,
        'resolved_hazards': 11,
        'hazard_density_per_km': 0.13,
      });
      expect(density.upazillaBn, 'ধানমন্ডি');
      expect(density.hazardDensityPerKm, 0.13);
    });

    test('GeoTagger.resolve enforces Bangladesh bounds and resolves Comilla/Sylhet/Chittagong accurately', () {
      final outsideZero = GeoTagger.resolve(0.0, 0.0);
      expect(outsideZero.division, 'Outside Bangladesh');

      final outsideLondon = GeoTagger.resolve(51.5074, -0.1278);
      expect(outsideLondon.division, 'Outside Bangladesh');

      final comilla = GeoTagger.resolve(23.46, 91.18);
      expect(comilla.district, 'Comilla');
      expect(comilla.upazilla, 'Comilla Adarsha Sadar');

      final sylhet = GeoTagger.resolve(24.89, 91.87);
      expect(sylhet.division, 'Sylhet');

      final ctg = GeoTagger.resolve(22.35, 91.83);
      expect(ctg.division, 'Chittagong');
      expect(ctg.district, 'Chittagong');
    });

    test('DepthAnythingEstimator handles flat noise, full-width edge boxes, and non-finite heatmap buffers safely', () {
      const size = 518;
      // 1. Flat road surface (tiny sensor jitter <= 0.005) should report 0.0 cm instead of clamping up to 2.5 cm
      final flatBuffer = Float32List(size * size);
      for (int i = 0; i < flatBuffer.length; i++) {
        flatBuffer[i] = 0.50 + ((i % 3) * 0.0005);
      }
      final flatAnalysis = DepthAnythingEstimator.instance
          .calculatePotholeDepthAnalysisForTest(
        flatBuffer,
        const Rect.fromLTWH(0.25, 0.25, 0.5, 0.5),
        0.0,
        1.0,
      );
      expect(flatAnalysis.depthCm, 0.0);
      expect(flatAnalysis.relativeDropPercent, 0.0);

      // 2. Edge-to-edge full-width pothole box with lower-than-vertical-rim disparity inside center
      final fullWidthBuffer = Float32List(size * size)
        ..fillRange(0, size * size, 0.8);
      for (int y = 200; y < 320; y++) {
        for (int x = 10; x < 508; x++) {
          fullWidthBuffer[y * size + x] = 0.55;
        }
      }
      final edgeAnalysis = DepthAnythingEstimator.instance
          .calculatePotholeDepthAnalysisForTest(
        fullWidthBuffer,
        const Rect.fromLTWH(0.0, 0.35, 1.0, 0.35),
        0.0,
        1.0,
      );
      expect(edgeAnalysis.depthCm, greaterThan(2.5));

      // 3. Non-finite values in heatmap buffer should safely encode a valid PNG without NaN crashes
      fullWidthBuffer[0] = double.nan;
      fullWidthBuffer[1] = double.infinity;
      final pngBytes =
          DepthAnythingEstimator.renderHeatmapBytesForTest(fullWidthBuffer);
      expect(pngBytes, isNotNull);
      expect(pngBytes!.isNotEmpty, true);
    });
  });
}

