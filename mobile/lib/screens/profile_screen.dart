import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fl_chart/fl_chart.dart';

import 'hazard_detail_screen.dart';

import '../core/theme.dart';
import '../core/models.dart';
import '../core/report_repository.dart';
import '../core/alert_service.dart';
import '../core/auth_service.dart';
import '../core/sync_service.dart';
import '../core/location_service.dart';
import '../core/tflite_detector.dart';
import '../core/geo_tagger.dart';
// Supabase backend active
import '../core/locale_service.dart';
import '../widgets/section_header.dart';
import '../widgets/jelly_badge.dart';
import '../widgets/report_image.dart';

/// Profile screen — shows activity overview, contribution overview,
/// recent inspections list, and comprehensive settings & system options.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  String _formatTimeAgo(DateTime dt, [LocaleService? loc]) {
    final diff = DateTime.now().difference(dt);
    final l = loc ?? LocaleService.instance;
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

  @override
  Widget build(BuildContext context) {
    final repo = ReportRepository.instance;

    return ListenableBuilder(
      listenable: LocaleService.instance,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: AppTheme.background,
          body: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // Clean top header with back button and share button
              SliverToBoxAdapter(
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 14, 22, 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              GestureDetector(
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  Navigator.of(context).pop();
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
                                      Icons.arrow_back_rounded,
                                      size: 20,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      LocaleService.instance.isBangla
                                          ? 'প্রোফাইল'
                                          : 'Profile',
                                      style: const TextStyle(
                                        fontSize: 30,
                                        fontWeight: FontWeight.w900,
                                        color: AppTheme.textPrimary,
                                        letterSpacing: -0.7,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      LocaleService.instance.isBangla
                                          ? 'অ্যাক্টিভিটি ও সিস্টেম সেটিংস'
                                          : 'Activity & System Settings',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: AppTheme.textSecondary,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Share profile button
                        GestureDetector(
                          onTap: () async {
                            HapticFeedback.lightImpact();
                            final auth = AuthService.instance;
                            final stats = ReportRepository.instance.stats;
                            final summary =
                                'Sorok Surokkha Citizen Profile: ${auth.displayName} '
                                '(${auth.displayRole}) | Captures: ${stats.totalCaptures} | '
                                'Hazards Found: ${stats.detectedDamages}';
                            await Clipboard.setData(ClipboardData(text: summary));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    LocaleService.instance.isBangla
                                        ? 'প্রোফাইল তথ্য ক্লিপবোর্ডে কপি করা হয়েছে'
                                        : 'Profile summary copied to clipboard',
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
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
                                Icons.share_outlined,
                                size: 19,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Profile Identity Card
                      _buildProfileCard(context),
                      const SizedBox(height: 22),

                      // 1. Activity Overview + 2. Damage Analytics (rebuild only on capture changes)
                      ListenableBuilder(
                        listenable: repo.capturesVersion,
                        builder: (context, _) {
                          final stats = repo.stats;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SectionHeader(
                                title: LocaleService.instance.isBangla
                                    ? 'অ্যাক্টিভিটি বিবরণী'
                                    : 'Activity Overview',
                                icon: Icons.insights_rounded,
                                iconColor: AppTheme.accentAmber,
                              ),
                              const SizedBox(height: 12),
                              _buildActivityMetricsTile(stats),
                              const SizedBox(height: 24),

                              SectionHeader(
                                title: LocaleService.instance.isBangla
                                    ? 'ক্ষতি বিশ্লেষণ'
                                    : 'Damage Analytics',
                                icon: Icons.analytics_rounded,
                                iconColor: AppTheme.accentOrange,
                              ),
                              const SizedBox(height: 12),

                              // Damage Type Pie Chart
                              _buildDamageDistributionChart(repo),
                              const SizedBox(height: 16),

                              // Severity Breakdown Progress Bars
                              _buildSeverityBreakdownBars(repo),
                              const SizedBox(height: 16),
                            ],
                          );
                        },
                      ),

                      // Local Upazilla Road Health Card (memoized per region)
                      const _UpazillaHealthCard(),
                      const SizedBox(height: 24),

                      // 3. Recent Activity Section
                      ListenableBuilder(
                        listenable: repo.capturesVersion,
                        builder: (context, _) {
                          final recent = repo.savedCaptures.take(4).toList();
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SectionHeader(
                                title: LocaleService.instance.isBangla
                                    ? 'সাম্প্রতিক কার্যক্রম'
                                    : 'Recent Activity',
                                icon: Icons.history_rounded,
                                iconColor: AppTheme.aiLavender,
                              ),
                              const SizedBox(height: 12),
                              if (recent.isEmpty)
                                _buildEmptyActivityCard()
                              else
                                ...recent.map(
                                  (report) => Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: _buildProfileReportCard(report, context),
                                  ),
                                ),
                              const SizedBox(height: 24),
                            ],
                          );
                        },
                      ),

                      // Language Settings Section
                      SectionHeader(
                        title: LocaleService.instance.t('language_setting'),
                        icon: Icons.language_rounded,
                        iconColor: AppTheme.jellyPurpleColor,
                      ),
                      const SizedBox(height: 12),
                      _buildLanguageSection(context),
                      const SizedBox(height: 20),

                      // 4. Settings & Options Section (isolated so toggles never rebuild charts)
                      SectionHeader(
                        title: LocaleService.instance.isBangla
                            ? 'বিপদ ও সতর্কতা সেটিংস'
                            : 'Hazard & Alert Settings',
                        icon: Icons.radar_rounded,
                        iconColor: AppTheme.accentAmber,
                      ),
                      const SizedBox(height: 12),
                      ListenableBuilder(
                        listenable: repo.alertSettingsVersion,
                        builder: (context, _) =>
                            _buildAlertSettingsSection(repo, context),
                      ),
                      const SizedBox(height: 20),

                      SectionHeader(
                        title: LocaleService.instance.isBangla
                            ? 'অন-ডিভাইস এআই মডেল'
                            : 'On-Device AI Pipeline',
                        icon: Icons.memory_rounded,
                        iconColor: AppTheme.accentOrange,
                      ),
                      const SizedBox(height: 12),
                      _buildCaptureSettingsSection(context),
                      const SizedBox(height: 20),

                      SectionHeader(
                        title: LocaleService.instance.isBangla
                            ? 'সিস্টেম ও স্টোরেজ'
                            : 'System & Storage',
                        icon: Icons.settings_system_daydream,
                        iconColor: Colors.blueAccent,
                      ),
                      const SizedBox(height: 12),
                      _buildSystemSettingsSection(context),

                      const SizedBox(height: 120),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildProfileCard(BuildContext context) {
    final auth = AuthService.instance;

    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        final name = auth.displayName;
        final email = auth.displayEmail;
        final role = auth.displayRole;

        final parts = name
            .trim()
            .split(' ')
            .where((p) => p.isNotEmpty)
            .toList();
        final initials = parts.isNotEmpty
            ? (parts.length > 1
                  ? '${parts[0][0]}${parts[1][0]}'.toUpperCase()
                  : parts[0][0].toUpperCase())
            : 'UR';

        return Container(
          padding: const EdgeInsets.all(18),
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
              // Avatar
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.obsidianBlack,
                  boxShadow: AppTheme.cardShadow,
                ),
                child: Center(
                  child: Text(
                    initials,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),

              // User Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.accentCyan.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            LocaleService.instance.isBangla
                                ? (role.toLowerCase() == 'citizen'
                                    ? 'নাগরিক'
                                    : (role.toLowerCase() == 'admin'
                                        ? 'অ্যাডমিন'
                                        : role))
                                : role,
                            style: const TextStyle(
                              color: AppTheme.accentCyan,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            email,
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Activity Overview: Single unified tile displaying 4 key metrics
  Widget _buildActivityMetricsTile(UserStats stats) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppTheme.obsidianBlack.withValues(alpha: 0.25),
          width: 1.5,
        ),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _buildActivityStatItem(
                  title: LocaleService.instance.isBangla
                      ? 'মোট ক্যাপচার'
                      : 'Total Captures',
                  value: LocaleService.instance.toBengaliDigits(
                    stats.totalCaptures,
                  ),
                  icon: Icons.camera_alt_outlined,
                  color: AppTheme.accentOrange,
                ),
              ),
              Container(width: 1, height: 44, color: AppTheme.borderLight),
              Expanded(
                child: _buildActivityStatItem(
                  title: LocaleService.instance.isBangla
                      ? 'সনাক্ত ক্ষতি'
                      : 'Damages Found',
                  value: LocaleService.instance.toBengaliDigits(
                    stats.detectedDamages,
                  ),
                  icon: Icons.search_rounded,
                  color: AppTheme.severityHigh,
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: AppTheme.borderLight),
          ),
          Row(
            children: [
              Expanded(
                child: _buildActivityStatItem(
                  title: LocaleService.instance.isBangla
                      ? 'স্ক্যানকৃত দূরত্ব'
                      : 'Distance Scanned',
                  value: LocaleService.instance.isBangla
                      ? '${LocaleService.instance.toBengaliDigits(stats.kmCovered.toStringAsFixed(2))} কিমি'
                      : '${stats.kmCovered.toStringAsFixed(2)} km',
                  icon: Icons.route_rounded,
                  color: AppTheme.longitudinalCrack,
                ),
              ),
              Container(width: 1, height: 44, color: AppTheme.borderLight),
              Expanded(
                child: _buildActivityStatItem(
                  title: LocaleService.instance.isBangla
                      ? 'সমাধানকৃত সমস্যা'
                      : 'Issues Resolved',
                  value: LocaleService.instance.toBengaliDigits(
                    stats.resolvedIssues,
                  ),
                  icon: Icons.task_alt,
                  color: AppTheme.severityLow,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static Widget _buildActivityStatItem({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  value,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  /// Damage Type Pie Chart
  Widget _buildDamageDistributionChart(ReportRepository repo) {
    final Map<String, int> data = {};
    for (final r in repo.savedCaptures) {
      if (r.damageType.isNotEmpty &&
          r.damageType.toLowerCase() != 'no damage detected' &&
          r.damageType.toLowerCase() != 'clear road') {
        data[r.damageType] = (data[r.damageType] ?? 0) + 1;
      }
    }
    final total = data.values.fold<int>(0, (a, b) => a + b);

    if (total == 0) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppTheme.borderMedium, width: 1.2),
          boxShadow: AppTheme.cardShadow,
        ),
        child: Column(
          children: [
            Icon(Icons.pie_chart_outline, color: AppTheme.textMuted, size: 36),
            SizedBox(height: 10),
            Text(
              LocaleService.instance.isBangla
                  ? 'এখনও কোনো ক্ষতি সনাক্ত হয়নি'
                  : 'No Damage Detections Yet',
              style: TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: 4),
            Text(
              LocaleService.instance.isBangla
                  ? 'এআই ক্ষতি শ্রেণিবিন্যাস দেখতে রাস্তার ছবি তুলুন।'
                  : 'Capture road photos to see AI damage classification breakdown.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.borderMedium, width: 1.2),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleService.instance.isBangla
                ? 'ক্ষতির ধরন বণ্টন'
                : 'Damage Type Distribution',
            style: TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                flex: 5,
                child: SizedBox(
                  height: 160,
                  child: RepaintBoundary(
                    child: PieChart(
                    PieChartData(
                      sectionsSpace: 3,
                      centerSpaceRadius: 28,
                      sections: data.entries.map((e) {
                        final color = AppTheme.getDamageTypeColor(e.key);
                        final percent = ((e.value / total) * 100).toInt();
                        return PieChartSectionData(
                          value: e.value.toDouble(),
                          color: color,
                          title:
                              '${LocaleService.instance.toBengaliDigits(percent)}%',
                          titleStyle: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                          radius: 46,
                        );
                      }).toList(),
                    ),
                  ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 4,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: data.entries.map((e) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: AppTheme.getDamageTypeColor(e.key),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${LocaleService.instance.translateDamageType(e.key)} (${LocaleService.instance.toBengaliDigits(e.value)})',
                              style: const TextStyle(
                                color: AppTheme.textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Severity Breakdown Progress Bars
  Widget _buildSeverityBreakdownBars(ReportRepository repo) {
    final Map<String, int> counts = {
      'Critical': 0,
      'High': 0,
      'Medium': 0,
      'Low': 0,
    };
    for (final r in repo.savedCaptures) {
      final key = switch (r.severity.trim().toLowerCase()) {
        'critical' => 'Critical',
        'high' => 'High',
        'medium' => 'Medium',
        'low' => 'Low',
        _ => null,
      };
      if (key != null) {
        counts[key] = counts[key]! + 1;
      }
    }
    final total = counts.values.fold<int>(0, (a, b) => a + b);

    if (total == 0) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.borderMedium, width: 1.2),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleService.instance.isBangla
                ? 'তীব্রতার বিভাজন'
                : 'Severity Breakdown',
            style: TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          ...counts.entries.map((e) {
            final percent = e.value / total;
            final color = AppTheme.getSeverityColor(e.key);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            LocaleService.instance.translateSeverity(e.key),
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        LocaleService.instance.isBangla
                            ? '${LocaleService.instance.toBengaliDigits(e.value)} (${LocaleService.instance.toBengaliDigits((percent * 100).toInt())}%)'
                            : '${e.value} (${(percent * 100).toInt()}%)',
                        style: TextStyle(
                          color: color,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: percent,
                      backgroundColor: AppTheme.chipBackground,
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                      minHeight: 5,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  /// Empty state placeholder for recent inspections
  Widget _buildEmptyActivityCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.borderMedium, width: 1.2),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        children: [
          Icon(Icons.history_toggle_off, color: AppTheme.textMuted, size: 36),
          SizedBox(height: 10),
          Text(
            LocaleService.instance.isBangla
                ? 'কোনো সাম্প্রতিক কার্যক্রম নেই'
                : 'No Recent Activity',
            style: TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 4),
          Text(
            LocaleService.instance.isBangla
                ? 'রেকর্ডকৃত পরিদর্শন এবং সড়ক স্ক্যান এখানে প্রদর্শিত হবে।'
                : 'Recorded inspections and road damage scans will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
          ),
        ],
      ),
    );
  }

  /// Recent Inspection card item
  Widget _buildProfileReportCard(DamageReport report, BuildContext context) {
    final severityColor = AppTheme.getSeverityColor(report.severity);
    final hasPhoto =
        report.imagePath != null && report.imagePath!.isNotEmpty;
    final timeStr = _formatTimeAgo(report.timestamp, LocaleService.instance);

    final isGpsOrUnavailable =
        report.address.trim().startsWith('GPS') ||
        report.address.toLowerCase().contains('unavailable') ||
        report.address.toLowerCase().contains('unknown');
    final displayAddress = isGpsOrUnavailable ? null : report.address.trim();
    final showStatusBadge = report.status.toLowerCase() != 'detected';

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => HazardDetailScreen(report: report),
          ),
        );
      },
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

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          LocaleService.instance.translateDamageType(
                            report.damageType,
                          ),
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
                          child: Text(
                            LocaleService.instance
                                .translateStatus(report.status)
                                .toUpperCase(),
                            style: TextStyle(
                              color: report.statusColor,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.3,
                            ),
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
                        LocaleService.instance.translateSeverity(
                          report.severity,
                        ),
                        style: TextStyle(
                          color: severityColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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

  /// Language Preference Setting
  Widget _buildLanguageSection(BuildContext context) {
    final locale = LocaleService.instance;
    final isBn = locale.isBangla;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardLight,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.borderMedium, width: 1.2),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppTheme.jellyPurpleColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Center(
              child: Icon(
                Icons.translate_rounded,
                color: AppTheme.jellyPurpleColor,
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isBn ? 'বাংলা (Bangla)' : 'English',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  locale.t('language_setting_sub'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Toggle Pill
          GestureDetector(
            onTap: () async {
              HapticFeedback.selectionClick();
              await locale.toggleLanguage();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      locale.t(
                        locale.isBangla
                            ? 'language_switched_bn'
                            : 'language_switched_en',
                      ),
                    ),
                    duration: const Duration(milliseconds: 1400),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.obsidianBlack,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                isBn ? 'Switch to EN' : 'বাংলায় দেখুন',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Scan Radius Slider Setting
  Widget _buildScanRadiusTile(ReportRepository repo) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderLight, width: 1.2),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppTheme.chipBackground,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.radar_rounded,
                  size: 18,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      LocaleService.instance.t('scan_radius'),
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      LocaleService.instance.isBangla
                          ? 'নিকটবর্তী বিপদের দূরত্ব পরিসীমা'
                          : 'Proximity detection distance range',
                      style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 11,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.aiLavender.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${LocaleService.instance.toBengaliDigits(repo.alertRadius.toInt())} ${LocaleService.instance.isBangla ? "মি." : "m"}',
                  style: const TextStyle(
                    color: AppTheme.aiLavender,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SliderTheme(
            data: SliderThemeData(
              activeTrackColor: AppTheme.obsidianBlack,
              inactiveTrackColor: AppTheme.borderMedium,
              thumbColor: AppTheme.obsidianBlack,
              overlayColor: AppTheme.obsidianBlack.withValues(alpha: 0.1),
              trackHeight: 4,
            ),
            child: Slider(
              value: repo.alertRadius.clamp(10.0, 500.0),
              min: 10,
              max: 500,
              divisions: 49,
              onChanged: (val) {
                repo.setAlertRadius(val, persistImmediately: false);
              },
              onChangeEnd: (val) {
                HapticFeedback.selectionClick();
                repo.setAlertRadius(val, persistImmediately: true);
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                LocaleService.instance.isBangla
                    ? '১০ মি. (কাছে)'
                    : '10m (Near)',
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 10),
              ),
              Text(
                LocaleService.instance.isBangla
                    ? '৫০-৫০০ মি.'
                    : 'Proximity Zone',
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                LocaleService.instance.isBangla
                    ? '৫০০ মি. (দূরে)'
                    : '500m (Far)',
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Alert & Radar Settings
  Widget _buildAlertSettingsSection(
    ReportRepository repo,
    BuildContext context,
  ) {
    return Column(
      children: [
        _buildSettingToggleTile(
          icon: Icons.sensors_rounded,
          title: LocaleService.instance.isBangla
              ? 'ঝুঁকি সতর্কতা রাডার'
              : 'Hazard Alert Radar',
          subtitle: LocaleService.instance.isBangla
              ? 'সক্রিয় ড্রাইভ প্রক্সিমিটি স্ক্যানার ও ঝুঁকি সনাক্তকরণ'
              : 'Active driving proximity scanner and hazard detection',
          value: repo.radarActive,
          onChanged: repo.toggleRadarActive,
        ),
        const SizedBox(height: 8),
        _buildScanRadiusTile(repo),
        const SizedBox(height: 8),
        _buildSettingToggleTile(
          icon: Icons.volume_up_outlined,
          title: LocaleService.instance.isBangla
              ? 'শব্দ সতর্কতা'
              : 'Sound Alerts',
          subtitle: LocaleService.instance.isBangla
              ? 'গুরুতর ঝুঁকির কাছাকাছি পৌঁছালে অডিও অ্যালার্ম বাজান'
              : 'Play proximity alert audio when near critical hazards',
          value: repo.soundAlertsEnabled,
          onChanged: repo.toggleSoundAlerts,
        ),
        const SizedBox(height: 8),
        _buildSettingToggleTile(
          icon: Icons.vibration_rounded,
          title: LocaleService.instance.isBangla
              ? 'হ্যাপটিক কম্পন'
              : 'Haptic Vibration',
          subtitle: LocaleService.instance.isBangla
              ? 'বিপদ পরিসীমায় প্রবেশ করলে ডিভাইস ভাইব্রেট করবে'
              : 'Vibrate device upon entering hazard alert radius',
          value: repo.vibrationEnabled,
          onChanged: repo.toggleVibration,
        ),
        const SizedBox(height: 8),
        _buildSettingToggleTile(
          icon: Icons.notifications_active_outlined,
          title: LocaleService.instance.isBangla
              ? 'পুশ নোটিফিকেশন'
              : 'Push Notifications',
          subtitle: LocaleService.instance.isBangla
              ? 'অ্যাপ খোলা অবস্থায় গাড়ি চালানোর সময় ঝুঁকির সতর্কতা পান'
              : 'Receive alerts when driving near hazards while app is active',
          value: repo.pushNotificationsEnabled,
          onChanged: (val) async {
            if (val) {
              final granted =
                  await AlertService.requestNotificationPermission();
              if (!granted && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      LocaleService.instance.isBangla
                          ? 'সিস্টেম সেটিংসে নোটিফিকেশন অনুমতি বাতিল করা হয়েছে।'
                          : 'Notification permission was denied in system settings.',
                    ),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            }
            repo.togglePushNotifications(val);
          },
        ),
        const SizedBox(height: 8),
        _buildSettingToggleTile(
          icon: Icons.filter_alt_outlined,
          title: LocaleService.instance.isBangla
              ? 'শুধুমাত্র গুরুতর ফিল্টার'
              : 'Critical Only Filter',
          subtitle: LocaleService.instance.isBangla
              ? 'কেবলমাত্র মারাত্মক ও উচ্চ ঝুঁকির জন্য সতর্কবার্তা'
              : 'Only sound warnings for Critical & High damage',
          value: repo.criticalOnlyAlerts,
          onChanged: repo.toggleCriticalOnly,
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.volume_up_rounded, size: 20),
            label: Text(
              LocaleService.instance.isBangla
                  ? 'প্রক্সিমিটি সতর্কতা পরীক্ষা করুন'
                  : 'Test Proximity Alert',
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              foregroundColor: AppTheme.obsidianBlack,
              side: const BorderSide(color: AppTheme.borderMedium),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () async {
              final sound = repo.soundAlertsEnabled;
              final vibrate = repo.vibrationEnabled;
              final push = repo.pushNotificationsEnabled;

              final allOff = !sound && !vibrate && !push;
              final willPlaySound = sound || allOff;
              final willVibrate = vibrate || allOff;
              final willPush = push || allOff;

              if (willPush) {
                final hasPerm =
                    await AlertService.isNotificationPermissionGranted();
                if (!hasPerm) {
                  await AlertService.requestNotificationPermission();
                }
              }

              await AlertService.triggerAlert(
                sound: willPlaySound,
                vibrate: willVibrate,
                notification: willPush,
                title: LocaleService.instance.isBangla
                    ? 'সড়ক ঝুঁকি সতর্কতা (পরীক্ষামূলক)'
                    : 'Road Hazard Alert (Test)',
                message: LocaleService.instance.isBangla
                    ? 'প্রক্সিমিটি সনাক্তকরণ সক্রিয়। ৫০ মিটার সামনে গর্ত সনাক্ত হয়েছে।'
                    : 'Proximity detection active. Pothole detected 50m ahead.',
              );

              if (context.mounted) {
                final channels = [
                  if (willPlaySound)
                    (LocaleService.instance.isBangla ? 'শব্দ' : 'Sound'),
                  if (willVibrate)
                    (LocaleService.instance.isBangla ? 'কম্পন' : 'Vibration'),
                  if (willPush)
                    (LocaleService.instance.isBangla
                        ? 'পুশ নোটিফিকেশন'
                        : 'Push Notification'),
                ].join(' + ');

                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      LocaleService.instance.isBangla
                          ? 'অ্যালার্ট কার্যকর হয়েছে: $channels সক্রিয়!'
                          : 'Alert Triggered: $channels operational!',
                    ),
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 3),
                  ),
                );
              }
            },
          ),
        ),
      ],
    );
  }

  /// Capture & Model Options
  Widget _buildCaptureSettingsSection(BuildContext context) {
    return Column(children: [_buildModelManagementCard(context)]);
  }

  /// Model Information Card
  Widget _buildModelManagementCard(BuildContext context) {
    final loc = LocaleService.instance;
    final detector = TFLiteDetector.instance;

    return ListenableBuilder(
      listenable: detector,
      builder: (context, _) {
        final info = detector.currentModelInfo;
        final isReady = detector.isLoaded;
        final statusColor = isReady ? AppTheme.severityLow : AppTheme.accentAmber;

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.borderLight, width: 1.3),
            boxShadow: AppTheme.cardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppTheme.aiLavender.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.memory_rounded,
                      size: 22,
                      color: AppTheme.obsidianBlack,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          loc.isBangla
                              ? '${info.name} (YOLOv8 অন-ডিভাইস)'
                              : '${info.name} (YOLOv8 On-Device)',
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          loc.isBangla
                              ? 'অন-ডিভাইস YOLO (${loc.toBengaliDigits(info.fileSizeStr)}) + Depth Anything V2'
                              : 'On-Device YOLO (${info.fileSizeStr}) + Depth Anything V2',
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      isReady
                          ? (loc.isBangla ? 'সক্রিয়' : 'Active')
                          : (loc.isBangla ? 'প্রস্তুত' : 'Standby'),
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Architectural Specs Grid
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.background,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.borderLight, width: 1),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _buildSpecItem(
                            label: loc.isBangla ? 'রেজোলিউশন' : 'Resolution',
                            value: loc.isBangla
                                ? '${loc.toBengaliDigits(info.inputWidth)} × ${loc.toBengaliDigits(info.inputHeight)} পিক্সেল'
                                : '${info.resolutionStr} px',
                            icon: Icons.aspect_ratio_rounded,
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 28,
                          color: AppTheme.borderMedium,
                        ),
                        Expanded(
                          child: _buildSpecItem(
                            label: loc.isBangla ? 'লেআউট' : 'Layout',
                            value: info.tensorLayoutStr,
                            icon: Icons.layers_rounded,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16, color: AppTheme.borderLight),
                    Row(
                      children: [
                        Expanded(
                          child: _buildSpecItem(
                            label: loc.isBangla ? 'টেনসর' : 'Tensors',
                            value: loc.toBengaliDigits(info.outputShapeStr),
                            icon: Icons.grid_view_rounded,
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 28,
                          color: AppTheme.borderMedium,
                        ),
                        Expanded(
                          child: _buildSpecItem(
                            label: loc.isBangla ? 'শ্রেণি' : 'Classes',
                            value: loc.isBangla
                                ? '${loc.toBengaliDigits(info.numClasses)}টি ক্ষতির ধরন'
                                : '${info.numClasses} damage ${info.numClasses == 1 ? 'type' : 'types'}',
                            icon: Icons.category_rounded,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSpecItem({
    required String label,
    required String value,
    required IconData icon,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Icon(icon, size: 14, color: AppTheme.textMuted),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textMuted,
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// System Settings Section
  Widget _buildSystemSettingsSection(BuildContext context) {
    return Column(
      children: [
        // Cloud Database & Storage Sync
        ListenableBuilder(
          listenable: SyncService.instance,
          builder: (context, _) {
            final sync = SyncService.instance;
            final isSyncing = sync.isSyncing;
            final pending = sync.pendingUploads;

            return _buildMenuTile(
              icon: Icons.cloud_sync_outlined,
              title: LocaleService.instance.isBangla
                  ? 'ক্লাউড ডাটাবেজ ও স্টোরেজ সিঙ্ক'
                  : 'Cloud Database & Storage Sync',
              subtitle: isSyncing
                  ? (LocaleService.instance.isBangla
                        ? 'সুপাবেসের সাথে রিপোর্ট ও ছবি সিঙ্ক হচ্ছে...'
                        : 'Syncing reports & photos with Supabase...')
                  : (pending > 0
                        ? (LocaleService.instance.isBangla
                              ? '${LocaleService.instance.toBengaliDigits(pending)}টি ছবি আপলোড বাকি'
                              : '$pending pending photo upload(s)')
                        : (LocaleService.instance.isBangla
                              ? 'সকল সড়ক ক্ষতির তথ্য সমন্বিত'
                              : 'All road hazard records synchronized')),
              trailing: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  minimumSize: const Size(60, 32),
                  side: const BorderSide(color: AppTheme.borderMedium),
                  foregroundColor: AppTheme.textPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: isSyncing
                    ? null
                    : () async {
                        HapticFeedback.lightImpact();
                        await sync.syncNow(
                          userLocation:
                              LocationService.instance.lastKnownLocation,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                sync.lastError != null
                                    ? (LocaleService.instance.isBangla
                                          ? 'সিঙ্ক ব্যর্থ: ${sync.lastError}'
                                          : 'Sync failed: ${sync.lastError}')
                                    : (LocaleService.instance.isBangla
                                          ? 'ক্লাউড সিঙ্ক সম্পন্ন হয়েছে!'
                                          : 'Cloud sync complete!'),
                              ),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      },
                child: isSyncing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        LocaleService.instance.isBangla ? 'সিঙ্ক' : 'Sync',
                        style: const TextStyle(fontSize: 11),
                      ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),

        _buildMenuTile(
          icon: Icons.info_outline_rounded,
          title: LocaleService.instance.isBangla
              ? 'স্মার্ট রোড সিস্টেম পরিচিতি'
              : 'About Smart Road System',
          subtitle: LocaleService.instance.isBangla
              ? 'ভার্সন ১.০.০+১ • রিয়েল-টাইম এআই ঝুঁকি সনাক্তকরণ'
              : 'v1.0.0+1 • Real-time AI Hazard Detection',
          onTap: () {
            HapticFeedback.lightImpact();
            final isBn = LocaleService.instance.isBangla;
            showAboutDialog(
              context: context,
              applicationName: isBn ? 'সড়ক সুরক্ষা' : 'Sorok Surokkha',
              applicationVersion: '1.0.0+1',
              applicationIcon: const Icon(
                Icons.shield_outlined,
                color: AppTheme.obsidianBlack,
                size: 36,
              ),
              children: [
                Text(
                  isBn
                      ? 'অন-ডিভাইস YOLOv8 ও Depth Anything V2 এআই এবং জিপিএস-ভিত্তিক রিয়েল-টাইম সড়কের গর্ত ও ফাটল সনাক্তকরণ এবং স্থানীয় কর্তৃপক্ষের সাথে মেরামত সমন্বয় ব্যবস্থা।'
                      : 'On-device YOLOv8 + Depth Anything V2 AI road hazard detection, duplicate visual-spatial matching, and coordinated repair tracking.',
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        // Dedicated Red Logout Button
        ListenableBuilder(
          listenable: AuthService.instance,
          builder: (context, _) {
            final auth = AuthService.instance;

            return SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: Text(
                  LocaleService.instance.isBangla ? 'লগআউট' : 'Logout',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.severityHigh,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () async {
                  HapticFeedback.mediumImpact();
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      title: Text(
                        LocaleService.instance.isBangla
                            ? 'লগআউট করতে চান?'
                            : 'Sign Out?',
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      content: Text(
                        LocaleService.instance.isBangla
                            ? 'আপনি কি নিশ্চিত যে আপনি ${LocaleService.instance.appName} থেকে লগআউট করতে চান?'
                            : 'Are you sure you want to log out of ${LocaleService.instance.appName}?',
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: Text(
                            LocaleService.instance.isBangla
                                ? 'বাতিল'
                                : 'Cancel',
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          child: Text(
                            LocaleService.instance.isBangla
                                ? 'লগআউট'
                                : 'Logout',
                            style: const TextStyle(
                              color: AppTheme.severityHigh,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );

                  if (confirm == true) {
                    await auth.signOut();
                    if (context.mounted) {
                      Navigator.of(context).popUntil((route) => route.isFirst);
                    }
                  }
                },
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildSettingToggleTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderLight, width: 1.2),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppTheme.chipBackground,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: AppTheme.textPrimary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: (val) {
              onChanged(val);
              HapticFeedback.lightImpact();
            },
            activeThumbColor: Colors.white,
            activeTrackColor: AppTheme.obsidianBlack,
            inactiveTrackColor: AppTheme.borderMedium,
          ),
        ],
      ),
    );
  }

  Widget _buildMenuTile({
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? trailing,
    bool isDestructive = false,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDestructive
                ? AppTheme.severityHigh.withValues(alpha: 0.3)
                : AppTheme.borderLight,
            width: 1.2,
          ),
          boxShadow: AppTheme.cardShadow,
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isDestructive
                    ? AppTheme.severityHigh.withValues(alpha: 0.1)
                    : AppTheme.chipBackground,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 18,
                color: isDestructive
                    ? AppTheme.severityHigh
                    : AppTheme.textPrimary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: isDestructive
                          ? AppTheme.severityHigh
                          : AppTheme.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            trailing ??
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppTheme.textMuted,
                ),
          ],
        ),
      ),
    );
  }
}

/// Memoized Local Upazilla Road Health Card so toggling Alert Settings
/// never triggers redundant Supabase network requests or chart rebuilds.
class _UpazillaHealthCard extends StatefulWidget {
  const _UpazillaHealthCard();

  @override
  State<_UpazillaHealthCard> createState() => _UpazillaHealthCardState();
}

class _UpazillaHealthCardState extends State<_UpazillaHealthCard> {
  late final GeoRegionInfo _region;
  late Future<UpazillaDensityStats?> _healthFuture;

  @override
  void initState() {
    super.initState();
    final currentLatLng = LocationService.instance.lastKnownLocation;
    _region = GeoTagger.resolve(
      currentLatLng.latitude,
      currentLatLng.longitude,
    );
    _healthFuture = SyncService.instance.fetchUpazillaRoadHealth(
      upazilla: _region.upazilla,
      district: _region.district,
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = LocaleService.instance;

    return FutureBuilder<UpazillaDensityStats?>(
      future: _healthFuture,
      builder: (context, snapshot) {
        final stats = snapshot.data;
        final areaTitle = stats != null
            ? (loc.isBangla
                ? '${stats.upazillaBn}, ${stats.districtBn}'
                : '${stats.upazillaEn}, ${stats.districtEn}')
            : '${_region.upazilla}, ${_region.district}';

        final totalHazards = stats?.totalHazards ?? 0;
        final resolvedHazards = stats?.resolvedHazards ?? 0;
        final densityPerKm = stats?.hazardDensityPerKm ?? 0.0;
        final resolvedRate = totalHazards > 0
            ? (resolvedHazards / totalHazards).clamp(0.0, 1.0)
            : 0.0;

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppTheme.borderMedium, width: 1.2),
            boxShadow: AppTheme.cardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.accentCyan.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.add_road_rounded,
                      size: 18,
                      color: AppTheme.obsidianBlack,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          loc.isBangla
                              ? 'স্থানীয় সড়কের অবস্থা'
                              : 'Local Upazilla Road Health',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          areaTitle,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (stats != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.chipBackground,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.borderLight),
                      ),
                      child: Text(
                        loc.isBangla
                            ? '${loc.toBengaliDigits(densityPerKm.toStringAsFixed(2))}/কিমি'
                            : '${densityPerKm.toStringAsFixed(2)}/km',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (stats == null)
                Text(
                  loc.isBangla
                      ? 'লাইভ উপজেলা সড়ক পরিসংখ্যান দেখতে অনলাইনে সিঙ্ক করুন।'
                      : 'Connect & sync with cloud to view live municipal density stats for your Upazilla.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.textMuted,
                    height: 1.35,
                  ),
                )
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: ProfileScreen._buildActivityStatItem(
                        title: loc.isBangla ? 'মোট ঝুঁকি' : 'Total Hazards',
                        value: loc.toBengaliDigits(stats.totalHazards),
                        icon: Icons.warning_amber_rounded,
                        color: AppTheme.accentOrange,
                      ),
                    ),
                    Container(width: 1, height: 34, color: AppTheme.borderLight),
                    Expanded(
                      child: ProfileScreen._buildActivityStatItem(
                        title: loc.isBangla ? 'অপেক্ষমাণ' : 'Pending',
                        value: loc.toBengaliDigits(stats.pendingRepairs),
                        icon: Icons.build_circle_outlined,
                        color: AppTheme.severityHigh,
                      ),
                    ),
                    Container(width: 1, height: 34, color: AppTheme.borderLight),
                    Expanded(
                      child: ProfileScreen._buildActivityStatItem(
                        title: loc.isBangla ? 'সমাধানকৃত' : 'Resolved',
                        value: loc.toBengaliDigits(stats.resolvedHazards),
                        icon: Icons.verified_rounded,
                        color: AppTheme.severityLow,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: resolvedRate,
                    backgroundColor: AppTheme.chipBackground,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppTheme.severityLow,
                    ),
                    minHeight: 5,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  loc.isBangla
                      ? 'মেরামত সম্পন্ন: ${loc.toBengaliDigits((resolvedRate * 100).round())}% • মোট সড়ক নেটওয়ার্ক ${loc.toBengaliDigits(stats.roadNetworkKm.toStringAsFixed(0))} কিমি'
                      : 'Repair completion: ${(resolvedRate * 100).round()}% • Road network ${stats.roadNetworkKm.toStringAsFixed(0)} km',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppTheme.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
