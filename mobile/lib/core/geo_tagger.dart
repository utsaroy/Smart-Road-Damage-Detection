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
    // 0. Guard coordinates physically outside Bangladesh boundaries
    if (lat < 20.5 || lat > 26.7 || lng < 88.0 || lng > 92.7) {
      return const GeoRegionInfo(
        division: 'Outside Bangladesh',
        district: 'Unknown',
        upazilla: 'Unknown',
      );
    }

    // 1. Check Comilla first (strictly inside 23.25..23.75, 90.80..91.35) so Chittagong division box doesn't swallow it
    if (lat >= 23.25 && lat <= 23.75 && lng >= 90.80 && lng <= 91.35) {
      return const GeoRegionInfo(
        division: 'Chittagong',
        district: 'Comilla',
        upazilla: 'Comilla Adarsha Sadar',
      );
    }

    // 2. Check Sylhet Division before Chittagong (strictly >= 24.05 north)
    if (lat >= 24.05 && lat <= 25.25 && lng >= 91.05 && lng <= 92.60) {
      return const GeoRegionInfo(
        division: 'Sylhet',
        district: 'Sylhet',
        upazilla: 'Sylhet Sadar',
      );
    }

    // 3. Check Chittagong Division (east of Comilla/Noakhali or south of 23.25)
    if (lat >= 20.60 && lat <= 24.05 && lng >= 91.10 && lng <= 92.70) {
      if (lat <= 21.80) {
        return const GeoRegionInfo(
          division: 'Chittagong',
          district: "Cox's Bazar",
          upazilla: "Cox's Bazar Sadar",
        );
      } else if (lat >= 22.25 && lat <= 22.50 && lng >= 91.75 && lng <= 92.00) {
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

    // 4. Check Rangpur Division (strictly > 25.20 north)
    if (lat > 25.20 && lat <= 26.65 && lng >= 88.20 && lng <= 89.85) {
      return const GeoRegionInfo(
        division: 'Rangpur',
        district: 'Rangpur',
        upazilla: 'Rangpur Sadar',
      );
    }

    // 5. Check Rajshahi Division
    if (lat >= 24.00 && lat <= 25.20 && lng >= 88.00 && lng <= 89.80) {
      if (lng >= 89.20) {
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

    // 6. Check Mymensingh Division
    if (lat >= 24.50 && lat <= 25.30 && lng > 89.80 && lng <= 91.05) {
      return const GeoRegionInfo(
        division: 'Mymensingh',
        district: 'Mymensingh',
        upazilla: 'Mymensingh Sadar',
      );
    }

    // 7. Check Khulna Division
    if (lat >= 21.60 && lat <= 24.10 && lng >= 88.50 && lng <= 89.90) {
      if (lat >= 23.00) {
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

    // 8. Check Barisal Division
    if (lat >= 21.80 && lat <= 23.10 && lng > 89.90 && lng <= 90.90) {
      return const GeoRegionInfo(
        division: 'Barisal',
        district: 'Barisal',
        upazilla: 'Barisal Sadar',
      );
    }

    // 9. Dhaka Division (Bounded District & Capital Metropolitan regions)
    if (lat >= 24.15 && lat <= 24.50 && lng >= 89.80 && lng <= 90.20) {
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Tangail',
        upazilla: 'Tangail Sadar',
      );
    }
    if (lat >= 23.90 && lat <= 24.50 && lng > 90.20 && lng <= 90.65) {
      if (lat >= 24.10) {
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
    }
    if (lat >= 23.50 && lat <= 23.72 && lng >= 90.42 && lng <= 90.65) {
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Narayanganj',
        upazilla: 'Narayanganj Sadar',
      );
    }
    if (lat >= 23.82 && lat <= 23.95 && lng >= 90.20 && lng <= 90.34) {
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Dhaka',
        upazilla: 'Savar',
      );
    }
    if (lat >= 23.65 && lat <= 23.95 && lng >= 90.30 && lng <= 90.52) {
      if (lat >= 23.85) {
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

    return const GeoRegionInfo(
      division: 'Dhaka',
      district: 'Dhaka Region',
      upazilla: 'District Highway',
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

