import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';
import '../core/models.dart';
import '../core/report_repository.dart';
import '../core/locale_service.dart';
import '../widgets/crack_visual_widget.dart';
import '../widgets/report_image.dart';
import '../screens/full_screen_map.dart';
import '../screens/hazard_detail_screen.dart';

/// Shows a simple hazard detail bottom sheet for a [MapHazardItem].
/// Used from the home screen hazard list and full-screen map.
///
/// If the item has a [MapHazardItem.sourceReport], the optional
/// [onViewFullReport] callback is invoked to show the rich detail view.
void showHazardDetailSheet(
  BuildContext context,
  MapHazardItem hazard, {
  VoidCallback? onViewFullReport,
}) {
  final loc = LocaleService.instance;
  final severityColor = AppTheme.getSeverityColor(hazard.severity);
  final hasImage = hazard.imagePath != null &&
      hazard.imagePath!.isNotEmpty &&
      (hazard.imagePath!.startsWith('http') ||
          File(hazard.imagePath!).existsSync());

  showModalBottomSheet(
    context: context,
    backgroundColor: AppTheme.cardDark,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.textMuted,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Captured Photo if available
            if (hasImage) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  children: [
                    ReportImage(
                      imagePath: hazard.imagePath,
                      width: double.infinity,
                      height: 160,
                    ),
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: AppTheme.accentOrange.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.photo_camera,
                              size: 11,
                              color: AppTheme.accentAmber,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              hazard.allPhotos.length > 1
                                  ? (loc.isBangla
                                      ? '${loc.toBengaliDigits(hazard.allPhotos.length)}টি ফটো ইতিহাস'
                                      : '${hazard.allPhotos.length} History Photos')
                                  : (loc.isBangla ? 'আপনার ক্যাপচার' : 'Your Capture'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (hazard.allPhotos.length > 1) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: hazard.allPhotos.length,
                    separatorBuilder: (context, index) => const SizedBox(width: 6),
                    itemBuilder: (ctx, idx) {
                      final path = hazard.allPhotos[idx];
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: idx == 0
                                  ? AppTheme.accentOrange
                                  : AppTheme.borderMedium,
                              width: 1.2,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: ReportImage(
                            imagePath: path,
                            width: 44,
                            height: 44,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 14),
            ],

            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: severityColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    AppTheme.getSeverityIcon(hazard.severity),
                    color: severityColor,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hazard.title.isNotEmpty
                            ? loc.translateDamageType(hazard.title)
                            : loc.translateDamageType(hazard.damageType),
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${loc.formatDistance(hazard.distanceMeters)} • ${loc.translateSeverity(hazard.severity)}',
                        style: TextStyle(
                          color: severityColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceDark,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.borderDark),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.place,
                        size: 15,
                        color: AppTheme.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          hazard.address,
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.my_location,
                        size: 13,
                        color: AppTheme.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        loc.isBangla
                            ? 'জিপিএস: ${loc.toBengaliDigits(hazard.latitude.toStringAsFixed(5))}, ${loc.toBengaliDigits(hazard.longitude.toStringAsFixed(5))}'
                            : 'GPS: ${hazard.latitude.toStringAsFixed(5)}, ${hazard.longitude.toStringAsFixed(5)}',
                        style: const TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (hazard.verificationCount > 1 || hazard.isPendingResolution) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: hazard.isPendingResolution
                      ? Colors.amber.withValues(alpha: 0.15)
                      : AppTheme.surfaceDark,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: hazard.isPendingResolution ? Colors.amber : AppTheme.borderDark,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      hazard.isPendingResolution
                          ? Icons.build_circle_outlined
                          : Icons.people_outline_rounded,
                      size: 15,
                      color: hazard.isPendingResolution
                          ? Colors.orange
                          : AppTheme.accentAmber,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        hazard.isPendingResolution
                            ? loc.t('pending_resolution_badge')
                            : (loc.isBangla
                                ? '${loc.toBengaliDigits(hazard.verificationCount)} জন নাগরিক নিশ্চিত করেছেন'
                                : '${hazard.verificationCount} community confirmations'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: hazard.isPendingResolution
                              ? Colors.deepOrange
                              : Colors.white70,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            Text(
              loc.isBangla
                  ? 'চালকের পরামর্শ: গতি কমান এবং নিরাপদ দূরত্ব বজায় রাখুন। রাস্তার অসমতার দিকে খেয়াল রাখুন।'
                  : 'Driver Advisory: Slow down and maintain safe following distance. Watch for road surface irregularities.',
              style: TextStyle(
                color: AppTheme.textMuted.withValues(alpha: 0.9),
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.thumb_up_alt_outlined, size: 14),
                    label: Text(
                      loc.t('still_here_confirm'),
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: AppTheme.borderDark),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () async {
                      final ok = await ReportRepository.instance.upvoteHazard(hazard.id);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(ok
                                ? (loc.isBangla ? 'ঝুঁকি নিশ্চিত করা হয়েছে!' : 'Hazard confirmed! Vote added.')
                                : loc.t('already_voted_hazard')),
                            duration: const Duration(seconds: 2),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        if (ok) Navigator.pop(context);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.build_circle_outlined, size: 14),
                    label: Text(
                      loc.t('vote_as_fixed'),
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.severityLow,
                      side: const BorderSide(color: AppTheme.severityLow),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () async {
                      final ok = await ReportRepository.instance.voteResolveHazard(hazard.id);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(ok
                                ? loc.t('resolve_vote_recorded')
                                : loc.t('already_voted_resolve')),
                            duration: const Duration(seconds: 3),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        if (ok) Navigator.pop(context);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.info_outline_rounded, size: 15),
                    label: Text(
                      loc.t('view_details'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => HazardDetailScreen(
                            report: hazard.sourceReport,
                            hazardItem: hazard,
                          ),
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: AppTheme.borderDark),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.map_outlined, size: 15),
                    label: Text(
                      loc.isBangla ? 'ম্যাপে দেখুন' : 'View on Map',
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => FullScreenMapScreen(
                            initialFocusLocation: LatLng(
                              hazard.latitude,
                              hazard.longitude,
                            ),
                            initialSelectedItem: hazard,
                          ),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.obsidianBlack,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Shows a rich report detail bottom sheet for a [DamageReport].
/// Used from the captures screen and full-screen map (when sourceReport exists).
///
/// [onShowOnMap] overrides the default "Show on Map" button behavior.
/// If null, the default behavior navigates to [FullScreenMapScreen].
void showReportDetailSheet(
  BuildContext context,
  DamageReport report, {
  bool isNewCapture = false,
  VoidCallback? onShowOnMap,
}) {
  final loc = LocaleService.instance;
  final severityColor = AppTheme.getSeverityColor(report.severity);

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return SafeArea(
          child: SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Sheet Handle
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
                const SizedBox(height: 14),

                // Top Banner if newly captured
                if (isNewCapture)
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.severityLow.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppTheme.severityLow.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.check_circle,
                          color: AppTheme.severityLow,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            loc.isBangla
                                ? 'ক্ষতি সংরক্ষিত হয়েছে এবং GPS ট্যাগ যুক্ত হয়েছে!'
                                : 'Damage recorded and saved with GPS tag!',
                            style: const TextStyle(
                              color: AppTheme.severityLow,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Header Info
                Row(
                  children: [
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            loc.translateDamageType(report.damageType),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            loc.isBangla
                                ? 'রিপোর্ট ${loc.toBengaliDigits(report.id)} • ${loc.translateStatus(report.status).toUpperCase()}'
                                : 'Report ${report.id} • ${report.status.toUpperCase()}',
                            style: const TextStyle(
                              color: AppTheme.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: severityColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: severityColor.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        loc.translateSeverity(report.severity).toUpperCase(),
                        style: TextStyle(
                          color: severityColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Community Verification & Repair Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: report.isPendingResolution
                        ? Colors.amber.withValues(alpha: 0.12)
                        : AppTheme.chipBackground,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: report.isPendingResolution ? Colors.amber : AppTheme.borderLight,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        report.isPendingResolution
                            ? Icons.build_circle_outlined
                            : Icons.people_outline_rounded,
                        size: 15,
                        color: report.isPendingResolution
                            ? Colors.deepOrange
                            : AppTheme.accentAmber,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          report.isPendingResolution
                              ? loc.t('pending_resolution_badge')
                              : (loc.isBangla
                                  ? '${loc.toBengaliDigits(report.verificationCount)} জন নাগরিক নিশ্চিত করেছেন'
                                  : '${report.verificationCount} community confirmations'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: report.isPendingResolution
                                ? Colors.deepOrange
                                : AppTheme.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Captured Image with AI Bounding Box
                CrackVisualWidget(
                  report: report,
                  height: 240,
                  showBoundingBox: true,
                  initialFit: BoxFit.contain,
                ),

                const SizedBox(height: 16),

                // AI Detection Metrics
                Text(
                  loc.isBangla ? 'এআই সনাক্তকরণ মেট্রিক্স' : 'AI Detection Metrics',
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _ReportMetricTile(
                        label: loc.isBangla ? 'নিশ্চয়তা' : 'Confidence',
                        value: report.confidenceScore > 0
                            ? (loc.isBangla
                                ? '${loc.toBengaliDigits((report.confidenceScore * 100).toStringAsFixed(1))}%'
                                : '${(report.confidenceScore * 100).toStringAsFixed(1)}%')
                            : (loc.isBangla ? 'সনাক্তকৃত' : 'Detected'),
                        icon: Icons.verified_outlined,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ReportMetricTile(
                        label: loc.isBangla ? 'তীব্রতা' : 'Severity',
                        value: loc.translateSeverity(report.severity),
                        icon: Icons.speed_rounded,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ReportMetricTile(
                        label: report.hasMultipleDefects
                            ? (loc.isBangla ? 'মোট ত্রুটি' : 'Total Defects')
                            : (loc.isBangla ? 'ফ্রেম কভারেজ' : 'Frame Coverage'),
                        value: report.hasMultipleDefects
                            ? (loc.isBangla
                                ? '${loc.toBengaliDigits(report.defectCount)}টি সনাক্ত'
                                : '${report.defectCount} detected')
                            : (report.boundingBox != null
                                  ? (loc.isBangla
                                      ? '${loc.toBengaliDigits((report.boundingBox!.width * report.boundingBox!.height * 100).toStringAsFixed(1))}%'
                                      : '${(report.boundingBox!.width * report.boundingBox!.height * 100).toStringAsFixed(1)}%')
                                  : (loc.isBangla ? 'সনাক্তকৃত' : 'Detected')),
                        icon: report.hasMultipleDefects
                            ? Icons.grid_view_rounded
                            : Icons.aspect_ratio_rounded,
                      ),
                    ),
                  ],
                ),
                if (report.hasMultipleDefects) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(
                        loc.isBangla
                            ? 'সনাক্তকৃত ঝুঁকির বিবরণ'
                            : 'Detected Hazards Breakdown',
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: severityColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          loc.isBangla
                              ? '${loc.toBengaliDigits(report.defectCount)}টি আইটেম'
                              : '${report.defectCount} Items',
                          style: TextStyle(
                            color: severityColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.chipBackground,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: Column(
                      children: List.generate(report.detections.length, (
                        idx,
                      ) {
                        final hazard = report.detections[idx];
                        final isLast = idx == report.detections.length - 1;
                        final hColor = AppTheme.getDamageTypeColor(
                          hazard.label,
                        );
                        final areaPercent = (hazard.areaFraction * 100)
                            .toStringAsFixed(1);

                        return Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: hColor.withValues(alpha: 0.15),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    loc.toBengaliDigits(idx + 1),
                                    style: TextStyle(
                                      color: hColor,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        loc.translateDamageType(hazard.label),
                                        style: const TextStyle(
                                          color: AppTheme.textPrimary,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        loc.isBangla
                                            ? 'সারফেস কভারেজ: ${loc.toBengaliDigits(areaPercent)}%'
                                            : 'Surface coverage: $areaPercent%',
                                        style: const TextStyle(
                                          color: AppTheme.textMuted,
                                          fontSize: 11,
                                        ),
                                      ),
                                      if (hazard.depthCm != null &&
                                          hazard.depthCm! > 0)
                                        Text(
                                          loc.isBangla
                                              ? 'আনুমানিক গভীরতা: ${loc.toBengaliDigits(hazard.depthCm!.toStringAsFixed(1))} সেমি'
                                              : 'Est. Depth: ${hazard.depthCm!.toStringAsFixed(1)} cm',
                                          style: const TextStyle(
                                            color: AppTheme.danger,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: AppTheme.borderLight,
                                    ),
                                  ),
                                  child: Text(
                                    loc.isBangla
                                        ? '${loc.toBengaliDigits((hazard.confidence * 100).toInt())}% নিশ্চিত'
                                        : '${(hazard.confidence * 100).toInt()}% Conf.',
                                    style: TextStyle(
                                      color: severityColor,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (!isLast)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: Divider(
                                  height: 1,
                                  color: AppTheme.borderLight,
                                ),
                              ),
                          ],
                        );
                      }),
                    ),
                  ),
                ],
                const SizedBox(height: 16),

                // Location Details
                Text(
                  loc.isBangla ? 'অবস্থান ও জিপিএস' : 'Location & GPS',
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.chipBackground,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.borderLight),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on,
                            size: 15,
                            color: AppTheme.accentOrange,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              report.address,
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              loc.isBangla
                                  ? 'অক্ষাংশ: ${loc.toBengaliDigits(report.latitude.toStringAsFixed(5))}, দ্রাঘিমাংশ: ${loc.toBengaliDigits(report.longitude.toStringAsFixed(5))}'
                                  : 'Lat: ${report.latitude.toStringAsFixed(5)}, Lng: ${report.longitude.toStringAsFixed(5)}',
                              style: const TextStyle(
                                color: AppTheme.textMuted,
                                fontSize: 11,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Builder(
                            builder: (innerCtx) => GestureDetector(
                              onTap: () {
                                Clipboard.setData(
                                  ClipboardData(
                                    text:
                                        '${report.latitude}, ${report.longitude}',
                                  ),
                                );
                                ScaffoldMessenger.of(innerCtx).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      loc.isBangla
                                          ? 'স্থানাঙ্ক কপি করা হয়েছে!'
                                          : 'Coordinates copied!',
                                    ),
                                    duration: const Duration(seconds: 1),
                                  ),
                                );
                              },
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.copy,
                                    size: 12,
                                    color: AppTheme.accentAmber,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    loc.isBangla ? 'কপি' : 'Copy',
                                    style: const TextStyle(
                                      color: AppTheme.accentAmber,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // AI Inspection Notes
                if (report.notes != null) ...[
                  Text(
                    loc.isBangla ? 'মডেল নোট' : 'Model Notes',
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.chipBackground,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: Text(
                      report.notes!,
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],

                // Community Voting Row
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.thumb_up_alt_outlined, size: 14),
                        label: Text(
                          loc.t('still_here_confirm'),
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.obsidianBlack,
                          side: const BorderSide(color: AppTheme.borderMedium),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () async {
                          final ok = await ReportRepository.instance.upvoteHazard(report.id);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(ok
                                    ? (loc.isBangla ? 'ঝুঁকি নিশ্চিত করা হয়েছে!' : 'Hazard confirmed! Vote added.')
                                    : loc.t('already_voted_hazard')),
                                duration: const Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                            if (ok) Navigator.pop(context);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.build_circle_outlined, size: 14),
                        label: Text(
                          loc.t('vote_as_fixed'),
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.severityLow,
                          side: const BorderSide(color: AppTheme.severityLow),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () async {
                          final ok = await ReportRepository.instance.voteResolveHazard(report.id);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(ok
                                    ? loc.t('resolve_vote_recorded')
                                    : loc.t('already_voted_resolve')),
                                duration: const Duration(seconds: 3),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                            if (ok) Navigator.pop(context);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Action Buttons: Open Full Details & Show on Map
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.info_outline_rounded, size: 15),
                        label: Text(
                          loc.t('view_details'),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.obsidianBlack,
                          side: const BorderSide(color: AppTheme.borderMedium),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () {
                          Navigator.pop(context);
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (ctx) => HazardDetailScreen(report: report),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.map_outlined, size: 16),
                        label: Text(
                          loc.isBangla ? 'ম্যাপে দেখুন' : 'Show on Map',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.obsidianBlack,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: onShowOnMap ?? () {
                          Navigator.pop(context);
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (context) => FullScreenMapScreen(
                                initialFocusLocation: LatLng(
                                  report.latitude,
                                  report.longitude,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Metric tile widget used inside the report detail sheet.
class _ReportMetricTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _ReportMetricTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: AppTheme.chipBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppTheme.accentAmber),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                color: value == 'N/A'
                    ? AppTheme.textMuted
                    : AppTheme.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 9.5),
            ),
          ),
        ],
      ),
    );
  }
}

