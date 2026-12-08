import 'package:flutter/foundation.dart';
import 'database_service.dart';

/// Language localization service for English and Bangla.
/// Provides reactive state management, persistent storage in SQLite,
/// and helper methods for translating damage types, severities, numbers, and UI labels.
class LocaleService extends ChangeNotifier {
  static final LocaleService instance = LocaleService._internal();
  LocaleService._internal();

  static const String settingKey = 'app_locale';
  static const String localeEn = 'en';
  static const String localeBn = 'bn';

  String _currentLocale = localeEn;
  bool _isInitialized = false;

  String get currentLocale => _currentLocale;
  bool get isBangla => _currentLocale == localeBn;
  bool get isInitialized => _isInitialized;

  /// App name based on active locale
  String get appName => isBangla ? 'সড়ক সুরক্ষা' : 'Sorok Surokkha';

  /// Initialize and load saved language preference from SQLite
  Future<void> init() async {
    if (_isInitialized) return;
    try {
      final savedLocale = await DatabaseService.instance.getSetting(settingKey);
      if (savedLocale != null && (savedLocale == localeBn || savedLocale == localeEn)) {
        _currentLocale = savedLocale;
      }
    } catch (e) {
      debugPrint('[LocaleService] Init error loading locale: $e');
    }
    _isInitialized = true;
    notifyListeners();
  }

  /// Toggle between English and Bangla
  Future<void> toggleLanguage() async {
    final next = _currentLocale == localeEn ? localeBn : localeEn;
    await setLocale(next);
  }

  /// Set explicit language code ('en' or 'bn')
  Future<void> setLocale(String langCode) async {
    if (langCode != localeEn && langCode != localeBn) return;
    if (_currentLocale == langCode) return;

    _currentLocale = langCode;
    notifyListeners();

    try {
      await DatabaseService.instance.saveSetting(settingKey, langCode);
    } catch (e) {
      debugPrint('[LocaleService] Error saving locale: $e');
    }
  }

  /// Translate key with fallback
  String t(String key) {
    final map = isBangla ? _banglaStrings : _englishStrings;
    return map[key] ?? _englishStrings[key] ?? key;
  }

  /// Convert Western Arabic digits (0-9) to Eastern Nagari / Bengali digits (০-৯)
  String toBengaliDigits(dynamic input) {
    if (input == null) return '';
    final str = input.toString();
    if (!isBangla) return str;

    const enDigits = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    const bnDigits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];

    var result = str;
    for (int i = 0; i < 10; i++) {
      result = result.replaceAll(enDigits[i], bnDigits[i]);
    }
    return result;
  }

  /// Format distance dynamically in English or Bangla
  String formatDistance(double meters) {
    if (!meters.isFinite || meters <= 0) {
      return isBangla ? 'কাছাকাছি' : 'Nearby';
    }
    if (meters < 1000) {
      final rounded = meters.round();
      return isBangla
          ? '${toBengaliDigits(rounded)} মিটার দূরে'
          : '${rounded}m away';
    } else {
      final km = (meters / 1000).toStringAsFixed(1);
      return isBangla
          ? '${toBengaliDigits(km)} কিমি দূরে'
          : '${km}km away';
    }
  }

  /// Formats a DateTime cleanly in English or Bangla
  String formatDate(DateTime dt) {
    final localDt = dt.toLocal();
    final day = isBangla ? toBengaliDigits(localDt.day) : localDt.day.toString();
    final year = isBangla ? toBengaliDigits(localDt.year) : localDt.year.toString();
    const enMonths = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    const bnMonths = [
      'জানু', 'ফেব্রু', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
      'জুলাই', 'আগস্ট', 'সেপ্টে', 'অক্টো', 'নভে', 'ডিসে'
    ];
    final monthStr =
        isBangla ? bnMonths[localDt.month - 1] : enMonths[localDt.month - 1];
    return '$day $monthStr $year';
  }

  /// Localize road damage types
  String translateDamageType(String type) {
    if (!isBangla) return type;
    final lower = type.trim().toLowerCase();

    if (lower.contains('multiple')) {
      return 'একাধিক রাস্তার ক্ষতি';
    }
    if (lower.contains('pothole')) {
      if (lower.contains('cluster')) {
        return 'গর্তের স্তূপ (একাধিক ক্ষতি)';
      }
      return 'রাস্তার গর্ত';
    }
    if (lower.contains('longitudinal')) {
      return lower.contains('cluster')
          ? 'লম্বালম্বি ফাটল (একাধিক)'
          : 'লম্বালম্বি ফাটল';
    }
    if (lower.contains('transverse')) {
      return lower.contains('cluster')
          ? 'আড়াআড়ি ফাটল (একাধিক)'
          : 'আড়াআড়ি ফাটল';
    }
    if (lower.contains('alligator')) {
      return lower.contains('cluster')
          ? 'জালিকাকার ফাটল (একাধিক)'
          : 'জালিকাকার ফাটল';
    }
    if (lower.contains('manhole')) {
      return 'ম্যানহোল ত্রুটি';
    }
    if (lower.contains('rutting')) {
      return 'চাকার দাগে দেবে যাওয়া';
    }
    if (lower.contains('ravelling')) {
      return 'পাথর উঠে যাওয়া';
    }
    if (lower.contains('depression')) {
      return 'রাস্তা দেবে যাওয়া';
    }
    if (lower.contains('crack')) {
      return 'রাস্তার ফাটল';
    }
    if (lower.contains('clear') || lower.contains('no damage')) {
      return 'ঝুঁকিমুক্ত রাস্তা';
    }
    return type;
  }

  /// Localize severity labels
  String translateSeverity(String severity) {
    if (!isBangla) return severity;
    switch (severity.trim().toLowerCase()) {
      case 'critical':
        return 'মারাত্মক';
      case 'high':
        return 'উচ্চ ঝুঁকি';
      case 'medium':
        return 'মাঝারি';
      case 'low':
        return 'সাধারণ';
      default:
        return severity;
    }
  }

  /// Localize report status
  String translateStatus(String status) {
    final s = status.trim().toLowerCase();
    if (!isBangla) {
      switch (s) {
        case 'pending_resolution':
          return 'Pending Repair';
        case 'assigned':
          return 'Crew Assigned';
        case 'under_repair':
          return 'Under Repair';
        case 'repair_submitted':
          return 'Repair Submitted';
        case 'verified_repaired':
          return 'Verified Repaired';
        case 'rework_required':
          return 'Rework Required';
        case 'rejected':
          return 'Rejected';
        default:
          return status.isNotEmpty
              ? '${status[0].toUpperCase()}${status.substring(1)}'
              : status;
      }
    }
    switch (s) {
      case 'pending':
        return 'অপেক্ষমাণ';
      case 'processing':
        return 'প্রক্রিয়াধীন';
      case 'detected':
        return 'সনাক্তকৃত';
      case 'assigned':
        return 'কর্মী নিযুক্ত';
      case 'under_repair':
        return 'মেরামত চলছে';
      case 'repair_submitted':
        return 'মেরামত জমা';
      case 'pending_resolution':
        return 'মেরামত অপেক্ষমাণ';
      case 'verified_repaired':
        return 'যাচাইকৃত সমাধান';
      case 'rework_required':
        return 'পুনঃমেরামত প্রয়োজন';
      case 'resolved':
        return 'সমাধানকৃত';
      case 'rejected':
        return 'বাতিলকৃত';
      default:
        return status;
    }
  }

  // ==================== Dictionaries ====================

  static const Map<String, String> _englishStrings = {
    // App Branding & Navigation
    'app_name': 'Sorok Surokkha',
    'app_name_bangla': 'সড়ক সুরক্ষা',
    'tagline': 'AI-Powered Road Hazard Detection',
    'nav_home': 'Home',
    'nav_saved': 'Saved',
    'nav_captures': 'Captures',
    'nav_scan': 'Scan',
    'nav_profile': 'Profile',

    // Header & Language Toggle
    'switch_to_bangla': 'বাংলা',
    'switch_to_english': 'English',
    'language_switched_bn': 'ভাষা পরিবর্তন করা হয়েছে: বাংলা',
    'language_switched_en': 'Language switched to English',
    'syncing_with_cloud': 'Syncing road hazards with cloud...',
    'sync_complete': 'Cloud sync complete',

    // Home Screen Radar & Map
    'radar_active': 'Live Radar Active',
    'radar_scanning': 'Scanning Road Ahead...',
    'radar_inactive': 'Radar Inactive',
    'scan_radius': 'Scan Radius',
    'nearby_hazards': 'Nearby Hazards',
    'view_all_map': 'View Full Map',
    'no_hazards_in_radius': 'No road hazards detected in your scan radius',
    'all_clear': 'All clear ahead. Safe driving!',
    'search_hazards': 'Search hazards, streets, areas...',
    'quick_scan': 'Quick Scan',
    'filter_all': 'All',
    'filter_pothole': 'Potholes',
    'filter_crack': 'Cracks',
    'filter_critical': 'Critical',
    'distance_away': 'away',
    'severity': 'Severity',
    'confidence': 'Confidence',

    // Captures Screen
    'captures_title': 'Captures',
    'captures_subtitle': 'History of road scans and recorded defects',
    'filter_detected': 'Detected',
    'filter_processing': 'Processing',
    'filter_pending': 'Pending',
    'filter_resolved': 'Resolved',
    'no_captures_found': 'No captures found',
    'no_captures_subtitle': 'Use the camera button below to scan the road for potholes or cracks.',
    'inspect_defect': 'Defect Details',
    'view_on_map': 'View on Map',
    'delete_report': 'Delete Report',
    'location': 'Location',
    'reported_by': 'Reported By',
    'time_recorded': 'Recorded',
    'sync_now': 'Sync Now',

    // Camera Capture Screen
    'camera_hud_ready': 'Ready to Scan',
    'camera_hud_scanning': 'Processing Frame...',
    'camera_hud_analyzing': 'Analyzing road with AI...',
    'aim_camera': 'Aim camera towards road surface',
    'no_damage_detected': 'Scan complete: No road damage detected',
    'damage_detected': 'Damage Detected!',
    'pothole_detected': 'Pothole Detected!',
    'crack_detected': 'Crack Detected!',
    'tap_to_capture': 'Tap to capture & analyze',
    'gallery_pick': 'Gallery',
    'camera_switch': 'Switch Camera',
    'flash_toggle': 'Flash',
    'verification_merged': 'Verification merged into existing hazard (+1)',

    // Full Screen Map
    'full_map_title': 'Hazard Map',
    'map_style_streets': 'Streets',
    'map_style_dark': 'Dark',
    'map_style_satellite': 'Satellite',
    'tap_marker_details': 'Tap marker for defect details',
    'recenter_gps': 'Recenter GPS',
    'view_details': 'View Details',
    'badge_you': 'YOU',
    'badge_community': 'COMMUNITY',
    'in_range': 'In Range!',
    'live_hazard_map': 'Live Hazard Map',
    'my_gps_location': 'My GPS Location',
    'map_style_tooltip': 'Map Style',

    // Community Verification & Voting
    'hazard_already_reported': 'Existing Hazard Nearby',
    'hazard_nearby_sub': 'An identical hazard was already reported nearby.',
    'confirm_hazard_vote': 'Confirm Hazard (+1 Vote)',
    'different_hazard': 'New Distinct Hazard',
    'vote_as_fixed': 'Report as Fixed / Repaired',
    'verified_by_count': 'Community Confirmations',
    'still_here_confirm': 'Still Here (+1)',
    'already_voted_hazard': 'You have already confirmed this hazard',
    'already_voted_resolve': 'You have already voted this repaired',
    'resolve_vote_recorded': 'Resolution vote recorded! Awaiting authority review.',
    'pending_resolution_badge': 'Repair Reported • Awaiting Authority',
    'hazard_details_title': 'Hazard Details',
    'defect_measurements': 'Defect Measurements',
    'estimated_area': 'Estimated Area',
    'estimated_depth': 'Estimated Depth',
    'crack_width': 'Crack Width',
    'community_feedback': 'Citizen Community Feedback',
    'authority_notice': 'Citizen votes help city authorities prioritize repairs. Official defect resolution is conducted by road authorities via the dashboard.',
    'copy_coordinates': 'Copy GPS',
    'coordinates_copied': 'GPS coordinates copied to clipboard',
    'open_in_maps': 'Navigate in Maps',
    'officially_resolved': 'Officially Resolved',
    'active_hazard': 'Active Hazard',
    'reported_by_citizen': 'Reported by Citizen',

    // Profile & Settings
    'profile_title': 'Profile & Settings',
    'language_setting': 'App Language',
    'language_setting_sub': 'Choose between English and বাংলা',
    'detection_settings': 'Detection & Model',
    'sound_alerts': 'Audio & Sound Alerts',
    'vibration_alerts': 'Vibration Alerts',
    'push_notifications': 'Push Notifications',
    'sync_diagnostics': 'Cloud Synchronization',
    'authority_server': 'Authority Server URL',
    'offline_first_banner': 'Offline-first: Data is queued locally and synced when online.',
    'logout': 'Sign Out',

    // Auth Screens (Login & Sign Up)
    'auth_brand_title': 'Sorok Surokkha',
    'auth_subtitle': 'Smart Road Hazard Detection & Authority Sync',
    'email_label': 'Email Address',
    'email_required': 'Please enter your email',
    'email_invalid': 'Enter a valid email',
    'password_label': 'Password',
    'password_min_length': 'Password must be at least 6 characters',
    'sign_in': 'Sign In',
    'no_account_prompt': "Don't have an account? ",
    'sign_up': 'Sign Up',
    'signup_title': 'Create Account',
    'signup_subtitle': 'Join citizen reporters and road authorities in improving road safety.',
    'full_name_label': 'Full Name',
    'name_required': 'Please enter your name',
    'create_account': 'Create Account',
    'signup_success': 'Account created successfully! Welcome to Sorok Surokkha.',
    'auth_err_invalid_credentials': 'Incorrect email or password.',
    'auth_err_email_not_confirmed': 'Please verify your email before signing in.',
    'auth_err_user_exists': 'An account with this email already exists.',
    'auth_err_weak_password': 'Password is too weak. Use at least 6 characters.',
    'auth_err_invalid_email': 'Please enter a valid email address.',
    'auth_err_rate_limit': 'Too many attempts. Please wait a moment and try again.',
    'auth_err_user_banned': 'This account is currently suspended.',
    'auth_err_signup_disabled': 'New sign-ups are currently disabled.',
    'auth_err_network': 'No internet connection. Please check your network.',
    'auth_err_signin_failed': 'Unable to sign in. Please try again.',
    'auth_err_signup_failed': 'Unable to create account. Please try again.',
  };

  static const Map<String, String> _banglaStrings = {
    // App Branding & Navigation
    'app_name': 'সড়ক সুরক্ষা',
    'app_name_bangla': 'সড়ক সুরক্ষা',
    'tagline': 'কৃত্রিম বুদ্ধিমত্তা চালিত সড়ক ঝুঁকি সনাক্তকরণ',
    'nav_home': 'হোম',
    'nav_saved': 'সংরক্ষিত',
    'nav_captures': 'ক্যাপচারসমূহ',
    'nav_scan': 'স্ক্যান',
    'nav_profile': 'প্রোফাইল',

    // Header & Language Toggle
    'switch_to_bangla': 'বাংলা',
    'switch_to_english': 'English',
    'language_switched_bn': 'ভাষা পরিবর্তন করা হয়েছে: বাংলা',
    'language_switched_en': 'Language switched to English',
    'syncing_with_cloud': 'ক্লাউডের সাথে ঝুঁকি সিঙ্ক করা হচ্ছে...',
    'sync_complete': 'ক্লাউড সিঙ্ক সম্পন্ন',

    // Home Screen Radar & Map
    'radar_active': 'লাইভ রাডার সক্রিয়',
    'radar_scanning': 'সামনের রাস্তার ঝুঁকি পর্যবেক্ষণ চলছে...',
    'radar_inactive': 'রাডার নিষ্ক্রিয়',
    'scan_radius': 'স্ক্যান পরিসীমা',
    'nearby_hazards': 'নিকটবর্তী ঝুঁকি',
    'view_all_map': 'পূর্ণাঙ্গ মানচিত্র দেখুন',
    'no_hazards_in_radius': 'আপনার স্ক্যান পরিসীমায় কোনো সড়ক ঝুঁকি পাওয়া যায়নি',
    'all_clear': 'রাস্তা ঝুঁকিমুক্ত। নিরাপদে গাড়ি চালান!',
    'search_hazards': 'ঝুঁকি, রাস্তা বা এলাকা অনুসন্ধান...',
    'quick_scan': 'দ্রুত স্ক্যান',
    'filter_all': 'সকল',
    'filter_pothole': 'গর্ত',
    'filter_crack': 'ফাটল',
    'filter_critical': 'মারাত্মক',
    'distance_away': 'দূরে',
    'severity': 'ঝুঁকির মাত্রা',
    'confidence': 'নিশ্চয়তা',

    // Captures Screen
    'captures_title': 'ক্যাপচারসমূহ',
    'captures_subtitle': 'সংরক্ষিত সড়ক স্ক্যান এবং সনাক্তকৃত ক্ষতির তালিকা',
    'filter_detected': 'সনাক্তকৃত',
    'filter_processing': 'প্রক্রিয়াধীন',
    'filter_pending': 'অপেক্ষমাণ',
    'filter_resolved': 'সমাধানকৃত',
    'no_captures_found': 'কোনো ক্যাপচার পাওয়া যায়নি',
    'no_captures_subtitle': 'নিচের ক্যামেরা বাটনে ট্যাপ করে রাস্তার গর্ত বা ফাটল স্ক্যান করুন।',
    'inspect_defect': 'ক্ষতির বিস্তারিত',
    'view_on_map': 'মানচিত্রে দেখুন',
    'delete_report': 'রিপোর্ট মুছুন',
    'location': 'অবস্থান',
    'reported_by': 'রিপোর্টকারী',
    'time_recorded': 'রেকর্ডের সময়',
    'sync_now': 'এখনই সিঙ্ক করুন',

    // Camera Capture Screen
    'camera_hud_ready': 'স্ক্যান করতে প্রস্তুত',
    'camera_hud_scanning': 'ফ্রেম প্রসেসিং হচ্ছে...',
    'camera_hud_analyzing': 'এআই দিয়ে সড়ক বিশ্লেষণ চলছে...',
    'aim_camera': 'ক্যামেরা রাস্তার দিকে তাক করুন',
    'no_damage_detected': 'স্ক্যান সম্পন্ন: কোনো রাস্তার ক্ষতি সনাক্ত হয়নি',
    'damage_detected': 'ক্ষতি সনাক্ত হয়েছে!',
    'pothole_detected': 'রাস্তার গর্ত সনাক্ত হয়েছে!',
    'crack_detected': 'রাস্তার ফাটল সনাক্ত হয়েছে!',
    'tap_to_capture': 'ছবি তুলতে ট্যাপ করুন',
    'gallery_pick': 'গ্যালারি',
    'camera_switch': 'ক্যামেরা পরিবর্তন',
    'flash_toggle': 'ফ্ল্যাশলাইট',
    'verification_merged': 'বিদ্যমান ঝুঁকিতে আপনার যাচাইকরণ যুক্ত হয়েছে (+১)',

    // Full Screen Map
    'full_map_title': 'ঝুঁকি মানচিত্র',
    'map_style_streets': 'রাস্তা',
    'map_style_dark': 'ডার্ক',
    'map_style_satellite': 'স্যাটেলাইট',
    'tap_marker_details': 'বিস্তারিত দেখতে মার্কারে ট্যাপ করুন',
    'recenter_gps': 'বর্তমান অবস্থান',
    'view_details': 'বিস্তারিত দেখুন',
    'badge_you': 'আপনি',
    'badge_community': 'কমিউনিটি',
    'in_range': 'সীমার মধ্যে!',
    'live_hazard_map': 'লাইভ ঝুঁকি মানচিত্র',
    'my_gps_location': 'আমার জিপিএস অবস্থান',
    'map_style_tooltip': 'মানচিত্রের ধরন',

    // Community Verification & Voting
    'hazard_already_reported': 'কাছাকাছি ইতিমধ্যে ঝুঁকি রয়েছে',
    'hazard_nearby_sub': 'কাছাকাছি একই ধরনের একটি ঝুঁকি ইতিমধ্যে রিপোর্ট করা হয়েছে।',
    'confirm_hazard_vote': 'ঝুঁকি নিশ্চিত করুন (+১ ভোট)',
    'different_hazard': 'আলাদা নতুন ঝুঁকি',
    'vote_as_fixed': 'মেরামত হয়েছে রিপোর্ট করুন',
    'verified_by_count': 'কমিউনিটি নিশ্চিতকরণ',
    'still_here_confirm': 'এখনও আছে (+১)',
    'already_voted_hazard': 'আপনি ইতিমধ্যে এই ঝুঁকিটি নিশ্চিত করেছেন',
    'already_voted_resolve': 'আপনি ইতিমধ্যে মেরামতের পক্ষে ভোট দিয়েছেন',
    'resolve_vote_recorded': 'মেরামত ভোট জমা হয়েছে! কর্তৃপক্ষের অনুমোদনের অপেক্ষায়।',
    'pending_resolution_badge': 'মেরামত রিপোর্টকৃত • কর্তৃপক্ষের অপেক্ষায়',
    'hazard_details_title': 'ঝুঁকির বিস্তারিত',
    'defect_measurements': 'ত্রুটির পরিমাপ',
    'estimated_area': 'আনুমানিক এলাকা',
    'estimated_depth': 'আনুমানিক গভীরতা',
    'crack_width': 'ফাটলের প্রস্থ',
    'community_feedback': 'নাগরিক মতামত ও কমিউনিটি যাচাই',
    'authority_notice': 'নাগরিকদের মতামত সড়ক সংস্কারে সহায়তা করে। চূড়ান্ত সমাধান সংশ্লিষ্ট কর্তৃপক্ষ দ্বারা যাচাইকৃত হয়।',
    'copy_coordinates': 'জিপিএস কপি',
    'coordinates_copied': 'জিপিএস স্থানাঙ্ক ক্লিপবোর্ডে কপি করা হয়েছে',
    'open_in_maps': 'ম্যাপে পথ দেখুন',
    'officially_resolved': 'কর্তৃপক্ষ কর্তৃক সমাধানকৃত',
    'active_hazard': 'সক্রিয় সড়ক ঝুঁকি',
    'reported_by_citizen': 'নাগরিক দ্বারা রিপোর্টকৃত',

    // Profile & Settings
    'profile_title': 'প্রোফাইল ও সেটিংস',
    'language_setting': 'অ্যাপের ভাষা',
    'language_setting_sub': 'বাংলা এবং ইংরেজির মধ্যে পরিবর্তন করুন',
    'detection_settings': 'ডিটেকশন ও মডেল সেটিংস',
    'sound_alerts': 'শব্দ সতর্কতা',
    'vibration_alerts': 'ভাইব্রেশন সতর্কতা',
    'push_notifications': 'পুশ নোটিফিকেশন',
    'sync_diagnostics': 'ক্লাউড সিনক্রোনাইজেশন',
    'authority_server': 'কর্তৃপক্ষ সার্ভার ইউআরএল',
    'offline_first_banner': 'অফলাইন-ফার্স্ট: ইন্টারনেট না থাকলে তথ্য স্থানীয়ভাবে জমা থাকে এবং পরে স্বয়ংক্রিয়ভাবে সিঙ্ক হয়।',
    'logout': 'লগআউট',

    // Auth Screens (Login & Sign Up)
    'auth_brand_title': 'সড়ক সুরক্ষা',
    'auth_subtitle': 'স্মার্ট সড়ক ঝুঁকি সনাক্তকরণ ও কর্তৃপক্ষ সিঙ্ক',
    'email_label': 'ইমেইল ঠিকানা',
    'email_required': 'অনুগ্রহ করে আপনার ইমেইল লিখুন',
    'email_invalid': 'সঠিক ইমেইল ঠিকানা দিন',
    'password_label': 'পাসওয়ার্ড',
    'password_min_length': 'পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের হতে হবে',
    'sign_in': 'সাইন ইন',
    'no_account_prompt': 'অ্যাকাউন্ট নেই? ',
    'sign_up': 'সাইন আপ',
    'signup_title': 'অ্যাকাউন্ট তৈরি করুন',
    'signup_subtitle': 'নিরাপদ সড়ক গড়ে তুলতে নাগরিক ও সড়ক কর্তৃপক্ষের সাথে যুক্ত হোন।',
    'full_name_label': 'পূর্ণ নাম',
    'name_required': 'অনুগ্রহ করে আপনার নাম লিখুন',
    'create_account': 'অ্যাকাউন্ট তৈরি করুন',
    'signup_success': 'অ্যাকাউন্ট সফলভাবে তৈরি হয়েছে! সড়ক সুরক্ষায় স্বাগতম।',
    'auth_err_invalid_credentials': 'ইমেইল বা পাসওয়ার্ড সঠিক নয়।',
    'auth_err_email_not_confirmed': 'সাইন ইন করার আগে আপনার ইমেইল যাচাই করুন।',
    'auth_err_user_exists': 'এই ইমেইল দিয়ে ইতিমধ্যে একটি অ্যাকাউন্ট তৈরি আছে।',
    'auth_err_weak_password': 'পাসওয়ার্ডটি দুর্বল। কমপক্ষে ৬ অক্ষরের পাসওয়ার্ড দিন।',
    'auth_err_invalid_email': 'সঠিক ইমেইল ঠিকানা দিন।',
    'auth_err_rate_limit': 'অনেকবার চেষ্টা করা হয়েছে। কিছুক্ষণ পর আবার চেষ্টা করুন।',
    'auth_err_user_banned': 'এই অ্যাকাউন্টটি সাময়িকভাবে স্থগিত করা হয়েছে।',
    'auth_err_signup_disabled': 'নতুন অ্যাকাউন্ট তৈরি সাময়িকভাবে বন্ধ আছে।',
    'auth_err_network': 'ইন্টারনেট সংযোগ নেই। অনুগ্রহ করে নেটওয়ার্ক পরীক্ষা করুন।',
    'auth_err_signin_failed': 'সাইন ইন করা যায়নি। অনুগ্রহ করে আবার চেষ্টা করুন।',
    'auth_err_signup_failed': 'অ্যাকাউন্ট তৈরি করা যায়নি। অনুগ্রহ করে আবার চেষ্টা করুন।',
  };
}

