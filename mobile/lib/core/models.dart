import 'dart:convert';
import 'package:flutter/material.dart';

double _parseDouble(dynamic value, [double fallback = 0.0]) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

double? _parseNullableDouble(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

int _parseInt(dynamic value, [int fallback = 0]) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

int? _parseNullableInt(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

/// Represents a single road damage hazard detected by the YOLO model.
class DetectedHazard {
  final Rect rect; // Normalized coordinates 0.0 .. 1.0 (left, top, width, height)
  final double confidence; // Confidence score 0.0 .. 1.0
  final String label; // Detected class name ('Potholes', 'Longitudinal Crack', etc.)
  final double? depthCm; // Estimated depth in cm from Depth Anything V2 monocular model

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
          _parseDouble(map['left']).clamp(0.0, 1.0),
          _parseDouble(map['top']).clamp(0.0, 1.0),
          _parseDouble(map['width']).clamp(0.0, 1.0),
          _parseDouble(map['height']).clamp(0.0, 1.0),
        ),
        confidence: _parseDouble(map['confidence']).clamp(0.0, 1.0),
        label: map['label']?.toString() ?? 'Potholes',
        depthCm: _parseNullableDouble(map['depthCm']),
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
  final String? visualHash; // 16-hex 64-bit dHash of primary defect crop
  final List<String> galleryPhotos; // Historical verification photos of this defect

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
    this.visualHash,
    this.galleryPhotos = const [],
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

  /// Returns all historical photos: primary photo followed by verification gallery captures
  List<String> get allPhotos {
    final list = <String>[];
    if (imagePath != null && imagePath!.isNotEmpty) list.add(imagePath!);
    for (final p in galleryPhotos) {
      if (!list.contains(p) && p.isNotEmpty) list.add(p);
    }
    return list;
  }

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
    String? visualHash,
    List<String>? galleryPhotos,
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
      visualHash: visualHash ?? this.visualHash,
      galleryPhotos: galleryPhotos ?? this.galleryPhotos,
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
      'timestamp': timestamp.toUtc().toIso8601String(),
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
      'lastVerifiedAt': (lastVerifiedAt ?? timestamp).toUtc().toIso8601String(),
      'last_verified_at': (lastVerifiedAt ?? timestamp).toUtc().toIso8601String(),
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
      'visualHash': visualHash,
      'visual_hash': visualHash,
      'galleryPhotos': galleryPhotos,
      'gallery_photos': galleryPhotos,
    };
  }

  Map<String, dynamic> toDatabaseMap() {
    final map = toMap();
    map['detections'] = jsonEncode(detections.map((d) => d.toMap()).toList());
    map['upvotedUserIds'] = jsonEncode(upvotedUserIds);
    map['resolveVotedUserIds'] = jsonEncode(resolveVotedUserIds);
    map['galleryPhotos'] = jsonEncode(galleryPhotos);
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
    map.remove('visual_hash');
    map.remove('gallery_photos');
    return map;
  }

  factory DamageReport.fromMap(Map<String, dynamic> map) {
    Rect? box;
    if (map['bbox_left'] != null &&
        map['bbox_top'] != null &&
        map['bbox_right'] != null &&
        map['bbox_bottom'] != null) {
      box = Rect.fromLTRB(
        _parseDouble(map['bbox_left']),
        _parseDouble(map['bbox_top']),
        _parseDouble(map['bbox_right']),
        _parseDouble(map['bbox_bottom']),
      );
    }

    List<DetectedHazard> detectionsList = [];
    if (map['detections'] != null) {
      if (map['detections'] is String && (map['detections'] as String).isNotEmpty) {
        try {
          final decoded = jsonDecode(map['detections'] as String);
          if (decoded is List) {
            detectionsList = decoded
                .whereType<Map>()
                .map((item) => DetectedHazard.fromMap(Map<String, dynamic>.from(item)))
                .toList();
          }
        } catch (_) {}
      } else if (map['detections'] is List) {
        detectionsList = (map['detections'] as List)
            .whereType<Map>()
            .map((item) => DetectedHazard.fromMap(Map<String, dynamic>.from(item)))
            .toList();
      }
    } else if (box != null) {
      detectionsList = [
        DetectedHazard(
          rect: box,
          confidence: _parseNullableDouble(
                map['confidenceScore'] ?? map['confidence_score'],
              ) ??
              0.0,
          label: (map['damageType'] ?? map['damage_type'])?.toString() ?? 'Potholes',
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

    List<String> galleryList = [];
    final rawGallery = map['galleryPhotos'] ?? map['gallery_photos'];
    if (rawGallery is List) {
      galleryList = rawGallery.map((e) => e.toString()).toList();
    } else if (rawGallery is String && rawGallery.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawGallery);
        if (decoded is List) {
          galleryList = decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {}
    }

    return DamageReport(
      id: map['id']?.toString() ?? '',
      userId: map['userId'] as String? ?? map['user_id'] as String?,
      damageType:
          (map['damageType'] ?? map['damage_type'])?.toString() ?? 'Pothole',
      severity: map['severity']?.toString() ?? 'Medium',
      latitude: _parseDouble(map['latitude']),
      longitude: _parseDouble(map['longitude']),
      address: map['address']?.toString() ?? 'Unknown Location',
      timestamp: (DateTime.tryParse(map['timestamp']?.toString() ??
                  map['created_at']?.toString() ??
                  '') ??
              DateTime.now())
          .toLocal(),
      status: map['status']?.toString() ?? 'detected',
      confidenceScore:
          _parseNullableDouble(map['confidenceScore'] ?? map['confidence_score']) ??
              0.0,
      reportedBy: map['reportedBy']?.toString() ??
          map['reported_by']?.toString() ??
          'Community',
      damageAreaSqM:
          _parseNullableDouble(map['damageAreaSqM'] ?? map['damage_area_sq_m']),
      notes: map['notes']?.toString(),
      imagePath: (map['imagePath'] ?? map['image_url'])?.toString(),
      crackWidthMm:
          _parseNullableDouble(map['crackWidthMm'] ?? map['crack_width_mm']),
      estimatedDepthCm: _parseNullableDouble(
        map['estimatedDepthCm'] ?? map['estimated_depth_cm'],
      ),
      depthMapPath: (map['depthMapPath'] ?? map['depth_map_url'])?.toString(),
      relativeDropPercent: _parseNullableDouble(
        map['relativeDropPercent'] ?? map['relative_drop_percent'],
      ),
      roadRimLevel:
          _parseNullableDouble(map['roadRimLevel'] ?? map['road_rim_level']),
      cavityFloorLevel: _parseNullableDouble(
        map['cavityFloorLevel'] ?? map['cavity_floor_level'],
      ),
      depthRecommendedAction:
          (map['depthRecommendedAction'] ?? map['depth_recommended_action'])
              ?.toString(),
      detections: detectionsList,
      boundingBox: box,
      imageWidth: _parseNullableInt(map['imageWidth'] ?? map['image_width']),
      imageHeight: _parseNullableInt(map['imageHeight'] ?? map['image_height']),
      verificationCount: _parseInt(
        map['verificationCount'] ?? map['verification_count'],
        1,
      ),
      upvotedUserIds: upvotedList,
      resolveVotesCount: _parseInt(
        map['resolveVotesCount'] ?? map['resolve_votes_count'],
        0,
      ),
      resolveVotedUserIds: resolveVotedList,
      lastVerifiedAt: (DateTime.tryParse(map['lastVerifiedAt']?.toString() ??
                  map['last_verified_at']?.toString() ??
                  '') ??
              DateTime.tryParse(map['timestamp']?.toString() ??
                  map['created_at']?.toString() ??
                  ''))
          ?.toLocal(),
      parentReportId:
          (map['parentReportId'] ?? map['parent_report_id'])?.toString(),
      division: map['division']?.toString(),
      district: map['district']?.toString(),
      upazilla: map['upazilla']?.toString(),
      roadName: (map['roadName'] ?? map['road_name'])?.toString(),
      priorityScore:
          _parseNullableDouble(map['priorityScore'] ?? map['priority_score']) ??
              0.0,
      isFalseDetection: map['isFalseDetection'] == 1 ||
          map['isFalseDetection'] == true ||
          map['is_false_detection'] == true ||
          map['is_false_detection'] == 1,
      engineerNotes:
          (map['engineerNotes'] ?? map['engineer_notes'])?.toString(),
      visualHash: (map['visualHash'] ?? map['visual_hash'])?.toString(),
      galleryPhotos: galleryList,
    );
  }

  static bool isResolvedStatus(String status) {
    final s = status.trim().toLowerCase();
    return s == 'resolved' || s == 'verified_repaired';
  }

  static bool isRejectedStatus(String status) {
    final s = status.trim().toLowerCase();
    return s == 'rejected';
  }

  static bool isClosedStatus(String status) =>
      isResolvedStatus(status) || isRejectedStatus(status);

  static bool isPendingResolutionStatus(String status) {
    final s = status.trim().toLowerCase();
    return s == 'pending_resolution' || s == 'repair_submitted';
  }

  /// Active municipal crew work statuses must not be masked by prior resolve votes.
  static bool isActiveRepairWorkStatus(String status) {
    final s = status.trim().toLowerCase();
    return s == 'assigned' || s == 'under_repair' || s == 'rework_required';
  }

  bool get isResolved => isResolvedStatus(status);
  bool get isRejected => isRejectedStatus(status);
  bool get isClosed => isClosedStatus(status) || isFalseDetection;

  bool get isPendingResolution =>
      !isClosed &&
      !isActiveRepairWorkStatus(status) &&
      (resolveVotesCount > 0 || isPendingResolutionStatus(status));

  IconData get statusIcon {
    if (isPendingResolution) return Icons.build_circle_outlined;
    switch (status.trim().toLowerCase()) {
      case 'pending':
        return Icons.hourglass_empty;
      case 'processing':
        return Icons.sync;
      case 'detected':
        return Icons.check_circle_outline;
      case 'assigned':
        return Icons.assignment_ind_outlined;
      case 'under_repair':
        return Icons.engineering_rounded;
      case 'repair_submitted':
      case 'pending_resolution':
        return Icons.build_circle_outlined;
      case 'rework_required':
        return Icons.replay_circle_filled_outlined;
      case 'resolved':
      case 'verified_repaired':
        return Icons.verified_rounded;
      case 'rejected':
        return Icons.block_outlined;
      default:
        return Icons.help_outline;
    }
  }

  Color get statusColor {
    if (isPendingResolution) return Colors.amber;
    switch (status.trim().toLowerCase()) {
      case 'pending':
        return Colors.deepOrange;
      case 'processing':
        return Colors.blue;
      case 'detected':
        return Colors.orange;
      case 'assigned':
        return Colors.indigo;
      case 'under_repair':
        return Colors.deepPurple;
      case 'repair_submitted':
      case 'pending_resolution':
        return Colors.amber;
      case 'rework_required':
        return Colors.redAccent;
      case 'resolved':
      case 'verified_repaired':
        return Colors.green;
      case 'rejected':
        return Colors.grey;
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
      'lastReported': lastReported.toUtc().toIso8601String(),
      'latitude': latitude,
      'longitude': longitude,
      'isActive': isActive ? 1 : 0,
    };
  }

  factory HazardAlert.fromMap(Map<String, dynamic> map) {
    return HazardAlert(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? 'Road Hazard',
      severity: map['severity']?.toString() ?? 'Medium',
      distanceMeters: _parseDouble(map['distanceMeters']),
      address: map['address']?.toString() ?? '',
      damageType: map['damageType']?.toString() ?? 'Potholes',
      lastReported:
          (DateTime.tryParse(map['lastReported']?.toString() ?? '') ??
                  DateTime.now())
              .toLocal(),
      latitude: _parseDouble(map['latitude'], 23.8103),
      longitude: _parseDouble(map['longitude'], 90.4125),
      isActive: _parseInt(map['isActive'], 1) == 1,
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
  final String? visualHash;
  final List<String> galleryPhotos;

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
    this.visualHash,
    this.galleryPhotos = const [],
  });

  bool get isResolved =>
      sourceReport != null && DamageReport.isResolvedStatus(sourceReport!.status);

  bool get isPendingResolution =>
      !isResolved &&
      (resolveVotesCount > 0 ||
          (sourceReport != null &&
              DamageReport.isPendingResolutionStatus(sourceReport!.status)));

  List<String> get allPhotos {
    final list = <String>[];
    if (imagePath != null && imagePath!.isNotEmpty) list.add(imagePath!);
    for (final p in galleryPhotos) {
      if (!list.contains(p) && p.isNotEmpty) list.add(p);
    }
    return list;
  }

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
      visualHash: visualHash,
      galleryPhotos: galleryPhotos,
    );
  }
}

/// Outcome of post-detection handling on CameraCaptureScreen.
enum DetectionSaveOutcome {
  savedNew,
  verifiedExisting,
  alreadyVerified,
  votedResolve,
  noDamage,
  error,
}

/// Result returned from Camera capture / AI detection pipeline.
class DetectionResult {
  final DamageReport report;
  final double confidence;
  final bool isRealLocation;
  final String? imageSource;
  final DetectionSaveOutcome saveOutcome;
  final String? errorMessage;

  bool get hasError => saveOutcome == DetectionSaveOutcome.error;

  DetectionResult({
    required this.report,
    double? confidence,
    this.isRealLocation = true,
    this.imageSource,
    this.saveOutcome = DetectionSaveOutcome.savedNew,
    this.errorMessage,
  }) : confidence = confidence ?? report.confidenceScore;
}

/// Official municipal crew repair proof + engineer verification linked to a hazard.
class RepairProofRecord {
  final String id;
  final String reportId;
  final String beforeImageUrl;
  final String afterImageUrl;
  final List<String> materialsUsed;
  final double repairCostBdt;
  final String? crewNotes;
  final DateTime submittedAt;
  final String? engineerDecision;
  final String? engineerRemarks;
  final DateTime? verifiedAt;

  const RepairProofRecord({
    required this.id,
    required this.reportId,
    required this.beforeImageUrl,
    required this.afterImageUrl,
    this.materialsUsed = const [],
    this.repairCostBdt = 0.0,
    this.crewNotes,
    required this.submittedAt,
    this.engineerDecision,
    this.engineerRemarks,
    this.verifiedAt,
  });

  factory RepairProofRecord.fromMaps({
    required Map<String, dynamic> proofMap,
    Map<String, dynamic>? verificationMap,
  }) {
    final rawMaterials = proofMap['materials_used'];
    List<String> mats = [];
    if (rawMaterials is List) {
      mats = rawMaterials.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
    } else if (rawMaterials is String && rawMaterials.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawMaterials);
        if (decoded is List) {
          mats = decoded.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
        }
      } catch (_) {
        mats = [rawMaterials];
      }
    }

    return RepairProofRecord(
      id: proofMap['id']?.toString() ?? '',
      reportId: proofMap['report_id']?.toString() ?? '',
      beforeImageUrl: proofMap['before_image_url']?.toString() ?? '',
      afterImageUrl: proofMap['after_image_url']?.toString() ?? '',
      materialsUsed: mats,
      repairCostBdt: (proofMap['repair_cost_bdt'] as num?)?.toDouble() ?? 0.0,
      crewNotes: proofMap['crew_notes']?.toString(),
      submittedAt: (DateTime.tryParse(proofMap['submitted_at']?.toString() ?? '') ??
              DateTime.now())
          .toLocal(),
      engineerDecision: verificationMap?['status']?.toString(),
      engineerRemarks: verificationMap?['engineer_remarks']?.toString(),
      verifiedAt: DateTime.tryParse(verificationMap?['verified_at']?.toString() ?? '')
          ?.toLocal(),
    );
  }
}

/// Aggregated Upazilla road health metrics from Supabase `view_upazilla_hazard_density`.
class UpazillaDensityStats {
  final String divisionEn;
  final String divisionBn;
  final String districtEn;
  final String districtBn;
  final String upazillaEn;
  final String upazillaBn;
  final double roadNetworkKm;
  final int totalHazards;
  final int criticalHazards;
  final int pendingRepairs;
  final int resolvedHazards;
  final double hazardDensityPerKm;

  const UpazillaDensityStats({
    required this.divisionEn,
    required this.divisionBn,
    required this.districtEn,
    required this.districtBn,
    required this.upazillaEn,
    required this.upazillaBn,
    required this.roadNetworkKm,
    required this.totalHazards,
    required this.criticalHazards,
    required this.pendingRepairs,
    required this.resolvedHazards,
    required this.hazardDensityPerKm,
  });

  factory UpazillaDensityStats.fromMap(Map<String, dynamic> map) {
    return UpazillaDensityStats(
      divisionEn: map['division_en']?.toString() ?? '',
      divisionBn: map['division_bn']?.toString() ?? '',
      districtEn: map['district_en']?.toString() ?? '',
      districtBn: map['district_bn']?.toString() ?? '',
      upazillaEn: map['upazilla_en']?.toString() ?? '',
      upazillaBn: map['upazilla_bn']?.toString() ?? '',
      roadNetworkKm: (map['road_network_km'] as num?)?.toDouble() ?? 100.0,
      totalHazards: (map['total_hazards'] as num?)?.toInt() ?? 0,
      criticalHazards: (map['critical_hazards'] as num?)?.toInt() ?? 0,
      pendingRepairs: (map['pending_repairs'] as num?)?.toInt() ?? 0,
      resolvedHazards: (map['resolved_hazards'] as num?)?.toInt() ?? 0,
      hazardDensityPerKm:
          (map['hazard_density_per_km'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
