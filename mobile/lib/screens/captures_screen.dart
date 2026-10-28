import 'dart:io';

import 'package:amar_path/screens/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';
import '../core/models.dart';
import '../core/report_repository.dart';
import '../core/sync_service.dart';
import '../core/locale_service.dart';
import '../widgets/crack_visual_widget.dart';
import '../widgets/jelly_badge.dart';
import '../widgets/report_image.dart';
import 'full_screen_map.dart';

/// Captures screen — lists all damage capture history and detailed inspection views.
class CapturesScreen extends StatefulWidget {
  const CapturesScreen({super.key});

  @override
  State<CapturesScreen> createState() => _CapturesScreenState();
}

class _CapturesScreenState extends State<CapturesScreen> {
  String _selectedFilter = 'All';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  final List<String> _filters = [
    'All',
    'Detected',
    'Processing',
    'Pending',
    'Resolved',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _filterLabel(String filter, LocaleService loc) {
    if (!loc.isBangla) return filter;
    switch (filter.toLowerCase()) {
      case 'all':
        return 'সকল';
      case 'detected':
        return 'সনাক্তকৃত';
      case 'processing':
        return 'প্রক্রিয়াধীন';
      case 'pending':
        return 'অপেক্ষমাণ';
      case 'resolved':
        return 'সমাধানকৃত';
      default:
        return filter;
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ReportRepository.instance;
    final loc = LocaleService.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([repo, loc]),
      builder: (context, _) {
        final reports = _getFilteredReports(repo.reports);

        return Scaffold(
          backgroundColor: AppTheme.background,
          body: RefreshIndicator(
            color: AppTheme.accentCyan,
            backgroundColor: Colors.white,
            onRefresh: () async {
              HapticFeedback.lightImpact();
              await SyncService.instance.syncNow();
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
              // Clean Modern Header
              SliverToBoxAdapter(
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 14, 22, 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              loc.t('captures_title'),
                              style: const TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.textPrimary,
                                letterSpacing: -0.7,
                              ),
                            ),
                          ],
                        ),
                        // Circular Refresh Button
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () async {
                                HapticFeedback.lightImpact();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      loc.isBangla
                                          ? 'ক্লাউডের সাথে ক্যাপচার সিঙ্ক হচ্ছে...'
                                          : 'Syncing captures with cloud...',
                                    ),
                                    duration: const Duration(milliseconds: 1200),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                                await SyncService.instance.syncNow();
                              },
                              child: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white,
                                  border: Border.all(
                                    color: AppTheme.borderLight,
                                    width: 1.2,
                                  ),
                                  boxShadow: AppTheme.cardShadow,
                                ),
                                child: const Center(
                                  child: Icon(
                                    Icons.refresh_rounded,
                                    size: 20,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            // Circular Profile Button
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const ProfileScreen(),
                                  ),
                                );
                              },
                              child: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white,
                                  border: Border.all(
                                    color: AppTheme.borderLight,
                                    width: 1.2,
                                  ),
                                  boxShadow: AppTheme.cardShadow,
                                ),
                                child: const Center(
                                  child: Icon(
                                    Icons.person_outline_rounded,
                                    size: 21,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Search Bar
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
                  child: Container(
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: AppTheme.borderLight,
                        width: 1.2,
                      ),
                      boxShadow: AppTheme.cardShadow,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.search_rounded,
                          size: 19,
                          color: AppTheme.textMuted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                            onChanged: (val) =>
                                setState(() => _searchQuery = val),
                            decoration: InputDecoration(
                              hintText: loc.isBangla
                                  ? 'ক্ষতির ধরন অনুসন্ধান...'
                                  : 'Search damage type...',
                              hintStyle: const TextStyle(
                                color: AppTheme.textMuted,
                                fontSize: 12.5,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                        if (_searchQuery.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            child: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: AppTheme.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),

              // Status Filter Chips
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                  child: Row(
                    children: _filters.map((f) {
                      final isSelected = _selectedFilter == f;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () {
                            setState(() => _selectedFilter = f);
                            HapticFeedback.selectionClick();
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppTheme.obsidianBlack
                                  : AppTheme.chipBackground,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isSelected
                                    ? AppTheme.obsidianBlack
                                    : AppTheme.chipBorder,
                              ),
                            ),
                            child: Text(
                              _filterLabel(f, loc),
                              style: TextStyle(
                                color: isSelected
                                    ? Colors.white
                                    : AppTheme.textPrimary,
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),

              // Results Counter
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 4, 22, 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        loc.isBangla
                            ? '${loc.toBengaliDigits(reports.length)}টি রিপোর্ট পাওয়া গেছে'
                            : '${reports.length} ${reports.length == 1 ? "report" : "reports"} showing',
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Row(
                        children: [
                          const Icon(
                            Icons.swap_vert_rounded,
                            size: 14,
                            color: AppTheme.textMuted,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            loc.isBangla ? 'সর্বশেষ প্রথম' : 'Recent first',
                            style: const TextStyle(
                              color: AppTheme.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // Capture History List or Empty State
              if (reports.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 48, 24, 0),
                    child: Center(
                      child: Column(
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: AppTheme.obsidianBlack.withValues(
                                alpha: 0.05,
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.photo_library_outlined,
                              size: 28,
                              color: AppTheme.textMuted,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            loc.t('no_captures_found'),
                            style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            loc.isBangla
                                ? 'অনুসন্ধান বা ফিল্টার পরিবর্তন করুন, অথবা ক্ষতি স্ক্যান করতে নিচের মাঝের + বাটনে চাপুন।'
                                : 'Try adjusting your search or filters, or tap the center + button in the bottom dock to scan road damage.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppTheme.textMuted,
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 120),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _buildReportCard(reports[index]),
                      );
                    }, childCount: reports.length),
                  ),
                ),
            ],
          ),
        ),
      );
      },
    );
  }

  List<DamageReport> _getFilteredReports(List<DamageReport> all) {
    return all.where((r) {
      final matchesFilter =
          _selectedFilter == 'All' ||
          r.status.toLowerCase() == _selectedFilter.toLowerCase();

      final matchesQuery =
          _searchQuery.isEmpty ||
          r.damageType.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          r.address.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          r.id.toLowerCase().contains(_searchQuery.toLowerCase());

      return matchesFilter && matchesQuery;
    }).toList();
  }

  String _formatTimeAgo(DateTime dt, [LocaleService? loc]) {
    final l = loc ?? LocaleService.instance;
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return l.isBangla ? 'এইমাত্র' : 'Just now';
    if (diff.inMinutes < 60) {
      return l.isBangla
          ? '${l.toBengaliDigits(diff.inMinutes)} মি. আগে'
          : '${diff.inMinutes}m ago';
    }
    if (diff.inHours < 24) {
      return l.isBangla
          ? '${l.toBengaliDigits(diff.inHours)} ঘ. আগে'
          : '${diff.inHours}h ago';
    }
    if (diff.inDays == 1) return l.isBangla ? 'গতকাল' : 'Yesterday';
    return l.isBangla
        ? '${l.toBengaliDigits(diff.inDays)} দিন আগে'
        : '${diff.inDays}d ago';
  }

  /// Card item in history list styled like the homepage bordered cards
  Widget _buildReportCard(DamageReport report) {
    final loc = LocaleService.instance;
    final severityColor = AppTheme.getSeverityColor(report.severity);
    final hasPhoto = report.imagePath != null &&
        report.imagePath!.isNotEmpty &&
        (report.imagePath!.startsWith('http') ||
            File(report.imagePath!).existsSync());
    final timeStr = _formatTimeAgo(report.timestamp, loc);

    final isGpsOrUnavailable =
        report.address.trim().startsWith('GPS') ||
        report.address.toLowerCase().contains('unavailable') ||
        report.address.toLowerCase().contains('unknown');
    final displayAddress = isGpsOrUnavailable ? null : report.address.trim();
    final showStatusBadge = report.status.toLowerCase() != 'detected';

    return GestureDetector(
      onTap: () => _showReportDetailModal(report),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: AppTheme.obsidianBlack.withValues(alpha: 0.25),
            width: 1.5,
          ),
          boxShadow: AppTheme.cardShadow,
        ),
        child: Row(
          children: [
            // Left: 48x48 Squircle with photo or damage badge
            if (hasPhoto)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  children: [
                    ReportImage(
                      imagePath: report.imagePath,
                      width: 48,
                      height: 48,
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: AppTheme.obsidianBlack,
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(6),
                          ),
                        ),
                        child: const Icon(
                          Icons.camera_alt,
                          size: 9,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              JellyBadge.fromDamageType(
                report.damageType,
                size: 48,
                iconSize: 22,
              ),
            const SizedBox(width: 14),

            // Middle Column: Title and Subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          loc.translateDamageType(report.damageType),
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (showStatusBadge)
                        Container(
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: report.statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: report.statusColor.withValues(alpha: 0.25),
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                report.statusIcon,
                                size: 9,
                                color: report.statusColor,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                loc.translateStatus(report.status).toUpperCase(),
                                style: TextStyle(
                                  color: report.statusColor,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Text(
                        timeStr,
                        style: const TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 3,
                        height: 3,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTheme.textMuted,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        loc.translateSeverity(report.severity),
                        style: TextStyle(
                          color: severityColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (report.hasMultipleDefects) ...[
                        const SizedBox(width: 8),
                        Container(
                          width: 3,
                          height: 3,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.accentOrange.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: AppTheme.accentOrange.withValues(
                                alpha: 0.3,
                              ),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            loc.isBangla
                                ? '${loc.toBengaliDigits(report.defectCount)}টি ঝুঁকি'
                                : '${report.defectCount} Hazards',
                            style: const TextStyle(
                              color: AppTheme.accentOrange,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                      if (displayAddress != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          width: 3,
                          height: 3,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            displayAddress,
                            style: const TextStyle(
                              color: AppTheme.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(width: 6),
            // Right: Chevron '>'
            const Icon(
              Icons.chevron_right_rounded,
              color: AppTheme.textMuted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  /// Crack Detail View (BottomSheet Modal)
  void _showReportDetailModal(
    DamageReport report, {
    bool isNewCapture = false,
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
                                  ? 'ক্ষতি সংরক্ষিত হয়েছে এবং GPS ট্যাগ যুক্ত হয়েছে!'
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
                        child: _buildMetricTile(
                          loc.isBangla ? 'নিশ্চয়তা' : 'Confidence',
                          report.confidenceScore > 0
                              ? (loc.isBangla
                                  ? '${loc.toBengaliDigits((report.confidenceScore * 100).toStringAsFixed(1))}%'
                                  : '${(report.confidenceScore * 100).toStringAsFixed(1)}%')
                              : (loc.isBangla ? 'সনাক্তকৃত' : 'Detected'),
                          Icons.verified_outlined,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildMetricTile(
                          loc.isBangla ? 'তীব্রতা' : 'Severity',
                          loc.translateSeverity(report.severity),
                          Icons.speed_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildMetricTile(
                          report.hasMultipleDefects
                              ? (loc.isBangla ? 'মোট ত্রুটি' : 'Total Defects')
                              : (loc.isBangla ? 'ফ্রেম কভারেজ' : 'Frame Coverage'),
                          report.hasMultipleDefects
                              ? (loc.isBangla
                                  ? '${loc.toBengaliDigits(report.defectCount)}টি সনাক্ত'
                                  : '${report.defectCount} detected')
                              : (report.boundingBox != null
                                    ? (loc.isBangla
                                        ? '${loc.toBengaliDigits((report.boundingBox!.width * report.boundingBox!.height * 100).toStringAsFixed(1))}%'
                                        : '${(report.boundingBox!.width * report.boundingBox!.height * 100).toStringAsFixed(1)}%')
                                    : (loc.isBangla ? 'সনাক্তকৃত' : 'Detected')),
                          report.hasMultipleDefects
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
                            GestureDetector(
                              onTap: () {
                                Clipboard.setData(
                                  ClipboardData(
                                    text:
                                        '${report.latitude}, ${report.longitude}',
                                  ),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      loc.isBangla
                                          ? 'স্থানাঙ্ক কপি করা হয়েছে!'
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

                  // Action Buttons: Reopen/Resolve & Show on Map
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: Icon(
                            report.status == 'resolved'
                                ? Icons.replay
                                : Icons.check_circle_outline,
                            size: 15,
                          ),
                          label: Text(
                            report.status == 'resolved'
                                ? (loc.isBangla ? 'পুনরায় খুলুন' : 'Reopen')
                                : (loc.isBangla ? 'সমাধান করুন' : 'Resolve'),
                            style: const TextStyle(fontSize: 12),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: report.status == 'resolved'
                                ? AppTheme.textPrimary
                                : AppTheme.severityLow,
                            side: BorderSide(
                              color: report.status == 'resolved'
                                  ? AppTheme.borderMedium
                                  : AppTheme.severityLow,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            ReportRepository.instance.toggleResolve(report.id);
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  report.status == 'resolved'
                                      ? (loc.isBangla
                                          ? 'রিপোর্ট পুনরায় খোলা হয়েছে'
                                          : 'Report reopened')
                                      : (loc.isBangla
                                          ? 'সমাধান হিসেবে চিহ্নিত!'
                                          : 'Marked as resolved!'),
                                ),
                                duration: const Duration(seconds: 1),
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
                          onPressed: () {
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

  Widget _buildMetricTile(String label, String value, IconData icon) {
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
