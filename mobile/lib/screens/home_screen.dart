import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../core/theme.dart';
import '../core/models.dart';
import '../core/report_repository.dart';
import '../core/location_service.dart';
import '../core/compass_service.dart';
import '../core/alert_service.dart';
import '../core/sync_service.dart';
import '../core/locale_service.dart';
import '../widgets/jelly_badge.dart';
import '../widgets/heading_cone_painter.dart';
import '../widgets/report_image.dart';
// Migrated to HazardDetailScreen
import 'hazard_detail_screen.dart';
import 'full_screen_map.dart';
import 'profile_screen.dart';

/// Home screen — displays interactive hazard map preview and nearby hazards list.
/// Tapping the map opens the full-screen map view.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final MapController _mapController;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  LatLng _userLocation = LocationService.instance.lastKnownLocation;
  StreamSubscription<Position>? _positionSub;
  StreamSubscription<double>? _compassSub;
  double _currentCompassHeading = CompassService.instance.currentHeading;
  String? _lastAlertedHazardId;
  DateTime? _lastAlertTime;
  String? _dismissedBannerHazardId;

  String _selectedCategory = 'All';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  late final NetworkTileProvider _tileProvider = NetworkTileProvider();
  final StreamController<void> _tileResetController =
      StreamController<void>.broadcast();
  Timer? _tileRetryTimer;
  int _tileRetryAttempts = 0;

  static const ColorFilter _darkMapColorFilter = ColorFilter.matrix(<double>[
    -0.80, 0.0, 0.0, 0.0, 260.0,
    0.0, -0.80, 0.0, 0.0, 260.0,
    0.0, 0.0, -0.80, 0.0, 270.0,
    0.0, 0.0, 0.0, 1.0, 0.0,
  ]);

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.85, end: 1.25).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _initCompass();
    _initUserLocation();
    SyncService.instance.startAutoSync();
  }

  Future<void> _checkNotificationPermission() async {
    if (ReportRepository.instance.pushNotificationsEnabled) {
      final granted = await AlertService.isNotificationPermissionGranted();
      if (!granted) {
        await AlertService.requestNotificationPermission();
      }
    }
  }

  void _initCompass() {
    CompassService.instance.start();
    _currentCompassHeading = CompassService.instance.currentHeading;
    _compassSub = CompassService.instance.headingStream.listen((heading) {
      if (mounted) {
        setState(() => _currentCompassHeading = heading);
      }
    });
  }

  Future<void> _initUserLocation() async {
    try {
      final loc = await LocationService.instance.getCurrentLocation();
      if (mounted) {
        final dist = LocationService.instance.distanceBetween(
          _userLocation.latitude,
          _userLocation.longitude,
          loc.latitude,
          loc.longitude,
        );
        setState(() {
          _userLocation = loc;
        });
        if (dist > 15.0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            try {
              _mapController.move(loc, 15.5);
            } catch (_) {}
          });
        }
        _checkProximityHazards(loc, ReportRepository.instance);
        SyncService.instance.syncNow(userLocation: loc);
      }

      // Subscribe to real-time device movement
      final stream = await LocationService.instance.getPermittedPositionStream();
      _positionSub = stream?.listen(
        (pos) {
          if (!mounted) return;
          final newLoc = LatLng(pos.latitude, pos.longitude);
          final movedMeters = LocationService.instance.distanceBetween(
            _userLocation.latitude,
            _userLocation.longitude,
            newLoc.latitude,
            newLoc.longitude,
          );
          final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
          _userLocation = newLoc;
          ReportRepository.instance.recordDistanceTraveled(movedMeters);
          if (isCurrentRoute) {
            setState(() {});
            if (movedMeters > 8.0) {
              try {
                _mapController.move(newLoc, _mapController.camera.zoom);
              } catch (_) {}
            }
          }
          CompassService.instance.updateFromGpsCourse(pos.heading, pos.speed);
          _checkProximityHazards(newLoc, ReportRepository.instance);
          SyncService.instance.onLocationChanged(newLoc);
        },
        onError: (err) {
          debugPrint('HomeScreen position stream error: $err');
        },
        cancelOnError: false,
      );
    } catch (e) {
      debugPrint('HomeScreen: Error fetching GPS location: $e');
    } finally {
      // Safely schedule notification permission prompt AFTER location permission dialog has completely finished
      if (mounted) {
        Future.delayed(const Duration(milliseconds: 1200), () {
          if (mounted) {
            _checkNotificationPermission().then((_) {
              if (mounted) {
                _checkProximityHazards(
                  _userLocation,
                  ReportRepository.instance,
                );
              }
            });
          }
        });
      }
    }
  }

  Future<void> _checkProximityHazards(
    LatLng userLoc,
    ReportRepository repo,
  ) async {
    if (!repo.radarActive) return;

    final hasCompass = CompassService.instance.hasCompassSensor;
    final alerts = repo.getAlertsNearLocation(
      userLoc,
      headingDegrees: hasCompass ? _currentCompassHeading : null,
      forwardOnly: hasCompass,
    );
    if (alerts.isEmpty) return;

    final closest = alerts.first;
    if (ReportRepository.isNoDamageType(closest.damageType)) return;

    final now = DateTime.now();
    if (_lastAlertedHazardId != closest.id ||
        _lastAlertTime == null ||
        now.difference(_lastAlertTime!).inSeconds > 25) {
      _lastAlertedHazardId = closest.id;
      _lastAlertTime = now;

      final locSvc = LocaleService.instance;
      final sevText = locSvc.translateSeverity(closest.severity);
      final typeText = locSvc.translateDamageType(closest.damageType);
      final distText = locSvc.formatDistance(closest.distanceMeters);
      final alertTitle = locSvc.isBangla
          ? '$sevText $typeText সতর্কতা'
          : '${closest.severity} ${closest.damageType} Alert';
      final alertMsg = locSvc.isBangla ? '$distText সামনে' : '$distText ahead';

      // Verify permission before attempting alert
      if (repo.pushNotificationsEnabled) {
        final hasPerm = await AlertService.isNotificationPermissionGranted();
        if (!hasPerm) {
          final granted = await AlertService.requestNotificationPermission();
          if (!granted) {
            // Still play sound & vibration even if user denied push notifications
            await AlertService.triggerAlert(
              sound: repo.soundAlertsEnabled,
              vibrate: repo.vibrationEnabled,
              notification: false,
              hazardId: closest.id,
              title: alertTitle,
              message: alertMsg,
            );
            return;
          }
        }
      }

      await AlertService.triggerAlert(
        sound: repo.soundAlertsEnabled,
        vibrate: repo.vibrationEnabled,
        notification: repo.pushNotificationsEnabled,
        hazardId: closest.id,
        title: alertTitle,
        message: alertMsg,
      );
    }
  }

  @override
  void dispose() {
    _tileRetryTimer?.cancel();
    _tileResetController.close();
    _positionSub?.cancel();
    _compassSub?.cancel();
    CompassService.instance.stop();
    _searchController.dispose();
    _pulseController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _scheduleTileRetry() {
    if (!mounted || _tileRetryAttempts >= 4) return;
    if (_tileRetryTimer?.isActive ?? false) return;
    _tileRetryAttempts++;
    _tileRetryTimer = Timer(Duration(seconds: _tileRetryAttempts * 2), () {
      if (mounted && !_tileResetController.isClosed) {
        _tileResetController.add(null);
      }
    });
  }

  void _openFullScreenMap({
    LatLng? focusLocation,
    MapHazardItem? selectedItem,
  }) {
    HapticFeedback.mediumImpact();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => FullScreenMapScreen(
          initialFocusLocation: focusLocation ?? _userLocation,
          initialSelectedItem: selectedItem,
        ),
      ),
    );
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

  @override
  Widget build(BuildContext context) {
    final repo = ReportRepository.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([repo, LocaleService.instance]),
      builder: (context, _) {
        final effectiveLocation = _userLocation;
        final mapHazards = repo.getMapHazardItems(effectiveLocation);
        final nearbyHazards = repo.getNearbyHazards(
          effectiveLocation,
          items: mapHazards,
        );
        final userCaptureCount = repo.savedCaptures.length;

        final displayedHazards = nearbyHazards.where((h) {
          if (_searchQuery.isNotEmpty) {
            final q = _searchQuery.toLowerCase();
            final matches =
                h.damageType.toLowerCase().contains(q) ||
                h.address.toLowerCase().contains(q) ||
                h.severity.toLowerCase().contains(q);
            if (!matches) return false;
          }
          if (_selectedCategory == 'All') return true;
          if (_selectedCategory == 'Potholes') {
            return h.damageType.toLowerCase().contains('pothole');
          }
          if (_selectedCategory == 'Cracks') {
            return h.damageType.toLowerCase().contains('crack');
          }
          if (_selectedCategory == 'Critical') {
            return h.severity == 'Critical' || h.severity == 'High';
          }
          return true;
        }).toList();

        return Scaffold(
          backgroundColor: AppTheme.background,
          body: RefreshIndicator(
            color: AppTheme.accentCyan,
            backgroundColor: Colors.white,
            onRefresh: () async {
              HapticFeedback.lightImpact();
              _tileRetryAttempts = 0;
              if (!_tileResetController.isClosed) {
                _tileResetController.add(null);
              }
              await SyncService.instance.syncNow(userLocation: _userLocation);
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                // Top Header with Date, Title, Search and Profile
                SliverToBoxAdapter(
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 14, 22, 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 3),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    LocaleService.instance.appName,
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w900,
                                      color: AppTheme.textPrimary,
                                      letterSpacing: -0.8,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Row(
                            children: [
                              // Language Toggle Button (Switches between English and বাংলা)
                              GestureDetector(
                                onTap: () async {
                                  HapticFeedback.selectionClick();
                                  await LocaleService.instance.toggleLanguage();
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context)
                                      ..hideCurrentSnackBar()
                                      ..showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            LocaleService.instance.t(
                                              LocaleService.instance.isBangla
                                                  ? 'language_switched_bn'
                                                  : 'language_switched_en',
                                            ),
                                            style: LocaleService.instance.isBangla
                                                ? GoogleFonts.tiroBangla(
                                                    color: Colors.white,
                                                  )
                                                : null,
                                          ),
                                          duration: const Duration(
                                            milliseconds: 1400,
                                          ),
                                          margin: const EdgeInsets.fromLTRB(
                                            16,
                                            0,
                                            16,
                                            92,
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
                                  child: Center(
                                    child: Text(
                                      LocaleService.instance.isBangla
                                          ? 'EN'
                                          : 'বাং',
                                      style: GoogleFonts.tiroBangla(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.textPrimary,
                                        letterSpacing: -0.2,
                                      ),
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

                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 6),

                        // Live Approaching Hazard HUD Banner (when active alerts in forward cone/radius)
                        ...() {
                          final hasCompass = CompassService.instance.hasCompassSensor;
                          final activeAlerts = repo.getAlertsNearLocation(
                            effectiveLocation,
                            headingDegrees: hasCompass ? _currentCompassHeading : null,
                            forwardOnly: hasCompass,
                            items: mapHazards,
                          );
                          if (activeAlerts.isEmpty) return <Widget>[];
                          final headAlert = activeAlerts.first;
                          if (_dismissedBannerHazardId == headAlert.id) {
                            return <Widget>[];
                          }
                          return [
                            _buildApproachingHazardBanner(headAlert),
                            const SizedBox(height: 12),
                          ];
                        }(),

                        // Live Map Preview Card
                        _buildMapPreviewCard(
                          repo,
                          mapHazards,
                          userCaptureCount,
                        ),
                        const SizedBox(height: 20),

                        // "Nearby Hazards" Section Header
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      LocaleService.instance.t('nearby_hazards'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.textPrimary,
                                        letterSpacing: -0.4,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.obsidianBlack.withValues(
                                        alpha: 0.08,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      LocaleService.instance.toBengaliDigits(
                                        displayedHazards.length,
                                      ),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.obsidianBlack,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                _openFullScreenMap();
                              },
                              child: Text(
                                LocaleService.instance.isBangla
                                    ? 'মানচিত্রে দেখুন'
                                    : 'View on map',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // Compact Search Input for Nearby Hazards
                        Container(
                          height: 42,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppTheme.borderLight,
                              width: 1.1,
                            ),
                            boxShadow: AppTheme.cardShadow,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.search_rounded,
                                size: 18,
                                color: AppTheme.textMuted,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _searchController,
                                  style: const TextStyle(
                                    color: AppTheme.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  onChanged: (val) =>
                                      setState(() => _searchQuery = val),
                                  decoration: InputDecoration(
                                    hintText: LocaleService.instance.t('search_hazards'),
                                    hintStyle: const TextStyle(
                                      color: AppTheme.textMuted,
                                      fontSize: 12,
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
                                    size: 16,
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Quick Category / Filter Pill Chips
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            children: [
                              _buildPillChip(
                                'All',
                                LocaleService.instance.t('filter_all'),
                              ),
                              _buildPillChip(
                                'Potholes',
                                LocaleService.instance.t('filter_pothole'),
                              ),
                              _buildPillChip(
                                'Cracks',
                                LocaleService.instance.t('filter_crack'),
                              ),
                              _buildPillChip(
                                'Critical',
                                LocaleService.instance.t('filter_critical'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Nearby Hazards list
                        if (displayedHazards.isEmpty)
                          _buildEmptyHazardsState(repo)
                        else
                          ...displayedHazards.map(
                            (hazard) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _buildHazardCard(hazard),
                            ),
                          ),

                        const SizedBox(height: 110),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPillChip(String key, String label) {
    final isSelected = _selectedCategory == key;
    return GestureDetector(
      onTap: () {
        setState(() => _selectedCategory = key);
        HapticFeedback.selectionClick();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.obsidianBlack : AppTheme.chipBackground,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppTheme.obsidianBlack : AppTheme.chipBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : AppTheme.textPrimary,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildApproachingHazardBanner(MapHazardItem hazard) {
    final loc = LocaleService.instance;
    final severityColor = AppTheme.getSeverityColor(hazard.severity);
    final distText = hazard.distanceMeters < 1000
        ? (loc.isBangla
            ? '${loc.toBengaliDigits(hazard.distanceMeters.round())} মিটার সামনে'
            : '${hazard.distanceMeters.round()}m ahead')
        : (loc.isBangla
            ? '${loc.toBengaliDigits((hazard.distanceMeters / 1000).toStringAsFixed(1))} কিমি সামনে'
            : '${(hazard.distanceMeters / 1000).toStringAsFixed(1)}km ahead');

    return GestureDetector(
      onTap: () => _showHazardDetailDialog(hazard),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: severityColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: severityColor.withValues(alpha: 0.55),
            width: 1.4,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: severityColor.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.warning_amber_rounded,
                size: 19,
                color: severityColor,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    loc.isBangla
                        ? 'সতর্কতা: ${loc.translateDamageType(hazard.damageType)}'
                        : 'Hazard Ahead: ${loc.translateDamageType(hazard.damageType)}',
                    style: TextStyle(
                      color: severityColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '$distText • ${loc.translateSeverity(hazard.severity)}',
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 17, color: AppTheme.textMuted),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              onPressed: () => setState(() => _dismissedBannerHazardId = hazard.id),
            ),
          ],
        ),
      ),
    );
  }

  /// Clickable live map preview card embedding FlutterMap with Dark Matrix tiles
  Widget _buildMapPreviewCard(
    ReportRepository repo,
    List<MapHazardItem> mapHazards,
    int userCaptureCount,
  ) {
    final displayCenter = _userLocation;
    final hasCompass = CompassService.instance.hasCompassSensor;
    final inRadiusHazards = repo.getAlertsNearLocation(
      displayCenter,
      headingDegrees: hasCompass ? _currentCompassHeading : null,
      forwardOnly: hasCompass,
      items: mapHazards,
    );
    final hasHazardInRadius = inRadiusHazards.isNotEmpty;
    final alertColor = hasHazardInRadius
        ? AppTheme.getSeverityColor(inRadiusHazards.first.severity)
        : AppTheme.jellyPurpleColor;

    return GestureDetector(
      onTap: () => _openFullScreenMap(focusLocation: displayCenter),
      child: Container(
        height: 250,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(25),
          border: Border.all(
            color: const Color.fromARGB(255, 135, 137, 141),
            width: 1.2,
          ),
          boxShadow: AppTheme.cardShadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            children: [
              // Map preview centered on location
              IgnorePointer(
                child: FlutterMap(
                  key: const ValueKey('map_preview_key'),
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: displayCenter,
                    initialZoom: 15.5,
                    backgroundColor: const Color(0xFF0F172A),
                    onMapReady: () {
                      try {
                        _mapController.move(displayCenter, 15.5);
                      } catch (_) {}
                    },
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.none,
                    ),
                  ),
                  children: [
                    TileLayer(
                      key: const ValueKey('home_tile_layer'),
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'amar_path_road_hazard_detection',
                      maxZoom: 19,
                      tileProvider: _tileProvider,
                      evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
                      reset: _tileResetController.stream,
                      errorTileCallback: (_, _, _) => _scheduleTileRetry(),
                      tileBuilder: (context, tileWidget, tile) {
                        return ColorFiltered(
                          colorFilter: _darkMapColorFilter,
                          child: tileWidget,
                        );
                      },
                    ),
                    CircleLayer<Object>(
                      circles: repo.radarActive
                          ? <CircleMarker<Object>>[
                              // Outer glowing radar pulse boundary
                              CircleMarker(
                                point: displayCenter,
                                radius: repo.alertRadius * 1.02,
                                useRadiusInMeter: true,
                                color: Colors.transparent,
                                borderColor: alertColor.withValues(alpha: 0.35),
                                borderStrokeWidth: 1.2,
                              ),
                              // Primary radar radius boundary
                              CircleMarker(
                                point: displayCenter,
                                radius: repo.alertRadius,
                                useRadiusInMeter: true,
                                color: alertColor.withValues(
                                  alpha: hasHazardInRadius ? 0.20 : 0.14,
                                ),
                                borderColor: alertColor.withValues(alpha: 0.90),
                                borderStrokeWidth: hasHazardInRadius ? 3.0 : 2.4,
                              ),
                            ]
                          : const <CircleMarker<Object>>[],
                    ),
                    MarkerLayer(
                      markers: [
                        // Current User Marker (Rotates with phone compass direction)
                        Marker(
                          point: displayCenter,
                          width: 50,
                          height: 50,
                          child: AnimatedBuilder(
                            animation: _pulseAnimation,
                            builder: (context, _) {
                              final angleRad =
                                  (_currentCompassHeading - 90.0) *
                                  (math.pi / 180.0);
                              return Stack(
                                alignment: Alignment.center,
                                children: [
                                  // Directional vision beam radiating in phone's direction
                                  CustomPaint(
                                    size: const Size(50, 50),
                                    painter: HeadingConePainter(
                                      color: Colors.blueAccent,
                                      angleRadians: angleRad,
                                    ),
                                  ),
                                  Container(
                                    width: 44 * _pulseAnimation.value,
                                    height: 44 * _pulseAnimation.value,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.blue.withValues(
                                        alpha: 0.15,
                                      ),
                                      border: Border.all(
                                        color: Colors.blue.withValues(
                                          alpha: 0.4,
                                        ),
                                        width: 1.2,
                                      ),
                                    ),
                                  ),
                                  // Blue center dot with rotating directional arrow
                                  Transform.rotate(
                                    angle: angleRad + (math.pi / 2.0),
                                    child: Container(
                                      width: 16,
                                      height: 16,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.blueAccent,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 2.0,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.blue.withValues(
                                              alpha: 0.6,
                                            ),
                                            blurRadius: 8,
                                            spreadRadius: 2,
                                          ),
                                        ],
                                      ),
                                      child: const Center(
                                        child: Icon(
                                          Icons.navigation,
                                          size: 8.5,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        // Real Hazard & Detection Pins (Perpendicular pin with ground disc)
                        ...mapHazards.map((hazard) {
                          final severityColor = hazard.isResolved
                              ? AppTheme.severityLow
                              : AppTheme.getSeverityColor(hazard.severity);
                          return Marker(
                            point: LatLng(hazard.latitude, hazard.longitude),
                            width: 36,
                            height: 36,
                            alignment: Alignment.topCenter,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Icon(
                                      Icons.location_on_rounded,
                                      size: 24,
                                      color: Colors.black.withValues(
                                        alpha: 0.6,
                                      ),
                                    ),
                                    Icon(
                                      Icons.location_on_rounded,
                                      size: 22,
                                      color: severityColor,
                                    ),
                                    if (hazard.isUserCapture)
                                      Positioned(
                                        top: 8,
                                        child: Container(
                                          width: 4.5,
                                          height: 4.5,
                                          decoration: const BoxDecoration(
                                            color: Colors.white,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                Transform.translate(
                                  offset: const Offset(0, -5),
                                  child: Container(
                                    width: 12,
                                    height: 4.5,
                                    decoration: BoxDecoration(
                                      color: severityColor.withValues(
                                        alpha: 0.35,
                                      ),
                                      borderRadius: const BorderRadius.all(
                                        Radius.elliptical(12, 4.5),
                                      ),
                                      border: Border.all(
                                        color: severityColor.withValues(
                                          alpha: 0.85,
                                        ),
                                        width: 1.1,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.45,
                                          ),
                                          blurRadius: 4,
                                          offset: const Offset(0, 1),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ],
                ),
              ),

              // Radius and Live Compass badge on map
              Positioned(
                bottom: 10,
                left: 10,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.borderMedium),
                        boxShadow: AppTheme.cardShadow,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.track_changes,
                            size: 12,
                            color: repo.radarActive
                                ? (hasHazardInRadius
                                      ? alertColor
                                      : AppTheme.jellyPurpleColor)
                                : AppTheme.textMuted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            repo.radarActive
                                ? (hasHazardInRadius
                                      ? (LocaleService.instance.isBangla
                                          ? '${LocaleService.instance.toBengaliDigits(repo.alertRadius.toInt())}মি-এ ${LocaleService.instance.toBengaliDigits(inRadiusHazards.length)}টি'
                                          : '${inRadiusHazards.length} in ${repo.alertRadius.toInt()}m')
                                      : (LocaleService.instance.isBangla
                                          ? 'রাডার: ${LocaleService.instance.toBengaliDigits(repo.alertRadius.toInt())}মি'
                                          : 'Radar: ${repo.alertRadius.toInt()}m'))
                                : (LocaleService.instance.isBangla
                                    ? 'রাডার: বন্ধ'
                                    : 'Radar: OFF'),
                            style: TextStyle(
                              color: repo.radarActive
                                  ? (hasHazardInRadius
                                        ? alertColor
                                        : AppTheme.textPrimary)
                                  : AppTheme.textMuted,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.borderMedium),
                        boxShadow: AppTheme.cardShadow,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.navigation_rounded,
                            size: 11,
                            color: Colors.blueAccent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${_currentCompassHeading.toInt()}° ${CompassService.getHeadingCardinal(_currentCompassHeading)}',
                            style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Top right Full Screen CTA banner
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.obsidianBlack,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: AppTheme.cardShadow,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.open_in_full_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        LocaleService.instance.isBangla
                            ? 'পূর্ণ মানচিত্র'
                            : 'Full Map',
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
      ),
    );
  }

  Widget _buildHazardCard(MapHazardItem hazard) {
    final severityColor = AppTheme.getSeverityColor(hazard.severity);
    final hasImage =
        hazard.imagePath != null && hazard.imagePath!.isNotEmpty;
    final timeStr = _formatTimeAgo(hazard.timestamp);

    return GestureDetector(
      onTap: () => _showHazardDetailDialog(hazard),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: hazard.isUserCapture
                ? AppTheme.obsidianBlack.withValues(alpha: 0.25)
                : AppTheme.borderLight,
            width: hazard.isUserCapture ? 1.5 : 1.2,
          ),
          boxShadow: AppTheme.cardShadow,
        ),
        child: Row(
          children: [
            // Left: 3D Frosted Jelly Squircle Badge or User Capture Thumbnail
            if (hasImage)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  children: [
                    ReportImage(
                      imagePath: hazard.imagePath,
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
                hazard.damageType,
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
                          hazard.title.isNotEmpty
                              ? LocaleService.instance.translateDamageType(
                                  hazard.title,
                                )
                              : LocaleService.instance.translateDamageType(
                                  hazard.damageType,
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
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          timeStr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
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
                      Flexible(
                        child: Text(
                          LocaleService.instance.translateSeverity(
                            hazard.severity,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: severityColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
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
                      Flexible(
                        child: Text(
                          LocaleService.instance.formatDistance(
                            hazard.distanceMeters,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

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

  Widget _buildEmptyHazardsState(ReportRepository repo) {
    final isBn = LocaleService.instance.isBangla;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 20, vertical: isBn ? 26 : 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.borderMedium, width: 1.2),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            size: isBn ? 42 : 38,
            color: AppTheme.severityLow.withValues(alpha: 0.85),
          ),
          const SizedBox(height: 12),
          Text(
            isBn ? 'রাস্তা সম্পূর্ণ ঝুঁকিমুক্ত' : 'Road Clear in Radius',
            style: isBn
                ? GoogleFonts.tiroBangla(
                    color: AppTheme.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  )
                : const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              isBn
                  ? '${LocaleService.instance.toBengaliDigits(repo.alertRadius.toInt())} মিটারের মধ্যে কোনো সক্রিয় ঝুঁকি নেই। স্ক্যান করতে রেডিয়াস বাড়ান অথবা ক্যামেরা ব্যবহার করুন।'
                  : 'No active hazards within ${repo.alertRadius.toInt()}m. Expand radius or take a camera capture to scan the road.',
              textAlign: TextAlign.center,
              style: isBn
                  ? GoogleFonts.tiroBangla(
                      color: AppTheme.textSecondary,
                      fontSize: 13.5,
                      height: 1.5,
                    )
                  : const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                      height: 1.4,
                    ),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.zoom_out_map_rounded, size: 15),
                label: Text(
                  isBn
                      ? '${LocaleService.instance.toBengaliDigits(500)} মিটারে বাড়ান'
                      : 'Expand to 500m',
                  style: isBn
                      ? GoogleFonts.tiroBangla(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        )
                      : const TextStyle(fontSize: 12),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.obsidianBlack,
                  side: const BorderSide(color: AppTheme.borderMedium),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                onPressed: () => repo.setAlertRadius(500),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.map_outlined, size: 15),
                label: Text(
                  isBn ? 'মানচিত্রে দেখুন' : 'Open Map',
                  style: isBn
                      ? GoogleFonts.tiroBangla(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        )
                      : const TextStyle(fontSize: 12),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.obsidianBlack,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                onPressed: () => _openFullScreenMap(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showHazardDetailDialog(MapHazardItem hazard) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) =>
            HazardDetailScreen(report: hazard.sourceReport, hazardItem: hazard),
      ),
    );
  }
}
