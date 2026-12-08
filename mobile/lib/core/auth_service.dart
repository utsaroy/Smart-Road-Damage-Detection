import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_config.dart';

/// User profile model corresponding to the Supabase `profiles` table
class UserProfile {
  final String id;
  final String email;
  final String fullName;
  final String role;
  final String? avatarUrl;

  const UserProfile({
    required this.id,
    required this.email,
    required this.fullName,
    this.role = 'citizen',
    this.avatarUrl,
  });

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      id: map['id']?.toString() ?? '',
      email: map['email']?.toString() ?? '',
      fullName: map['full_name']?.toString() ?? 'Citizen User',
      role: map['role']?.toString() ?? 'citizen',
      avatarUrl: map['avatar_url']?.toString(),
    );
  }
}

/// Service managing Supabase authentication, sessions, and user profiles
class AuthService extends ChangeNotifier {
  static final AuthService instance = AuthService._internal();
  AuthService._internal();

  /// Maps raw Supabase/network exceptions to concise [LocaleService] keys
  /// so API internals and status payloads are never shown directly to users.
  static String errorKeyFor(Object error, {bool isSignUp = false}) {
    final String code;
    final String msg;
    final String statusCode;

    if (error is AuthException) {
      code = (error.code ?? '').toLowerCase();
      msg = error.message.toLowerCase();
      statusCode = (error.statusCode ?? '').toLowerCase();
    } else {
      code = '';
      msg = error.toString().toLowerCase();
      statusCode = '';
    }

    if (code == 'invalid_credentials' ||
        msg.contains('invalid login credentials') ||
        msg.contains('invalid_credentials')) {
      return 'auth_err_invalid_credentials';
    }
    if (code == 'email_not_confirmed' || msg.contains('email not confirmed')) {
      return 'auth_err_email_not_confirmed';
    }
    if (code == 'user_already_exists' ||
        code == 'email_exists' ||
        msg.contains('already registered') ||
        msg.contains('already exists')) {
      return 'auth_err_user_exists';
    }
    if (error is AuthWeakPasswordException ||
        code == 'weak_password' ||
        msg.contains('password should be at least')) {
      return 'auth_err_weak_password';
    }
    if (code == 'invalid_email' ||
        msg.contains('unable to validate email') ||
        (code == 'validation_failed' && msg.contains('email'))) {
      return 'auth_err_invalid_email';
    }
    if (code == 'over_request_rate_limit' ||
        code == 'over_email_send_rate_limit' ||
        statusCode == '429' ||
        msg.contains('rate limit') ||
        msg.contains('too many requests')) {
      return 'auth_err_rate_limit';
    }
    if (code == 'user_banned' || msg.contains('user is banned')) {
      return 'auth_err_user_banned';
    }
    if (code == 'signup_disabled' || msg.contains('signups not allowed')) {
      return 'auth_err_signup_disabled';
    }
    if (error is AuthRetryableFetchException ||
        error is SocketException ||
        error is TimeoutException ||
        msg.contains('socketexception') ||
        msg.contains('failed host lookup') ||
        msg.contains('timed out') ||
        msg.contains('connection')) {
      return 'auth_err_network';
    }
    return isSignUp ? 'auth_err_signup_failed' : 'auth_err_signin_failed';
  }

  StreamSubscription<AuthState>? _authSubscription;
  UserProfile? _currentProfile;
  bool _isLoading = false;
  Future<void>? _profileFetchFuture;
  bool _lastSignUpNeedsEmailConfirmation = false;
  final List<Future<void> Function()> _signOutHooks = [];

  UserProfile? get currentProfile => _currentProfile;
  bool get isLoading => _isLoading;
  bool get lastSignUpNeedsEmailConfirmation => _lastSignUpNeedsEmailConfirmation;
  bool get isAuthenticated =>
      SupabaseConfig.clientOrNull?.auth.currentUser != null;
  User? get currentUser => SupabaseConfig.clientOrNull?.auth.currentUser;

  /// Registers a cleanup callback executed when the user signs out.
  void registerSignOutHook(Future<void> Function() hook) {
    if (!_signOutHooks.contains(hook)) {
      _signOutHooks.add(hook);
    }
  }

  String get displayName {
    if (_currentProfile != null && _currentProfile!.fullName.isNotEmpty) {
      return _currentProfile!.fullName;
    }
    return currentUser?.email?.split('@').first ?? 'Citizen';
  }

  String get displayEmail {
    return currentUser?.email ?? '';
  }

  String get displayRole {
    return _currentProfile?.role.toUpperCase() ?? 'CITIZEN';
  }

  /// Initialize listener for Supabase auth state transitions
  void init() {
    final client = SupabaseConfig.clientOrNull;
    if (client == null) return;

    _authSubscription?.cancel();
    _authSubscription =
        client.auth.onAuthStateChange.listen((data) async {
      final AuthChangeEvent event = data.event;
      final Session? session = data.session;

      if (event == AuthChangeEvent.signedIn ||
          event == AuthChangeEvent.tokenRefreshed ||
          event == AuthChangeEvent.userUpdated) {
        if (session != null) {
          await fetchUserProfile();
        }
      } else if (event == AuthChangeEvent.signedOut) {
        _currentProfile = null;
        notifyListeners();
      }
    });

    if (currentUser != null) {
      fetchUserProfile();
    }
  }

  /// Load profile row from the Supabase public.profiles table
  Future<void> fetchUserProfile() async {
    if (_profileFetchFuture != null) return _profileFetchFuture!;
    _profileFetchFuture = _performFetchUserProfile();
    try {
      await _profileFetchFuture;
    } finally {
      _profileFetchFuture = null;
    }
  }

  Future<void> _performFetchUserProfile() async {
    final client = SupabaseConfig.clientOrNull;
    final user = currentUser;
    if (client == null || user == null) {
      _currentProfile = null;
      notifyListeners();
      return;
    }

    try {
      final data = await client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();

      if (data != null) {
        _currentProfile = UserProfile.fromMap(data);
      } else {
        // Fallback profile if row was not yet created by DB trigger
        _currentProfile = UserProfile(
          id: user.id,
          email: user.email ?? '',
          fullName: user.userMetadata?['full_name']?.toString() ?? 'Citizen',
          role: 'citizen',
        );
      }
      notifyListeners();
    } catch (e) {
      debugPrint('[AuthService] Error fetching profile: $e');
    }
  }

  /// Sign in with email and password
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      final response = await SupabaseConfig.client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      if (response.user != null && _currentProfile?.id != response.user!.id) {
        await fetchUserProfile();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Sign up a new citizen account. Returns true if a session is immediately
  /// active, or false if email confirmation is required before sign-in.
  Future<bool> signUp({
    required String email,
    required String password,
    required String fullName,
    String role = 'citizen',
  }) async {
    _isLoading = true;
    _lastSignUpNeedsEmailConfirmation = false;
    notifyListeners();
    try {
      final response = await SupabaseConfig.client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'full_name': fullName.trim(),
          'role': role,
        },
      );
      final hasSession = response.session != null;
      _lastSignUpNeedsEmailConfirmation = !hasSession;
      if (hasSession && response.user != null && _currentProfile?.id != response.user!.id) {
        await fetchUserProfile();
      }
      return hasSession;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Sign out from Supabase session and invoke registered service cleanup hooks.
  Future<void> signOut() async {
    _isLoading = true;
    notifyListeners();
    try {
      _currentProfile = null;
      for (final hook in List<Future<void> Function()>.from(_signOutHooks)) {
        try {
          await hook();
        } catch (e) {
          debugPrint('[AuthService] Sign out hook error: $e');
        }
      }
      await SupabaseConfig.clientOrNull?.auth.signOut();
    } catch (e) {
      debugPrint('[AuthService] Sign out error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
