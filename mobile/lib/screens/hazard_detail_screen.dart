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
import '../core/sync_service.dart';
import '../widgets/crack_visual_widget.dart';
import '../widgets/midas_depth_analysis_view.dart';
import '../widgets/report_image.dart';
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
  int _selectedPhotoIndex = 0;
  String? _proofFetchStatusKey;
  Future<RepairProofRecord?>? _repairProofFuture;

  String get _hazardId => widget.report?.id ?? widget.hazardItem!.id;

  bool _shouldLoadRepairProof(DamageReport report) {
    final s = report.status.trim().toLowerCase();
    return report.isResolved ||
        s == 'repair_submitted' ||
        s == 'rework_required';
  }

  void _ensureRepairProofFuture(DamageReport report) {
    if (!_shouldLoadRepairProof(report)) return;
    final key = '${report.id}|${report.status}';
    if (_proofFetchStatusKey == key && _repairProofFuture != null) return;
    _proofFetchStatusKey = key;
    _repairProofFuture = SyncService.instance.fetchRepairProofForReport(report.id);
  }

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
      visualHash: item.visualHash,
      galleryPhotos: item.galleryPhotos,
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
        _ensureRepairProofFuture(report);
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
                if (report.engineerNotes != null &&
                    report.engineerNotes!.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _buildEngineerNotesCard(report, loc),
                ],
                if (_repairProofFuture != null)
                  FutureBuilder<RepairProofRecord?>(
                    future: _repairProofFuture,
                    builder: (context, snapshot) {
                      final proof = snapshot.data;
                      if (proof == null) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: _buildRepairProofCard(context, proof, loc),
                      );
                    },
                  ),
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

  Widget _buildStatusBannerCard({
    required Color color,
    required Color backgroundColor,
    required Color borderColor,
    required IconData icon,
    required String title,
    required String subtitle,
    Color? subtitleColor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1.1),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: subtitleColor ?? color.withValues(alpha: 0.85),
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

  Widget _buildStatusBanner(BuildContext context, DamageReport report, LocaleService loc) {
    final s = report.status.trim().toLowerCase();

    if (report.isResolved) {
      return _buildStatusBannerCard(
        color: AppTheme.severityLow,
        backgroundColor: AppTheme.severityLow.withValues(alpha: 0.12),
        borderColor: AppTheme.severityLow.withValues(alpha: 0.4),
        icon: Icons.verified_rounded,
        title: s == 'verified_repaired'
            ? (loc.isBangla ? 'প্রকৌশলী কর্তৃক মেরামত যাচাইকৃত' : 'Certified Repaired by Engineer')
            : loc.t('officially_resolved'),
        subtitle: loc.isBangla
            ? 'সড়ক কর্তৃপক্ষ দ্বারা সংস্কার কাজ সফলভাবে সম্পন্ন ও যাচাই করা হয়েছে।'
            : 'Repairs officially inspected & certified complete by road authorities.',
      );
    }

    if (report.isRejected || report.isFalseDetection) {
      return _buildStatusBannerCard(
        color: Colors.grey.shade700,
        backgroundColor: Colors.grey.withValues(alpha: 0.12),
        borderColor: Colors.grey.shade400,
        icon: Icons.block_rounded,
        title: loc.isBangla ? 'বাতিল / ভুল সনাক্তকরণ' : 'Marked as False Detection',
        subtitle: loc.isBangla
            ? 'পর্যালোচনার পর এই রিপোর্টটি বাতিল বা অ-ঝুঁকি হিসেবে চিহ্নিত করা হয়েছে।'
            : 'Authority inspection closed this report as a non-hazard or false positive.',
      );
    }

    if (s == 'rework_required') {
      return _buildStatusBannerCard(
        color: Colors.redAccent.shade700,
        backgroundColor: Colors.red.withValues(alpha: 0.10),
        borderColor: Colors.redAccent.withValues(alpha: 0.45),
        icon: Icons.replay_circle_filled_rounded,
        title: loc.isBangla ? 'পুনঃমেরামত প্রয়োজন' : 'Rework Requested by Engineer',
        subtitle: loc.isBangla
            ? 'পূর্বের মেরামত মানসম্মত না হওয়ায় কর্তৃপক্ষ পুনরায় কাজ করার নির্দেশ দিয়েছে।'
            : 'Authority requested follow-up repair from field crew after inspection.',
      );
    }

    if (s == 'under_repair') {
      return _buildStatusBannerCard(
        color: Colors.deepPurple,
        backgroundColor: Colors.deepPurple.withValues(alpha: 0.10),
        borderColor: Colors.deepPurple.withValues(alpha: 0.35),
        icon: Icons.engineering_rounded,
        title: loc.isBangla ? 'মাঠ পর্যায়ে মেরামত চলছে' : 'Field Crew Actively Repairing',
        subtitle: loc.isBangla
            ? 'সড়ক সংস্কার কর্মীদল ঘটনাস্থলে উপস্থিত হয়ে কাজ শুরু করেছে।'
            : 'Maintenance crew is on site carrying out road repairs.',
      );
    }

    if (s == 'assigned') {
      return _buildStatusBannerCard(
        color: Colors.indigo,
        backgroundColor: Colors.indigo.withValues(alpha: 0.10),
        borderColor: Colors.indigo.withValues(alpha: 0.35),
        icon: Icons.assignment_ind_rounded,
        title: loc.isBangla ? 'মেরামত কর্মী নিযুক্ত করা হয়েছে' : 'Repair Crew Dispatched',
        subtitle: loc.isBangla
            ? 'কর্তৃপক্ষ এই ঝুঁকি মেরামতের জন্য মাঠ পর্যায়ের দল নির্ধারণ করেছে।'
            : 'A municipal repair team has been scheduled for this hazard.',
      );
    }

    if (s == 'repair_submitted' || report.isPendingResolution) {
      return _buildStatusBannerCard(
        color: Colors.deepOrange,
        backgroundColor: Colors.amber.withValues(alpha: 0.14),
        borderColor: Colors.amber.shade600,
        icon: Icons.build_circle_rounded,
        title: s == 'repair_submitted'
            ? (loc.isBangla ? 'মেরামতের প্রমাণ জমা দেওয়া হয়েছে' : 'Repair Proof Submitted')
            : loc.t('pending_resolution_badge'),
        subtitle: s == 'repair_submitted'
            ? (loc.isBangla
                ? 'কাজের পরের ছবি জমা হয়েছে; প্রকৌশলীর চূড়ান্ত যাচাইয়ের অপেক্ষায়।'
                : 'Crew submitted after-repair photos. Awaiting engineer sign-off.')
            : (loc.isBangla
                ? '${loc.toBengaliDigits(report.resolveVotesCount)} জন নাগরিক মেরামত হয়েছে রিপোর্ট করেছেন। কর্তৃপক্ষের চূড়ান্ত অনুমোদনের অপেক্ষায়।'
                : '${report.resolveVotesCount} citizens reported repaired. Queued for official review.'),
        subtitleColor: const Color(0xFF8A4B08),
      );
    }

    // Default Active Hazard ('pending' / 'detected')
    return _buildStatusBannerCard(
      color: AppTheme.textPrimary,
      backgroundColor: AppTheme.chipBackground,
      borderColor: AppTheme.borderMedium,
      icon: Icons.warning_amber_rounded,
      title: loc.t('active_hazard'),
      subtitle: loc.isBangla
          ? 'সতর্কতার সাথে গাড়ি চালান ও নিরাপদ গতি বজায় রাখুন।'
          : 'Drive cautiously and maintain safe stopping distance.',
      subtitleColor: AppTheme.textMuted,
    );
  }

  Widget _buildEngineerNotesCard(DamageReport report, LocaleService loc) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.indigo.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.indigo.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.engineering_outlined, size: 18, color: Colors.indigo),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loc.isBangla ? 'প্রকৌশলীর মন্তব্য' : 'Authority Engineer Notes',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Colors.indigo,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  report.engineerNotes!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textPrimary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRepairProofCard(
    BuildContext context,
    RepairProofRecord proof,
    LocaleService loc,
  ) {
    final hasCost = proof.repairCostBdt > 0;
    final costStr = proof.repairCostBdt.toStringAsFixed(0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.severityLow.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.compare_rounded, size: 18, color: AppTheme.severityLow),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  loc.isBangla
                      ? 'মেরামতের আগে ও পরের প্রমাণ'
                      : 'Municipal Repair Proof (Before & After)',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildProofPhotoTile(
                  context,
                  imageUrl: proof.beforeImageUrl,
                  badgeText: loc.isBangla ? 'মেরামতের আগে' : 'Before',
                  badgeColor: AppTheme.accentOrange,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildProofPhotoTile(
                  context,
                  imageUrl: proof.afterImageUrl,
                  badgeText: loc.isBangla ? 'মেরামতের পর' : 'After',
                  badgeColor: AppTheme.severityLow,
                ),
              ),
            ],
          ),
          if (proof.materialsUsed.isNotEmpty || hasCost) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (hasCost)
                  _buildPill(
                    icon: Icons.payments_outlined,
                    label: loc.isBangla
                        ? 'খরচ: ৳${loc.toBengaliDigits(costStr)}'
                        : 'Cost: ৳$costStr BDT',
                    color: AppTheme.obsidianBlack,
                  ),
                ...proof.materialsUsed.map(
                  (m) => _buildPill(
                    icon: Icons.construction_rounded,
                    label: m,
                    color: AppTheme.severityLow,
                  ),
                ),
              ],
            ),
          ],
          if (proof.crewNotes != null && proof.crewNotes!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              '${loc.isBangla ? 'কর্মীদলের নোট:' : 'Crew Notes:'} ${proof.crewNotes}',
              style: const TextStyle(
                fontSize: 11.5,
                color: AppTheme.textSecondary,
                height: 1.35,
              ),
            ),
          ],
          if (proof.engineerRemarks != null &&
              proof.engineerRemarks!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '${loc.isBangla ? 'প্রকৌশলীর সিদ্ধান্ত:' : 'Engineer Remarks:'} ${proof.engineerRemarks}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Colors.indigo,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProofPhotoTile(
    BuildContext context, {
    required String imageUrl,
    required String badgeText,
    required Color badgeColor,
  }) {
    return GestureDetector(
      onTap: () {
        if (imageUrl.isEmpty) return;
        showDialog(
          context: context,
          builder: (ctx) => Dialog(
            backgroundColor: Colors.black,
            insetPadding: const EdgeInsets.all(14),
            child: Stack(
              children: [
                InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: ReportImage(
                    imagePath: imageUrl,
                    fit: BoxFit.contain,
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          children: [
            ReportImage(
              imagePath: imageUrl,
              height: 110,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
            Positioned(
              top: 6,
              left: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badgeText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _isResolvableMediaPath(String? path) {
    if (path == null || path.isEmpty) return false;
    return path.startsWith('http://') ||
        path.startsWith('https://') ||
        File(path).existsSync();
  }

  Widget _buildVisualViewer(DamageReport report, LocaleService loc, Color severityColor) {
    final photos = report.allPhotos.where(_isResolvableMediaPath).toList();
    final safeIndex = photos.isEmpty
        ? 0
        : _selectedPhotoIndex.clamp(0, photos.length - 1);
    final hasImage = photos.isNotEmpty;
    final activePath = hasImage ? photos[safeIndex] : report.imagePath;
    final isPrimaryPhoto = safeIndex == 0;
    final displayReport = isPrimaryPhoto
        ? report
        : report.copyWith(imagePath: activePath);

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
                report: displayReport,
                height: 250,
                showBoundingBox: isPrimaryPhoto && _showBoundingBox,
                initialFit: BoxFit.contain,
                galleryPhotos: photos,
                initialGalleryIndex: safeIndex,
              ),
              if (photos.length > 1)
                Positioned(
                  bottom: 10,
                  left: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppTheme.accentOrange.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.photo_library_outlined,
                          color: AppTheme.accentAmber,
                          size: 13,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          loc.isBangla
                              ? '${loc.toBengaliDigits(safeIndex + 1)} / ${loc.toBengaliDigits(photos.length)}টি ছবি'
                              : 'Photo ${safeIndex + 1} of ${photos.length}',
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
          if (photos.length > 1)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: const BoxDecoration(
                color: Color(0xFFF9FAFB),
                border: Border(top: BorderSide(color: AppTheme.borderLight)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.history_rounded, size: 14, color: AppTheme.textSecondary),
                      const SizedBox(width: 5),
                      Text(
                        loc.isBangla
                            ? 'ঐতিহাসিক যাচাইকরণ গ্যালারি (${loc.toBengaliDigits(photos.length)})'
                            : 'Historical Verification Gallery (${photos.length})',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 58,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: photos.length,
                      separatorBuilder: (context, index) => const SizedBox(width: 8),
                      itemBuilder: (ctx, idx) {
                        final isSelected = idx == safeIndex;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedPhotoIndex = idx),
                          child: Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected
                                    ? AppTheme.accentOrange
                                    : AppTheme.borderMedium,
                                width: isSelected ? 2.2 : 1.0,
                              ),
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: ReportImage(
                                    imagePath: photos[idx],
                                    width: 58,
                                    height: 58,
                                  ),
                                ),
                                if (idx == 0)
                                  Positioned(
                                    bottom: 2,
                                    left: 2,
                                    right: 2,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(vertical: 1),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.72),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        loc.isBangla ? 'মূল' : 'Original',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 8,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          if (hasImage)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFFFAFAFB),
                border: Border(top: BorderSide(color: AppTheme.borderLight)),
              ),
              child: isPrimaryPhoto
                  ? Row(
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
                    )
                  : Row(
                      children: [
                        const Icon(Icons.verified_user_outlined, size: 16, color: AppTheme.accentOrange),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            loc.isBangla
                                ? 'কমিউনিটি যাচাইকৃত ফলো-আপ ছবি #${loc.toBengaliDigits(safeIndex)}'
                                : 'Community verification photo #$safeIndex',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() => _selectedPhotoIndex = 0),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            loc.isBangla ? 'মূল ছবি' : 'Back to AI View',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.obsidianBlack,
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
                            parentReportId: report.parentReportId,
                            visualHash: report.visualHash,
                            galleryPhotos: report.galleryPhotos,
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

