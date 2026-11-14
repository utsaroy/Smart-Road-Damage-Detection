import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';
import '../core/models.dart';
import '../core/report_repository.dart';
import '../core/locale_service.dart';
import '../core/auth_service.dart';
import '../widgets/crack_visual_widget.dart';
import '../widgets/midas_depth_analysis_view.dart';
import 'full_screen_map.dart';

/// Dedicated full-page screen displaying in-depth hazard inspection details,
/// high-resolution AI bounding box visualization, defect telemetry, and
/// citizen community voting (without any direct resolve permissions for users).
class HazardDetailScreen extends StatefulWidget {
  final DamageReport? report;
  final MapHazardItem? hazardItem;

  const HazardDetailScreen({
    super.key,
    this.report,
    this.hazardItem,
  }) : assert(report != null || hazardItem != null, 'Must provide either report or hazardItem');

  @override
  State<HazardDetailScreen> createState() => _HazardDetailScreenState();
}

class _HazardDetailScreenState extends State<HazardDetailScreen> {
  bool _showBoundingBox = true;

  String get _hazardId => widget.report?.id ?? widget.hazardItem!.id;

  DamageReport _resolveCurrentReport() {
    final repo = ReportRepository.instance;
    final live = repo.getReportById(_hazardId);
    if (live != null) return live;
    if (widget.report != null) return widget.report!;

    // Synthesize fallback DamageReport from MapHazardItem
    final item = widget.hazardItem!;
    return DamageReport(
      id: item.id,
      damageType: item.damageType,
      severity: item.severity,
      latitude: item.latitude,
      longitude: item.longitude,
      address: item.address,
      timestamp: item.timestamp,
      status: item.isPendingResolution ? 'pending_resolution' : 'detected',
      confidenceScore: item.confidence,
      reportedBy: item.isUserCapture ? 'You' : 'Community',
      imagePath: item.imagePath,
      verificationCount: item.verificationCount,
      resolveVotesCount: item.resolveVotesCount,
      parentReportId: item.parentReportId,
    );
  }

  void _copyCoordinates(BuildContext context, DamageReport report) {
    final loc = LocaleService.instance;
    final text = '${report.latitude.toStringAsFixed(6)}, ${report.longitude.toStringAsFixed(6)}';
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_outline, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Text(loc.t('coordinates_copied')),
          ],
        ),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = LocaleService.instance;

    return AnimatedBuilder(
      animation: ReportRepository.instance,
      builder: (context, _) {
        final report = _resolveCurrentReport();
        final severityColor = AppTheme.getSeverityColor(report.severity);
        final damageColor = AppTheme.getDamageTypeColor(report.damageType);

        final currentUserId = AuthService.instance.currentUser?.id ??
            AuthService.instance.displayName;
        final isAlreadyUpvoted = currentUserId.isNotEmpty &&
            report.upvotedUserIds.contains(currentUserId);
        final isAlreadyResolveVoted = currentUserId.isNotEmpty &&
            report.resolveVotedUserIds.contains(currentUserId);

        return Scaffold(
          backgroundColor: const Color(0xFFF7F8FA),
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: AppTheme.textPrimary),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: Text(
              loc.t('hazard_details_title'),
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            centerTitle: true,
            actions: [
              IconButton(
                icon: const Icon(Icons.share_outlined, size: 20, color: AppTheme.textPrimary),
                tooltip: loc.t('copy_coordinates'),
                onPressed: () => _copyCoordinates(context, report),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Container(color: AppTheme.borderLight, height: 1),
            ),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Status Banner (Active vs Pending Inspection vs Resolved)
                _buildStatusBanner(context, report, loc),
                const SizedBox(height: 14),

                // 2. High-Res Visual Inspection with AI Bounding Box
                _buildVisualViewer(report, loc, severityColor),
                const SizedBox(height: 16),

                // 3. Hazard Identification & Severity Meter
                _buildHazardHeaderCard(report, loc, severityColor, damageColor),
                const SizedBox(height: 14),

                // 4. Defect Measurements & Geometry
                _buildMeasurementsCard(report, loc, severityColor),
                if (report.hasDepthAnalysis) ...[
                  const SizedBox(height: 14),
                  _buildMidasDepthCard(report, loc),
                ],
                const SizedBox(height: 14),

                // 5. Geospatial & Location Context
                _buildLocationCard(context, report, loc),
                const SizedBox(height: 18),

                // 6. Citizen Community Voting Section (No direct user resolve)
                _buildCommunityVotingSection(
                  context,
                  report,
                  loc,
                  isAlreadyUpvoted,
                  isAlreadyResolveVoted,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatusBanner(BuildContext context, DamageReport report, LocaleService loc) {
    if (report.status == 'resolved') {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: AppTheme.severityLow.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.severityLow.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Icon(Icons.verified_rounded, color: AppTheme.severityLow, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    loc.t('officially_resolved'),
                    style: const TextStyle(
                      color: AppTheme.severityLow,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    loc.isBangla
                        ? 'সড়ক কর্তৃপক্ষ দ্বারা সংস্কার কাজ সফলভাবে সম্পন্ন হয়েছে।'
                        : 'Repairs officially inspected & completed by road authorities.',
                    style: TextStyle(
                      color: AppTheme.severityLow.withValues(alpha: 0.85),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (report.isPendingResolution) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.amber.shade600, width: 1.2),
        ),
        child: Row(
          children: [
            const Icon(Icons.build_circle_rounded, color: Colors.deepOrange, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    loc.t('pending_resolution_badge'),
                    style: const TextStyle(
                      color: Colors.deepOrange,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    loc.isBangla
                        ? '${loc.toBengaliDigits(report.resolveVotesCount)} জন নাগরিক মেরামত হয়েছে রিপোর্ট করেছেন। কর্তৃপক্ষের চূড়ান্ত অনুমোদনের অপেক্ষায়।'
                        : '${report.resolveVotesCount} citizens reported repaired. Queued for official review.',
                    style: const TextStyle(
                      color: Color(0xFF8A4B08),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Default Active Hazard
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.chipBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderMedium),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppTheme.accentOrange, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loc.t('active_hazard'),
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  loc.isBangla
                        ? 'সতর্কতার সাথে গাড়ি চালান ও নিরাপদ গতি বজায় রাখুন।'
                        : 'Drive cautiously and maintain safe stopping distance.',
                  style: const TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVisualViewer(DamageReport report, LocaleService loc, Color severityColor) {
    final hasImage = report.imagePath != null &&
        report.imagePath!.isNotEmpty &&
        (report.imagePath!.startsWith('http') || File(report.imagePath!).existsSync());

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Stack(
            children: [
              CrackVisualWidget(
                report: report,
                height: 250,
                showBoundingBox: _showBoundingBox,
                initialFit: BoxFit.contain,
              ),
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.zoom_in_rounded, color: Colors.white, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        loc.isBangla ? 'জুম সমর্থিত' : 'Pinch to Zoom',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (hasImage)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFFFAFAFB),
                border: Border(top: BorderSide(color: AppTheme.borderLight)),
              ),
              child: Row(
                children: [
                  Icon(
                    _showBoundingBox ? Icons.check_box_outlined : Icons.check_box_outline_blank,
                    size: 17,
                    color: AppTheme.obsidianBlack,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    loc.isBangla ? 'এআই বাউন্ডিং বক্স দেখান' : 'Show AI Bounding Box',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                  ),
                  const Spacer(),
                  Transform.scale(
                    scale: 0.75,
                    child: Switch(
                      value: _showBoundingBox,
                      activeThumbColor: AppTheme.obsidianBlack,
                      activeTrackColor: AppTheme.obsidianBlack.withValues(alpha: 0.35),
                      onChanged: (val) => setState(() => _showBoundingBox = val),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHazardHeaderCard(
    DamageReport report,
    LocaleService loc,
    Color severityColor,
    Color damageColor,
  ) {
    final confPercent = (report.confidenceScore * 100).toInt();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      loc.translateDamageType(report.damageType),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      loc.isBangla
                          ? 'আইডি #${loc.toBengaliDigits(report.id)} • ${loc.formatDate(report.timestamp)}'
                          : 'ID #${report.id} • ${loc.formatDate(report.timestamp)}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: severityColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: severityColor.withValues(alpha: 0.3)),
                ),
                child: Text(
                  loc.translateSeverity(report.severity).toUpperCase(),
                  style: TextStyle(
                    color: severityColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _buildPill(
                icon: Icons.psychology_outlined,
                label: loc.isBangla
                    ? 'এআই নিশ্চয়তা: ${loc.toBengaliDigits(confPercent)}%'
                    : 'AI Confidence: $confPercent%',
                color: Colors.blueAccent,
              ),
              _buildPill(
                icon: Icons.person_pin_circle_outlined,
                label: '${loc.t('reported_by_citizen')}: ${report.reportedBy}',
                color: AppTheme.obsidianBlack,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPill({required IconData icon, required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMidasDepthCard(DamageReport report, LocaleService loc) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.radar_rounded,
                  size: 18, color: AppTheme.primary),
              const SizedBox(width: 8),
              Text(
                loc.isBangla
                    ? 'ডেপথ এনিথিং ভি২ গভীরতা বিশ্লেষণ'
                    : 'Depth Anything V2 Depth Analysis',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          MidasDepthAnalysisView(report: report, isCompact: false),
        ],
      ),
    );
  }

  Widget _buildMeasurementsCard(DamageReport report, LocaleService loc, Color severityColor) {
    final hasArea = report.damageAreaSqM != null && report.damageAreaSqM! > 0;
    final hasDepth = report.estimatedDepthCm != null && report.estimatedDepthCm! > 0;
    final hasWidth = report.crackWidthMm != null && report.crackWidthMm! > 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.straighten_rounded, size: 16, color: AppTheme.textPrimary),
              const SizedBox(width: 8),
              Text(
                loc.t('defect_measurements'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildMetricItem(
                  title: loc.t('estimated_area'),
                  value: hasArea
                      ? '${report.damageAreaSqM!.toStringAsFixed(2)} m²'
                      : (loc.isBangla ? 'সাধারণ' : 'Moderate'),
                  icon: Icons.crop_square_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMetricItem(
                  title: loc.t('estimated_depth'),
                  value: hasDepth
                      ? '${report.estimatedDepthCm!.toStringAsFixed(1)} cm'
                      : (loc.isBangla ? 'হালকা' : 'Shallow'),
                  icon: Icons.vertical_align_bottom_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMetricItem(
                  title: loc.t('crack_width'),
                  value: hasWidth
                      ? '${report.crackWidthMm!.toStringAsFixed(1)} mm'
                      : (loc.isBangla ? 'স্বাভাবিক' : 'Medium'),
                  icon: Icons.line_weight_rounded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricItem({required String title, required String value, required IconData icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: AppTheme.textMuted),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 10, color: AppTheme.textMuted, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationCard(BuildContext context, DamageReport report, LocaleService loc) {
    final latStr = report.latitude.toStringAsFixed(5);
    final lonStr = report.longitude.toStringAsFixed(5);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.chipBackground,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.place_rounded, size: 18, color: AppTheme.obsidianBlack),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      report.address,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      loc.isBangla
                          ? 'জিপিএস: ${loc.toBengaliDigits(latStr)}, ${loc.toBengaliDigits(lonStr)}'
                          : 'GPS: $latStr, $lonStr',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.copy_rounded, size: 17, color: AppTheme.textMuted),
                tooltip: loc.t('copy_coordinates'),
                onPressed: () => _copyCoordinates(context, report),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.map_outlined, size: 16),
              label: Text(
                loc.t('open_in_maps'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.obsidianBlack,
                side: const BorderSide(color: AppTheme.borderMedium),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (ctx) => FullScreenMapScreen(
                      initialFocusLocation: LatLng(report.latitude, report.longitude),
                      initialSelectedItem: widget.hazardItem ??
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
                            sourceReport: report,
                            verificationCount: report.verificationCount,
                            resolveVotesCount: report.resolveVotesCount,
                          ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommunityVotingSection(
    BuildContext context,
    DamageReport report,
    LocaleService loc,
    bool isAlreadyUpvoted,
    bool isAlreadyResolveVoted,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.people_alt_rounded, size: 18, color: AppTheme.obsidianBlack),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  loc.t('community_feedback'),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Two Prominent Interactive Voting Buttons
          Row(
            children: [
              // Button 1: Still Here (+1)
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isAlreadyUpvoted
                          ? const Color(0xFFF1F5F9)
                          : const Color(0xFF0F172A),
                      foregroundColor: isAlreadyUpvoted
                          ? const Color(0xFF0F172A)
                          : Colors.white,
                      elevation: isAlreadyUpvoted ? 0 : 2,
                      shadowColor: const Color(0xFF0F172A).withValues(alpha: 0.3),
                      side: isAlreadyUpvoted
                          ? const BorderSide(color: Color(0xFF0F172A), width: 1.5)
                          : BorderSide.none,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: isAlreadyUpvoted
                        ? () {
                            HapticFeedback.selectionClick();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(loc.t('already_voted_hazard')),
                                duration: const Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        : () async {
                            HapticFeedback.mediumImpact();
                            final ok = await ReportRepository.instance.upvoteHazard(report.id);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(ok
                                      ? (loc.isBangla ? 'ঝুঁকি নিশ্চিত করা হয়েছে! ভোট যুক্ত হয়েছে।' : 'Hazard confirmed! Vote added.')
                                      : loc.t('already_voted_hazard')),
                                  duration: const Duration(seconds: 2),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          },
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isAlreadyUpvoted ? Icons.check_circle_rounded : Icons.thumb_up_alt_rounded,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            isAlreadyUpvoted
                                ? (loc.isBangla ? 'নিশ্চিত' : 'Confirmed')
                                : (loc.isBangla ? 'এখনও আছে' : 'Still Here'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: loc.isBangla
                                ? GoogleFonts.tiroBangla(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  )
                                : const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isAlreadyUpvoted
                                ? const Color(0xFF0F172A).withValues(alpha: 0.1)
                                : Colors.white.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            loc.toBengaliDigits(report.verificationCount),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: isAlreadyUpvoted ? const Color(0xFF0F172A) : Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Button 2: Report as Fixed
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isAlreadyResolveVoted
                          ? const Color(0xFFECFDF5)
                          : const Color(0xFF059669),
                      foregroundColor: isAlreadyResolveVoted
                          ? const Color(0xFF059669)
                          : Colors.white,
                      elevation: isAlreadyResolveVoted ? 0 : 2,
                      shadowColor: const Color(0xFF059669).withValues(alpha: 0.3),
                      side: isAlreadyResolveVoted
                          ? const BorderSide(color: Color(0xFF10B981), width: 1.5)
                          : BorderSide.none,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: isAlreadyResolveVoted
                        ? () {
                            HapticFeedback.selectionClick();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(loc.t('already_voted_resolve')),
                                duration: const Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        : () async {
                            HapticFeedback.mediumImpact();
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
                            }
                          },
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isAlreadyResolveVoted ? Icons.check_circle_rounded : Icons.build_circle_rounded,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            isAlreadyResolveVoted
                                ? (loc.isBangla ? 'ভোট সম্পন্ন' : 'Vote Cast')
                                : (loc.isBangla ? 'মেরামত ভোট' : 'Report Fixed'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: loc.isBangla
                                ? GoogleFonts.tiroBangla(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  )
                                : const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isAlreadyResolveVoted
                                ? const Color(0xFF059669).withValues(alpha: 0.12)
                                : Colors.white.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            loc.toBengaliDigits(report.resolveVotesCount),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: isAlreadyResolveVoted ? const Color(0xFF059669) : Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Authority Notice
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F8FA),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.borderLight),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.shield_outlined, size: 15, color: AppTheme.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    loc.t('authority_notice'),
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppTheme.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

