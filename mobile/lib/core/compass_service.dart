import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'auth_service.dart';

/// Centralized service managing phone hardware compass sensor events,
/// adaptive low-pass smoothing, deadband filtering, and GPS course heading fallback.
class CompassService extends ChangeNotifier {
  static final CompassService instance = CompassService._internal();
  CompassService._internal() {
    AuthService.instance.registerSignOutHook(() async => stop());
  }

  StreamSubscription<CompassEvent>? _compassSub;
  final StreamController<double> _headingStreamController =
      StreamController<double>.broadcast();

  double _currentHeading = 0.0;
  bool _hasInitialReading = false;
  bool _hasCompassSensor = false;
  DateTime? _lastHardwareCompassAt;
  bool _isListening = false;

  /// Smoothed real-time heading angle in degrees (0.0 .. 359.9)
  double get currentHeading => _currentHeading;

  /// Whether a physical magnetometer compass sensor is detected on device
  bool get hasCompassSensor => _hasCompassSensor;

  /// Broadcast stream of smoothed heading updates
  Stream<double> get headingStream => _headingStreamController.stream;

  /// Cardinal heading abbreviation (e.g. 'N', 'NE', 'E', 'SE', 'S', etc.)
  String get cardinalDirection => getHeadingCardinal(_currentHeading);

  /// Calculate cardinal direction abbreviation from degrees
  static String getHeadingCardinal(double deg) {
    const directions = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final index = ((deg + 22.5) % 360 / 45).floor();
    return directions[index % 8];
  }

  /// Start listening to device compass sensor events
  void start() {
    if (_isListening) return;

    try {
      final stream = FlutterCompass.events;
      if (stream == null) return;
      _compassSub = stream.listen(
        (event) {
          final heading = event.heading;
          if (heading != null && heading.isFinite) {
            _lastHardwareCompassAt = DateTime.now();
            _hasCompassSensor = true;
            _onCompassUpdate(heading);
          }
        },
        onError: (err) {
          debugPrint('CompassService sensor error: $err');
        },
        cancelOnError: false,
      );
      _isListening = true;
    } catch (e) {
      _isListening = false;
      debugPrint('CompassService initialization error: $e');
    }
  }

  /// Stop listening to device compass sensor
  void stop() {
    _compassSub?.cancel();
    _compassSub = null;
    _isListening = false;
  }

  /// Process raw sensor reading with initial snap, adaptive deadband, and low-pass filter.
  void _onCompassUpdate(double rawHeading) {
    final normalized = (rawHeading % 360.0 + 360.0) % 360.0;

    if (!_hasInitialReading) {
      _hasInitialReading = true;
      _currentHeading = normalized;
      if (!_headingStreamController.isClosed) {
        _headingStreamController.add(_currentHeading);
      }
      notifyListeners();
      return;
    }

    // Calculate shortest angular difference between reading and current smoothed heading
    final diff = _calcShortestAngleDiff(normalized, _currentHeading);
    final absDiff = diff.abs();

    // Deadband threshold: filter out micro-sensor noise below 0.4° to prevent jitter when holding still
    if (absDiff < 0.4) return;

    // Adaptive low-pass filter: fast response when turning, silky smooth when steady
    final factor = absDiff > 25.0 ? 0.60 : (absDiff > 10.0 ? 0.35 : 0.22);
    _currentHeading = (_currentHeading + diff * factor) % 360.0;
    if (_currentHeading < 0) _currentHeading += 360.0;

    if (!_headingStreamController.isClosed) {
      _headingStreamController.add(_currentHeading);
    }
    notifyListeners();
  }

  /// Use GPS course heading as complementary source if hardware compass is unavailable or stale.
  void updateFromGpsCourse(double gpsHeading, double speedMps) {
    final hardwareFresh = _lastHardwareCompassAt != null &&
        DateTime.now().difference(_lastHardwareCompassAt!) <
            const Duration(seconds: 5);
    if (!hardwareFresh && gpsHeading.isFinite && gpsHeading >= 0 && speedMps > 0.5) {
      _hasCompassSensor = false;
      _onCompassUpdate(gpsHeading);
    }
  }

  /// Shortest angle difference in range [-180, 180]
  static double shortestAngleDiff(double target, double current) {
    double diff = (target - current + 180.0) % 360.0 - 180.0;
    return diff < -180.0 ? diff + 360.0 : diff;
  }

  /// Initial geodesic compass bearing in degrees [0, 360) from point 1 to point 2.
  static double bearingBetween(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double toRad = math.pi / 180.0;
    const double toDeg = 180.0 / math.pi;
    final phi1 = lat1 * toRad;
    final phi2 = lat2 * toRad;
    final dLon = (lon2 - lon1) * toRad;

    final y = math.sin(dLon) * math.cos(phi2);
    final x = math.cos(phi1) * math.sin(phi2) -
        math.sin(phi1) * math.cos(phi2) * math.cos(dLon);
    final brng = math.atan2(y, x) * toDeg;
    return (brng % 360.0 + 360.0) % 360.0;
  }

  /// Returns true if target coordinate lies within +/- [halfConeDeg] of [headingDeg].
  static bool isAheadInCone({
    required double userLat,
    required double userLng,
    required double targetLat,
    required double targetLng,
    required double headingDeg,
    double halfConeDeg = 65.0,
  }) {
    final bearing = bearingBetween(userLat, userLng, targetLat, targetLng);
    return shortestAngleDiff(bearing, headingDeg).abs() <= halfConeDeg;
  }

  /// Shortest angle difference in range [-180, 180]
  double _calcShortestAngleDiff(double target, double current) =>
      shortestAngleDiff(target, current);

  @override
  void dispose() {
    // Singleton keeps stream controller open so listeners across tab re-mounts still work
    stop();
    super.dispose();
  }
}
