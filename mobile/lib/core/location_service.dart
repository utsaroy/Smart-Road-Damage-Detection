import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'database_service.dart';

/// Service managing device GPS location and coordinate distance calculations.
class LocationService {
  static final LocationService instance = LocationService._internal();
  LocationService._internal();

  /// Default focal coordinate (Fallback only if no GPS fix and no cached location exist)
  static const LatLng defaultLocation = LatLng(23.8103, 90.4125);

  LatLng _lastKnownLocation = defaultLocation;
  LatLng get lastKnownLocation => _lastKnownLocation;
  bool _hasRealGpsFix = false;
  bool get hasRealGpsFix => _hasRealGpsFix;

  /// Restores last persisted GPS coordinates from SQLite for initial map centering.
  /// Leaves [_hasRealGpsFix] false until a live GPS fix or permitted OS fix is obtained.
  Future<void> init() async {
    try {
      final settings = await DatabaseService.instance.getAllSettings();
      if (settings.containsKey('last_latitude') && settings.containsKey('last_longitude')) {
        final lat = double.tryParse(settings['last_latitude']!);
        final lng = double.tryParse(settings['last_longitude']!);
        if (lat != null && lng != null) {
          _lastKnownLocation = LatLng(lat, lng);
        }
      }

      // Only query OS cached position when location permission is already granted
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        final osPos = await Geolocator.getLastKnownPosition();
        if (osPos != null) {
          _lastKnownLocation = LatLng(osPos.latitude, osPos.longitude);
          _hasRealGpsFix = true;
          _persistLocation(_lastKnownLocation);
        }
      }
    } catch (_) {}
  }

  void _persistLocation(LatLng loc) {
    DatabaseService.instance.saveSetting('last_latitude', loc.latitude.toString());
    DatabaseService.instance.saveSetting('last_longitude', loc.longitude.toString());
  }

  /// Fetch current GPS position with permission negotiation and fast fallback
  Future<LatLng> getCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return _lastKnownLocation;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return _lastKnownLocation;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return _lastKnownLocation;
      }

      // Check last known location first for instantaneous resolution
      final lastPos = await Geolocator.getLastKnownPosition();
      if (lastPos != null) {
        _lastKnownLocation = LatLng(lastPos.latitude, lastPos.longitude);
        _hasRealGpsFix = true;
        _persistLocation(_lastKnownLocation);
      }

      // Try high-accuracy GPS fix first
      try {
        final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 4),
          ),
        );
        _lastKnownLocation = LatLng(position.latitude, position.longitude);
        _hasRealGpsFix = true;
        _persistLocation(_lastKnownLocation);
        return _lastKnownLocation;
      } catch (_) {
        // High accuracy timed out (common indoors or emulator); fallback to medium/balanced
        try {
          final position = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 4),
            ),
          );
          _lastKnownLocation = LatLng(position.latitude, position.longitude);
          _hasRealGpsFix = true;
          _persistLocation(_lastKnownLocation);
          return _lastKnownLocation;
        } catch (_) {
          return _lastKnownLocation;
        }
      }
    } catch (_) {
      try {
        final lastPos = await Geolocator.getLastKnownPosition();
        if (lastPos != null) {
          _lastKnownLocation = LatLng(lastPos.latitude, lastPos.longitude);
          _hasRealGpsFix = true;
          _persistLocation(_lastKnownLocation);
        }
      } catch (_) {}
      return _lastKnownLocation;
    }
  }

  /// Calculates geodesic distance between two points in meters
  double distanceBetween(
    double startLat,
    double startLng,
    double endLat,
    double endLng,
  ) {
    return Geolocator.distanceBetween(startLat, startLng, endLat, endLng);
  }

  /// Stream for live movement tracking, returning null if services/permissions are unavailable.
  Future<Stream<Position>?> getPermittedPositionStream() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return null;
      final perm = await Geolocator.checkPermission();
      if (perm != LocationPermission.whileInUse &&
          perm != LocationPermission.always) {
        return null;
      }
      return Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 2,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// Synchronous stream wrapper retained for existing callers.
  Stream<Position>? getPositionStream() {
    try {
      return Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 2,
        ),
      );
    } catch (_) {
      return null;
    }
  }
}
