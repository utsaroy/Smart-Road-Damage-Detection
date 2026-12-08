import 'package:amar_path/screens/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../core/models.dart';
import '../core/report_repository.dart';
import '../core/sync_service.dart';
import '../core/locale_service.dart';
import '../widgets/jelly_badge.dart';
import '../widgets/report_image.dart';
import 'hazard_detail_screen.dart';

enum _CaptureSortMode { recentFirst, highestSeverity, oldestFirst }

/// Captures screen — lists all damage capture history and detailed inspection views.
class CapturesScreen extends StatefulWidget {
  const CapturesScreen({super.key});

  @override
  State<CapturesScreen> createState() => _CapturesScreenState();
}

class _CapturesScreenState extends State<CapturesScreen> {
  String _selectedFilter = 'All';
  String _searchQuery = '';
  _CaptureSortMode _sortMode = _CaptureSortMode.recentFirst;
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
      listenable: Listenable.merge([repo.capturesVersion, loc]),
      builder: (context, _) {
        final reports = _getFilteredReports(repo.savedCaptures);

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
                                ScaffoldMessenger.of(context)
                                  ..hideCurrentSnackBar()
                                  ..showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        loc.isBangla
                                            ? 'ক্লাউডের সাথে ক্যাপচার সিঙ্ক হচ্ছে...'
                                            : 'Syncing captures with cloud...',
                                      ),
                                      duration: const Duration(milliseconds: 1200),
                                      margin: const EdgeInsets.fromLTRB(
                                        16,
                                        0,
                                        16,
                                        92,
                                      ),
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
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _sortMode = _CaptureSortMode.values[
                                (_sortMode.index + 1) %
                                    _CaptureSortMode.values.length];
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.chipBackground,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.swap_vert_rounded,
                                size: 14,
                                color: AppTheme.textSecondary,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                _sortLabel(loc),
                                style: const TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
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

  String _sortLabel(LocaleService loc) {
    switch (_sortMode) {
      case _CaptureSortMode.recentFirst:
        return loc.isBangla ? 'সর্বশেষ প্রথম' : 'Recent first';
      case _CaptureSortMode.highestSeverity:
        return loc.isBangla ? 'গুরুত্ব অনুযায়ী' : 'Severity';
      case _CaptureSortMode.oldestFirst:
        return loc.isBangla ? 'পুরাতন প্রথম' : 'Oldest first';
    }
  }

  static int _severityRank(String sev) {
    switch (sev.trim().toLowerCase()) {
      case 'critical':
        return 4;
      case 'high':
        return 3;
      case 'medium':
        return 2;
      default:
        return 1;
    }
  }

  List<DamageReport> _getFilteredReports(List<DamageReport> all) {
    final filtered = all.where((r) {
      final s = r.status.trim().toLowerCase();
      final bool matchesFilter;
      switch (_selectedFilter.toLowerCase()) {
        case 'all':
          matchesFilter = true;
          break;
        case 'detected':
          matchesFilter = (s == 'detected' || s == 'pending') &&
              !r.isPendingResolution;
          break;
        case 'processing':
          matchesFilter = s == 'processing' ||
              s == 'assigned' ||
              s == 'under_repair' ||
              s == 'rework_required';
          break;
        case 'pending':
          matchesFilter = !DamageReport.isActiveRepairWorkStatus(s) &&
              (s == 'pending_resolution' ||
                  s == 'repair_submitted' ||
                  r.isPendingResolution);
          break;
        case 'resolved':
          matchesFilter = r.isResolved;
          break;
        default:
          matchesFilter = s == _selectedFilter.toLowerCase();
      }

      final matchesQuery =
          _searchQuery.isEmpty ||
          r.damageType.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          r.address.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          r.id.toLowerCase().contains(_searchQuery.toLowerCase());

      return matchesFilter && matchesQuery;
    }).toList();

    filtered.sort((a, b) {
      switch (_sortMode) {
        case _CaptureSortMode.recentFirst:
          return b.timestamp.compareTo(a.timestamp);
        case _CaptureSortMode.oldestFirst:
          return a.timestamp.compareTo(b.timestamp);
        case _CaptureSortMode.highestSeverity:
          final cmp =
              _severityRank(b.severity).compareTo(_severityRank(a.severity));
          return cmp != 0 ? cmp : b.timestamp.compareTo(a.timestamp);
      }
    });

    return filtered;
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
    final hasPhoto = report.imagePath != null && report.imagePath!.isNotEmpty;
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
                      if (showStatusBadge) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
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
                      const SizedBox(width: 6),
                      Container(
                        width: 3,
                        height: 3,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTheme.textMuted,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        loc.translateSeverity(report.severity),
                        style: TextStyle(
                          color: severityColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (displayAddress != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          width: 3,
                          height: 3,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(width: 6),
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
                  if (report.verificationCount > 1 || report.hasMultipleDefects) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (report.verificationCount > 1)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: AppTheme.obsidianBlack.withValues(alpha: 0.07),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              loc.isBangla
                                  ? '👍 ${loc.toBengaliDigits(report.verificationCount)} জন নিশ্চিত'
                                  : '👍 ${report.verificationCount} verified',
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (report.hasMultipleDefects)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.accentOrange.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(5),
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
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(width: 6),
            IconButton(
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: AppTheme.textMuted,
                size: 19,
              ),
              tooltip: loc.t('delete_report'),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
              onPressed: () => _confirmDeleteReport(report, loc),
            ),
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

  Future<void> _confirmDeleteReport(
    DamageReport report,
    LocaleService loc,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(loc.t('delete_report')),
        content: Text(
          loc.isBangla
              ? 'আপনি কি এই রিপোর্টটি স্থায়ীভাবে মুছে ফেলতে চান?'
              : 'Remove this hazard report from your saved history?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(loc.isBangla ? 'বাতিল' : 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              loc.t('delete_report'),
              style: const TextStyle(color: AppTheme.severityCritical),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ReportRepository.instance.deleteReport(
        report.id,
        deleteRemoteIfOwned: true,
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                loc.isBangla ? 'রিপোর্ট মুছে ফেলা হয়েছে' : 'Report deleted',
              ),
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 92),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    }
  }

  void _showReportDetailModal(DamageReport report) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => HazardDetailScreen(report: report),
      ),
    );
  }
}
