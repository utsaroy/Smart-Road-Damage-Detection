import 'dart:convert';
import 'package:flutter/material.dart';

/// Represents a single road damage hazard detected by the YOLO model.
class DetectedHazard {
  final Rect rect; // Normalized coordinates 0.0 .. 1.0 (left, top, width, height)
  final double confidence; // Confidence score 0.0 .. 1.0
  final String label; // Detected class name ('Potholes', 'Longitudinal Crack', etc.)
  final double? depthCm; // Estimated depth in cm from MiDaS monocular depth model

  const DetectedHazard({
    required this.rect,
    required this.confidence,
    this.label = 'Potholes',
    this.depthCm,
  });

  double get areaFraction => rect.width * rect.height;

  Map<String, dynamic> toMap() => {
        'left': rect.left,
        'top': rect.top,
        'width': rect.width,
        'height': rect.height,
        'confidence': confidence,
        'label': label,
        if (depthCm != null) 'depthCm': depthCm,
      };

  factory DetectedHazard.fromMap(Map<String, dynamic> map) => DetectedHazard(
        rect: Rect.fromLTWH(
          (map['left'] as num).toDouble(),
          (map['top'] as num).toDouble(),
          (map['width'] as num).toDouble(),
          (map['height'] as num).toDouble(),
        ),
        confidence: (map['confidence'] as num).toDouble(),
        label: map['label'] as String? ?? 'Potholes',
        depthCm: (map['depthCm'] as num?)?.toDouble(),
      );

  DetectedHazard copyWith({
    Rect? rect,
    double? confidence,
    String? label,
    double? depthCm,
  }) =>
      DetectedHazard(
        rect: rect ?? this.rect,
        confidence: confidence ?? this.confidence,
        label: label ?? this.label,
        depthCm: depthCm ?? this.depthCm,
      );

  @override
  String toString() =>
      'DetectedHazard($label, ${(confidence * 100).toStringAsFixed(1)}%, $rect)';
}

/// Data models for the Smart Road System app.
class DamageReport {
  final String? userId;
  final String id;
  final String damageType;
  final String severity; // 'Critical', 'High', 'Medium', 'Low'
  final double latitude;
  final double longitude;
  final String address;
  final DateTime timestamp;
  final String status; // 'pending', 'processing', 'detected', 'resolved'
  final double confidenceScore;
  final String reportedBy;
  final double? damageAreaSqM;
  final String? notes;
  final String? imagePath; // Local file path from camera/gallery
  final double? crackWidthMm;
  final double? estimatedDepthCm;
  final String? depthMapPath;
  final double? relativeDropPercent;
  final double? roadRimLevel;
  final double? cavityFloorLevel;
  final String? depthRecommendedAction;
  final List<DetectedHazard> detections;
  final Rect? _legacyBoundingBox;
  final int? imageWidth;
  final int? imageHeight;
  final int verificationCount;
  final List<String> upvotedUserIds;
  final int resolveVotesCount;
  final List<String> resolveVotedUserIds;
  final DateTime? lastVerifiedAt;
  final String? parentReportId;
  final String? division;
  final String? district;
  final String? upazilla;
  final String? roadName;
  final double priorityScore;
  final bool isFalseDetection;
  final String? engineerNotes;

  const DamageReport({
    required this.id,
    this.userId,
    required this.damageType,
    required this.severity,
    required this.latitude,
    required this.longitude,
    required this.address,
    required this.timestamp,
    required this.status,
    required this.confidenceScore,
    required this.reportedBy,
    this.damageAreaSqM,
    this.notes,
    this.imagePath,
    this.crackWidthMm,
    this.estimatedDepthCm,
    this.depthMapPath,
    this.relativeDropPercent,
    this.roadRimLevel,
    this.cavityFloorLevel,
    this.depthRecommendedAction,
    this.detections = const [],
    Rect? boundingBox,
    this.imageWidth,
    this.imageHeight,
    this.verificationCount = 1,
    this.upvotedUserIds = const [],
    this.resolveVotesCount = 0,
    this.resolveVotedUserIds = const [],
    this.lastVerifiedAt,
    this.parentReportId,
    this.division,
    this.district,
    this.upazilla,
    this.roadName,
    this.priorityScore = 0.0,
    this.isFalseDetection = false,
    this.engineerNotes,
  }) : _legacyBoundingBox = boundingBox;

  /// Primary bounding box for backward compatibility with single-box views
  Rect? get boundingBox =>
      detections.isNotEmpty ? detections.first.rect : _legacyBoundingBox;

  int get defectCount => detections.length;
  bool get hasMultipleDefects => detections.length > 1;
  double get totalDamageAreaFraction =>
      detections.fold(0.0, (sum, d) => sum + d.areaFraction);
  bool get hasDepthAnalysis =>
      (estimatedDepthCm != null && estimatedDepthCm! > 0) ||
      (depthMapPath != null && depthMapPath!.isNotEmpty);

  DamageReport copyWith({
    String? id,
    String? userId,
    String? damageType,
    String? severity,
    double? latitude,
    double? longitude,
    String? address,
    DateTime? timestamp,
    String? status,
    double? confidenceScore,
    String? reportedBy,
    double? damageAreaSqM,
    String? notes,
    String? imagePath,
    double? crackWidthMm,
    double? estimatedDepthCm,
    String? depthMapPath,
    double? relativeDropPercent,
    double? roadRimLevel,
    double? cavityFloorLevel,
    String? depthRecommendedAction,
    List<DetectedHazard>? detections,
    Rect? boundingBox,
    int? imageWidth,
    int? imageHeight,
    int? verificationCount,
    List<String>? upvotedUserIds,
    int? resolveVotesCount,
    List<String>? resolveVotedUserIds,
    DateTime? lastVerifiedAt,
    String? parentReportId,
    String? division,
    String? district,
    String? upazilla,
    String? roadName,
    double? priorityScore,
    bool? isFalseDetection,
    String? engineerNotes,
  }) {
    return DamageReport(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      damageType: damageType ?? this.damageType,
      severity: severity ?? this.severity,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      address: address ?? this.address,
      timestamp: timestamp ?? this.timestamp,
      status: status ?? this.status,
      confidenceScore: confidenceScore ?? this.confidenceScore,
      reportedBy: reportedBy ?? this.reportedBy,
      damageAreaSqM: damageAreaSqM ?? this.damageAreaSqM,
      notes: notes ?? this.notes,
      imagePath: imagePath ?? this.imagePath,
      crackWidthMm: crackWidthMm ?? this.crackWidthMm,
      estimatedDepthCm: estimatedDepthCm ?? this.estimatedDepthCm,
      depthMapPath: depthMapPath ?? this.depthMapPath,
      relativeDropPercent: relativeDropPercent ?? this.relativeDropPercent,
      roadRimLevel: roadRimLevel ?? this.roadRimLevel,
      cavityFloorLevel: cavityFloorLevel ?? this.cavityFloorLevel,
      depthRecommendedAction:
          depthRecommendedAction ?? this.depthRecommendedAction,
      detections: detections ?? this.detections,
      boundingBox: boundingBox ?? _legacyBoundingBox,
      imageWidth: imageWidth ?? this.imageWidth,
      imageHeight: imageHeight ?? this.imageHeight,
      verificationCount: verificationCount ?? this.verificationCount,
      upvotedUserIds: upvotedUserIds ?? this.upvotedUserIds,
      resolveVotesCount: resolveVotesCount ?? this.resolveVotesCount,
      resolveVotedUserIds: resolveVotedUserIds ?? this.resolveVotedUserIds,
      lastVerifiedAt: lastVerifiedAt ?? this.lastVerifiedAt,
      parentReportId: parentReportId ?? this.parentReportId,
      division: division ?? this.division,
      district: district ?? this.district,
      upazilla: upazilla ?? this.upazilla,
      roadName: roadName ?? this.roadName,
      priorityScore: priorityScore ?? this.priorityScore,
      isFalseDetection: isFalseDetection ?? this.isFalseDetection,
      engineerNotes: engineerNotes ?? this.engineerNotes,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'user_id': userId,
      'damageType': damageType,
      'severity': severity,
      'latitude': latitude,
      'longitude': longitude,
      'address': address,
      'timestamp': timestamp.toIso8601String(),
      'status': status,
      'confidenceScore': confidenceScore,
      'reportedBy': reportedBy,
      'damageAreaSqM': damageAreaSqM,
      'notes': notes,
      'imagePath': imagePath,
      'crackWidthMm': crackWidthMm,
      'estimatedDepthCm': estimatedDepthCm,
      'depthMapPath': depthMapPath,
      'relativeDropPercent': relativeDropPercent,
      'roadRimLevel': roadRimLevel,
      'cavityFloorLevel': cavityFloorLevel,
      'depthRecommendedAction': depthRecommendedAction,
      'detections': detections.map((d) => d.toMap()).toList(),
      'bbox_left': boundingBox?.left,
      'bbox_top': boundingBox?.top,
      'bbox_right': boundingBox?.right,
      'bbox_bottom': boundingBox?.bottom,
      'imageWidth': imageWidth,
      'imageHeight': imageHeight,
      'verificationCount': verificationCount,
      'verification_count': verificationCount,
      'upvotedUserIds': upvotedUserIds,
      'upvoted_user_ids': upvotedUserIds,
      'resolveVotesCount': resolveVotesCount,
      'resolve_votes_count': resolveVotesCount,
      'resolveVotedUserIds': resolveVotedUserIds,
      'resolve_voted_user_ids': resolveVotedUserIds,
      'lastVerifiedAt': (lastVerifiedAt ?? timestamp).toIso8601String(),
      'last_verified_at': (lastVerifiedAt ?? timestamp).toIso8601String(),
      'parentReportId': parentReportId,
      'parent_report_id': parentReportId,
      'division': division,
      'district': district,
      'upazilla': upazilla,
      'roadName': roadName,
      'road_name': roadName,
      'priorityScore': priorityScore,
      'priority_score': priorityScore,
      'isFalseDetection': isFalseDetection ? 1 : 0,
      'is_false_detection': isFalseDetection,
      'engineerNotes': engineerNotes,
      'engineer_notes': engineerNotes,
    };
  }

  Map<String, dynamic> toDatabaseMap() {
    final map = toMap();
    map['detections'] = jsonEncode(detections.map((d) => d.toMap()).toList());
    map['upvotedUserIds'] = jsonEncode(upvotedUserIds);
    map['resolveVotedUserIds'] = jsonEncode(resolveVotedUserIds);
    map['isFalseDetection'] = isFalseDetection ? 1 : 0;
    map.remove('verification_count');
    map.remove('upvoted_user_ids');
    map.remove('resolve_votes_count');
    map.remove('resolve_voted_user_ids');
    map.remove('last_verified_at');
    map.remove('parent_report_id');
    map.remove('user_id');
    map.remove('is_false_detection');
    map.remove('priority_score');
    map.remove('road_name');
    map.remove('engineer_notes');
    return map;
  }

  factory DamageReport.fromMap(Map<String, dynamic> map) {
    Rect? box;
    if (map['bbox_left'] != null &&
        map['bbox_top'] != null &&
        map['bbox_right'] != null &&
        map['bbox_bottom'] != null) {
      box = Rect.fromLTRB(
        (map['bbox_left'] as num).toDouble(),
        (map['bbox_top'] as num).toDouble(),
        (map['bbox_right'] as num).toDouble(),
        (map['bbox_bottom'] as num).toDouble(),
      );
    }

    List<DetectedHazard> detectionsList = [];
    if (map['detections'] != null) {
      if (map['detections'] is String && (map['detections'] as String).isNotEmpty) {
        try {
          final decoded = jsonDecode(map['detections'] as String);
          if (decoded is List) {
            detectionsList = decoded
                .map((item) => DetectedHazard.fromMap(Map<String, dynamic>.from(item as Map)))
                .toList();
          }
        } catch (_) {}
      } else if (map['detections'] is List) {
        detectionsList = (map['detections'] as List)
            .map((item) =>
                DetectedHazard.fromMap(Map<String, dynamic>.from(item as Map)))
            .toList();
      }
    } else if (box != null) {
      detectionsList = [
        DetectedHazard(
          rect: box,
          confidence: (map['confidenceScore'] as num?)?.toDouble() ?? 0.0,
          label: map['damageType'] as String? ?? 'Pothole',
        ),
      ];
    }

    List<String> upvotedList = [];
    final rawUpvoted = map['upvotedUserIds'] ?? map['upvoted_user_ids'];
    if (rawUpvoted is String && rawUpvoted.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawUpvoted);
        if (decoded is List) upvotedList = decoded.map((e) => e.toString()).toList();
      } catch (_) {}
    } else if (rawUpvoted is List) {
      upvotedList = rawUpvoted.map((e) => e.toString()).toList();
    }

    List<String> resolveVotedList = [];
    final rawResolveVoted = map['resolveVotedUserIds'] ?? map['resolve_voted_user_ids'];
    if (rawResolveVoted is String && rawResolveVoted.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawResolveVoted);
        if (decoded is List) resolveVotedList = decoded.map((e) => e.toString()).toList();
      } catch (_) {}
    } else if (rawResolveVoted is List) {
      resolveVotedList = rawResolveVoted.map((e) => e.toString()).toList();
    }

    return DamageReport(
      id: map['id']?.toString() ?? '',
      userId: map['userId'] as String? ?? map['user_id'] as String?,
      damageType:
          (map['damageType'] ?? map['damage_type'])?.toString() ?? 'Pothole',
      severity: map['severity']?.toString() ?? 'Medium',
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      address: map['address'] as String? ?? 'Unknown Location',
      timestamp: DateTime.tryParse(map['timestamp'] as String? ??
              map['created_at'] as String? ??
              '') ??
          DateTime.now(),
      status: map['status'] as String? ?? 'detected',
      confidenceScore:
          ((map['confidenceScore'] ?? map['confidence_score']) as num?)
                  ?.toDouble() ??
              0.0,
      reportedBy: map['reportedBy'] as String? ??
          map['reported_by'] as String? ??
          'Community',
      damageAreaSqM: (map['damageAreaSqM'] as num?)?.toDouble(),
      notes: map['notes'] as String?,
      imagePath: map['imagePath'] as String?,
      crackWidthMm: (map['crackWidthMm'] as num?)?.toDouble(),
      estimatedDepthCm: (map['estimatedDepthCm'] as num?)?.toDouble(),
      depthMapPath: map['depthMapPath'] as String?,
      relativeDropPercent:
          (map['relativeDropPercent'] as num?)?.toDouble(),
      roadRimLevel: (map['roadRimLevel'] as num?)?.toDouble(),
      cavityFloorLevel: (map['cavityFloorLevel'] as num?)?.toDouble(),
      depthRecommendedAction: map['depthRecommendedAction'] as String?,
      detections: detectionsList,
      boundingBox: box,
      imageWidth: map['imageWidth'] as int?,
      imageHeight: map['imageHeight'] as int?,
      verificationCount:
          (map['verificationCount'] ?? map['verification_count'] as num?)
                  ?.toInt() ??
              1,
      upvotedUserIds: upvotedList,
      resolveVotesCount:
          (map['resolveVotesCount'] ?? map['resolve_votes_count'] as num?)
                  ?.toInt() ??
              0,
      resolveVotedUserIds: resolveVotedList,
      lastVerifiedAt: DateTime.tryParse(map['lastVerifiedAt'] as String? ??
              map['last_verified_at'] as String? ??
              '') ??
          DateTime.tryParse(map['timestamp'] as String? ??
              map['created_at'] as String? ??
              ''),
      parentReportId:
          (map['parentReportId'] ?? map['parent_report_id']) as String?,
      division: map['division'] as String?,
      district: map['district'] as String?,
      upazilla: map['upazilla'] as String?,
      roadName: (map['roadName'] ?? map['road_name']) as String?,
      priorityScore:
          ((map['priorityScore'] ?? map['priority_score']) as num?)
                  ?.toDouble() ??
              0.0,
      isFalseDetection: map['isFalseDetection'] == 1 ||
          map['is_false_detection'] == true,
      engineerNotes:
          (map['engineerNotes'] ?? map['engineer_notes']) as String?,
    );
  }

  bool get isPendingResolution =>
      resolveVotesCount > 0 || status.toLowerCase() == 'pending_resolution';

  IconData get statusIcon {
    if (isPendingResolution) return Icons.build_circle_outlined;
    switch (status.toLowerCase()) {
      case 'pending':
        return Icons.hourglass_empty;
      case 'processing':
        return Icons.sync;
      case 'detected':
        return Icons.check_circle_outline;
      case 'resolved':
        return Icons.task_alt;
      default:
        return Icons.help_outline;
    }
  }

  Color get statusColor {
    if (isPendingResolution) return Colors.amber;
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.grey;
      case 'processing':
        return Colors.blue;
      case 'detected':
        return Colors.orange;
      case 'resolved':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }
}

class HazardAlert {
  final String id;
  final String title;
  final String severity;
  final double distanceMeters;
  final String address;
  final String damageType;
  final DateTime lastReported;
  final double latitude;
  final double longitude;
  final bool isActive;

  const HazardAlert({
    required this.id,
    required this.title,
    required this.severity,
    required this.distanceMeters,
    required this.address,
    required this.damageType,
    required this.lastReported,
    this.latitude = 23.8103,
    this.longitude = 90.4125,
    this.isActive = true,
  });

  HazardAlert copyWith({
    String? id,
    String? title,
    String? severity,
    double? distanceMeters,
    String? address,
    String? damageType,
    DateTime? lastReported,
    double? latitude,
    double? longitude,
    bool? isActive,
  }) {
    return HazardAlert(
      id: id ?? this.id,
      title: title ?? this.title,
      severity: severity ?? this.severity,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      address: address ?? this.address,
      damageType: damageType ?? this.damageType,
      lastReported: lastReported ?? this.lastReported,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      isActive: isActive ?? this.isActive,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'severity': severity,
      'distanceMeters': distanceMeters,
      'address': address,
      'damageType': damageType,
      'lastReported': lastReported.toIso8601String(),
      'latitude': latitude,
      'longitude': longitude,
      'isActive': isActive ? 1 : 0,
    };
  }

  factory HazardAlert.fromMap(Map<String, dynamic> map) {
    return HazardAlert(
      id: map['id'] as String,
      title: map['title'] as String,
      severity: map['severity'] as String,
      distanceMeters: (map['distanceMeters'] as num?)?.toDouble() ?? 0.0,
      address: map['address'] as String? ?? '',
      damageType: map['damageType'] as String? ?? 'Pothole',
      lastReported:
          DateTime.tryParse(map['lastReported'] as String? ?? '') ??
          DateTime.now(),
      latitude: (map['latitude'] as num?)?.toDouble() ?? 23.8103,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 90.4125,
      isActive: (map['isActive'] as int? ?? 1) == 1,
    );
  }
}

class UserStats {
  final int totalCaptures;
  final int pendingProcessing;
  final int detectedDamages;
  final int resolvedIssues;
  final int alertsTriggered;
  final double kmCovered;

  const UserStats({
    required this.totalCaptures,
    required this.pendingProcessing,
    required this.detectedDamages,
    required this.resolvedIssues,
    required this.alertsTriggered,
    required this.kmCovered,
  });

  UserStats copyWith({
    int? totalCaptures,
    int? pendingProcessing,
    int? detectedDamages,
    int? resolvedIssues,
    int? alertsTriggered,
    double? kmCovered,
  }) {
    return UserStats(
      totalCaptures: totalCaptures ?? this.totalCaptures,
      pendingProcessing: pendingProcessing ?? this.pendingProcessing,
      detectedDamages: detectedDamages ?? this.detectedDamages,
      resolvedIssues: resolvedIssues ?? this.resolvedIssues,
      alertsTriggered: alertsTriggered ?? this.alertsTriggered,
      kmCovered: kmCovered ?? this.kmCovered,
    );
  }
}

/// Unified item for representing detected road damage or hazard alerts on the map and radar.
class MapHazardItem {
  final String id;
  final String title;
  final String damageType;
  final String severity;
  final double latitude;
  final double longitude;
  final String address;
  final DateTime timestamp;
  final double confidence;
  final String? imagePath;
  final bool isUserCapture;
  final DamageReport? sourceReport;
  final double distanceMeters;
  final int verificationCount;
  final int resolveVotesCount;
  final String? parentReportId;

  const MapHazardItem({
    required this.id,
    required this.title,
    required this.damageType,
    required this.severity,
    required this.latitude,
    required this.longitude,
    required this.address,
    required this.timestamp,
    required this.confidence,
    this.imagePath,
    this.isUserCapture = false,
    this.sourceReport,
    this.distanceMeters = 0.0,
    this.verificationCount = 1,
    this.resolveVotesCount = 0,
    this.parentReportId,
  });

  bool get isPendingResolution =>
      resolveVotesCount > 0 ||
      (sourceReport != null &&
          sourceReport!.status.toLowerCase() == 'pending_resolution');

  MapHazardItem copyWithDistance(double dist) {
    return MapHazardItem(
      id: id,
      title: title,
      damageType: damageType,
      severity: severity,
      latitude: latitude,
      longitude: longitude,
      address: address,
      timestamp: timestamp,
      confidence: confidence,
      imagePath: imagePath,
      isUserCapture: isUserCapture,
      sourceReport: sourceReport,
      distanceMeters: dist,
      verificationCount: verificationCount,
      resolveVotesCount: resolveVotesCount,
      parentReportId: parentReportId,
    );
  }
}

/// Result returned from Camera capture / simulated AI detection
class DetectionResult {
  final DamageReport report;
  final double confidence;
  final bool isRealLocation;
  final String? imageSource;

  DetectionResult({
    required this.report,
    double? confidence,
    this.isRealLocation = true,
    this.imageSource,
  }) : confidence = confidence ?? report.confidenceScore;
}
