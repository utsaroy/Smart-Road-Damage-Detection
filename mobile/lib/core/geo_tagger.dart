/// Geospatial administrative resolver for Bangladesh.
/// Provides offline reverse-geocoding of GPS coordinates into
/// 3-tier administrative hierarchy: Division, District, and Upazilla.
class GeoRegionInfo {
  final String division;
  final String district;
  final String upazilla;

  const GeoRegionInfo({
    required this.division,
    required this.district,
    required this.upazilla,
  });

  @override
  String toString() => '$upazilla, $district, $division';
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

    // 8. Default to Dhaka Division (Capital Metropolitan Area & Upazillas)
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
    } else if (lat >= 23.85) {
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Dhaka',
        upazilla: 'Uttara',
      );
    } else if (lat >= 23.78) {
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Dhaka',
        upazilla: 'Gulshan',
      );
    } else if (lng <= 90.37) {
      return const GeoRegionInfo(
        division: 'Dhaka',
        district: 'Dhaka',
        upazilla: 'Mirpur',
      );
    }

    return const GeoRegionInfo(
      division: 'Dhaka',
      district: 'Dhaka',
      upazilla: 'Dhanmondi',
    );
  }
}

