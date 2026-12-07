import 'dart:convert';
import 'package:http/http.dart' as http;

/// Geospatial administrative resolver for Bangladesh.
/// Provides offline reverse-geocoding of GPS coordinates into
/// 3-tier administrative hierarchy: Division, District, and Upazilla,
/// plus optional online OSM road-name enrichment.
class GeoRegionInfo {
  final String division;
  final String district;
  final String upazilla;
  final String? roadName;

  const GeoRegionInfo({
    required this.division,
    required this.district,
    required this.upazilla,
    this.roadName,
  });

  @override
  String toString() =>
      roadName != null && roadName!.isNotEmpty
          ? '$roadName, $upazilla, $district'
          : '$upazilla, $district, $division';
}

class GeoTagger {
  GeoTagger._();

  /// Resolve administrative division, district, and upazilla for given coordinates.
  /// Works completely offline with zero network latency.
  static GeoRegionInfo resolve(double lat, double lng) {
    // 1. Check Chittagong Division
    if (lat >= 20.6 && lat <= 24.2 && lng >= 91.0 && lng <= 92.7) {
      if (lat <= 21.8) {
        return const GeoRegionInfo(
          division: 'Chittagong',
          district: "Cox's Bazar",
          upazilla: "Cox's Bazar Sadar",
        );
      } else if (lat >= 22.2 && lat <= 22.5 && lng >= 91.7 && lng <= 92.0) {
        return const GeoRegionInfo(
          division: 'Chittagong',
          district: 'Chittagong',
          upazilla: 'Panchlaish',
        );
      }
      return const GeoRegionInfo(
        division: 'Chittagong',
        district: 'Chittagong',
        upazilla: 'Kotwali',
      );
    }

    // 2. Check Sylhet Division
    if (lat >= 23.9 && lat <= 25.2 && lng >= 91.2 && lng <= 92.6) {
      return const GeoRegionInfo(
        division: 'Sylhet',
        district: 'Sylhet',
        upazilla: 'Sylhet Sadar',
      );
    }

    // 3. Check Rajshahi Division
    if (lat >= 24.0 && lat <= 25.2 && lng >= 88.0 && lng <= 89.8) {
      if (lng >= 89.2) {
        return const GeoRegionInfo(
          division: 'Rajshahi',
          district: 'Bogra',
          upazilla: 'Bogra Sadar',
        );
      }
      return const GeoRegionInfo(
        division: 'Rajshahi',
        district: 'Rajshahi',
        upazilla: 'Boalia',
      );
    }

    // 4. Check Rangpur Division
    if (lat >= 25.2 && lat <= 26.6 && lng >= 88.2 && lng <= 89.8) {
      return const GeoRegionInfo(
        division: 'Rangpur',
        district: 'Rangpur',
        upazilla: 'Rangpur Sadar',
      );
    }

    // 5. Check Khulna Division
    if (lat >= 21.6 && lat <= 24.1 && lng >= 88.5 && lng <= 89.9) {
      if (lat >= 23.0) {
        return const GeoRegionInfo(
          division: 'Khulna',
          district: 'Jessore',
          upazilla: 'Kotwali',
        );
      }
      return const GeoRegionInfo(
        division: 'Khulna',
        district: 'Khulna',
        upazilla: 'Khalishpur',
      );
    }

    // 6. Check Barisal Division
    if (lat >= 21.8 && lat <= 23.1 && lng >= 89.9 && lng <= 90.9) {
      return const GeoRegionInfo(
        division: 'Barisal',
        district: 'Barisal',
        upazilla: 'Barisal Sadar',
      );
    }

    // 7. Check Mymensingh Division
    if (lat >= 24.5 && lat <= 25.3 && lng >= 89.8 && lng <= 91.0) {
      return const GeoRegionInfo(
        division: 'Mymensingh',
        district: 'Mymensingh',
        upazilla: 'Mymensingh Sadar',
      );
    }

    // 8. Dhaka Division (Capital Metropolitan Area & neighboring districts)
    if (lat >= 23.35 && lat <= 23.58 && lng >= 90.65 && lng <= 91.35) {
      return const GeoRegionInfo(
        division: 'Chittagong',
        district: 'Comilla',
        upazilla: 'Comilla Adarsha Sadar',
      );
    }
    if (lat >= 24.15 && lat <= 24.45 && lng >= 89.80 && lng <= 90.15) {
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Tangail',
        upazilla: 'Tangail Sadar',
      );
    }
    if (lat >= 23.9 && lat <= 24.5 && lng >= 90.2 && lng <= 90.6) {
      if (lat >= 24.1) {
        return const GeoRegionInfo(
          division: 'Dhaka',
          district: 'Gazipur',
          upazilla: 'Sreepur',
        );
      }
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Gazipur',
        upazilla: 'Gazipur Sadar',
      );
    } else if (lat >= 23.5 && lat <= 23.7 && lng >= 90.4 && lng <= 90.6) {
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Narayanganj',
        upazilla: 'Narayanganj Sadar',
      );
    } else if (lat >= 23.82 && lat <= 23.93 && lng >= 90.20 && lng <= 90.34) {
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Dhaka',
        upazilla: 'Savar',
      );
    } else if (lat >= 23.85) {
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Dhaka',
        upazilla: 'Uttara',
      );
    } else if (lat >= 23.78 && lng >= 90.39) {
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Dhaka',
        upazilla: 'Gulshan',
      );
    } else if (lat >= 23.78) {
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Dhaka',
        upazilla: 'Mirpur',
      );
    } else if (lat >= 23.70 && lng >= 90.39) {
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Dhaka',
        upazilla: 'Motijheel',
      );
    } else if (lng <= 90.365) {
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Dhaka',
        upazilla: 'Mohammadpur',
      );
    }

    return const GeoRegionInfo(
      division: 'Dhaka',
      district: 'Dhaka',
      upazilla: 'Dhanmondi',
    );
  }

  /// Resolves administrative hierarchy offline first, then attempts fast online
  /// OpenStreetMap Nominatim lookup (max 1.8s) to enrich `roadName` and locality.
  static Future<GeoRegionInfo> resolveWithRoadName(
    double lat,
    double lng,
  ) async {
    final base = resolve(lat, lng);
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=$lat&lon=$lng&zoom=17&addressdetails=1',
      );
      final resp = await http.get(
        uri,
        headers: {'User-Agent': 'SorokSurokkha-SmartRoadHazard/1.0'},
      ).timeout(const Duration(milliseconds: 1800));

      if (resp.statusCode != 200) return base;
      final json = jsonDecode(resp.body);
      if (json is! Map) return base;

      final addr = json['address'];
      if (addr is! Map) return base;

      final road = (addr['road'] ??
              addr['pedestrian'] ??
              addr['neighbourhood'] ??
              addr['suburb'])
          ?.toString()
          .trim();

      if (road == null || road.isEmpty) return base;
      return GeoRegionInfo(
        division: base.division,
        district: base.district,
        upazilla: base.upazilla,
        roadName: road,
      );
    } catch (_) {
      return base;
    }
  }
}

