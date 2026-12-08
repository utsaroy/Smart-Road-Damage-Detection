import 'package:supabase_flutter/supabase_flutter.dart';

/// Configuration and constants for Supabase backend integration.
/// Override keys at build time with `--dart-define=SUPABASE_URL=...` and
/// `--dart-define=SUPABASE_ANON_KEY=...`.
class SupabaseConfig {
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://dytilqslhxmlhrwselam.supabase.co',
  );
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImR5dGlscXNsaHhtbGhyd3NlbGFtIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTI5NDE5MDIsImV4cCI6MjEwODUxNzkwMn0.NHMeba85rqFXLO7UAnLqAT_j9J50Y-mwqRVpiVV59Uk',
  );
  static const String supabasePublishableKey = supabaseAnonKey;

  static const String hazardsBucket = 'road-hazards';

  /// Safe getter for Supabase client (returns null if uninitialized, e.g. in tests)
  static SupabaseClient? get clientOrNull {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Convenience getter for Supabase client
  static SupabaseClient get client => Supabase.instance.client;
}
