import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:amar_path/core/auth_service.dart';
import 'package:amar_path/core/database_service.dart';
import 'package:amar_path/core/locale_service.dart';
import 'package:amar_path/core/theme.dart';
import 'package:amar_path/screens/login_screen.dart';
import 'package:amar_path/screens/signup_screen.dart';
import 'package:amar_path/widgets/brand_logo_badge.dart';
import 'package:amar_path/widgets/language_toggle_pill.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  DatabaseService.enableInMemoryForTest();

  group('LocaleService & Translations Tests', () {
    test('Default locale is English with Sorok Surokkha app name', () async {
      final locale = LocaleService.instance;
      await locale.setLocale(LocaleService.localeEn);

      expect(locale.currentLocale, 'en');
      expect(locale.isBangla, false);
      expect(locale.appName, 'Sorok Surokkha');
      expect(locale.t('auth_brand_title'), 'Sorok Surokkha');
      expect(locale.t('sign_in'), 'Sign In');
      expect(locale.t('create_account'), 'Create Account');
      expect(locale.t('nav_home'), 'Home');
      expect(locale.t('nav_saved'), 'Saved');
      expect(locale.formatDistance(45), '45m away');
      expect(locale.toBengaliDigits(123), '123');
    });

    test('Bangla mode translates branding, navigation, and digits', () async {
      final locale = LocaleService.instance;
      await locale.setLocale(LocaleService.localeBn);

      expect(locale.currentLocale, 'bn');
      expect(locale.isBangla, true);
      expect(locale.appName, 'সড়ক সুরক্ষা');
      expect(locale.t('nav_home'), 'হোম');
      expect(locale.t('nav_saved'), 'সংরক্ষিত');
      expect(locale.t('nearby_hazards'), 'নিকটবর্তী ঝুঁকি');

      // Digit conversion
      expect(locale.toBengaliDigits('0123456789'), '০১২৩৪৫৬৭৮৯');
      expect(locale.toBengaliDigits(50), '৫০');

      // Distance formatting
      expect(locale.formatDistance(45), '৪৫ মিটার দূরে');
      expect(locale.formatDistance(1500), '১.৫ কিমি দূরে');

      // Hazard & severity translations
      expect(locale.translateDamageType('Pothole'), 'রাস্তার গর্ত');
      expect(locale.translateDamageType('Longitudinal Crack'), 'লম্বালম্বি ফাটল');
      expect(locale.translateDamageType('Alligator Crack'), 'জালিকাকার ফাটল');
      expect(locale.translateSeverity('Critical'), 'মারাত্মক');
      expect(locale.translateSeverity('High'), 'উচ্চ ঝুঁকি');
      expect(locale.translateSeverity('Medium'), 'মাঝারি');
      expect(locale.translateSeverity('Low'), 'সাধারণ');

      // Status translations
      expect(locale.translateStatus('pending'), 'অপেক্ষমাণ');
      expect(locale.translateStatus('detected'), 'সনাক্তকৃত');
      expect(locale.translateStatus('assigned'), 'কর্মী নিযুক্ত');
      expect(locale.translateStatus('under_repair'), 'মেরামত চলছে');
      expect(locale.translateStatus('verified_repaired'), 'যাচাইকৃত সমাধান');
      expect(locale.translateStatus('rework_required'), 'পুনঃমেরামত প্রয়োজন');
      expect(locale.translateStatus('resolved'), 'সমাধানকৃত');

      // Auth translations
      expect(locale.t('auth_brand_title'), 'সড়ক সুরক্ষা');
      expect(locale.t('sign_in'), 'সাইন ইন');
      expect(locale.t('sign_up'), 'সাইন আপ');
      expect(locale.t('create_account'), 'অ্যাকাউন্ট তৈরি করুন');
      expect(locale.t('email_label'), 'ইমেইল ঠিকানা');
      expect(locale.t('password_label'), 'পাসওয়ার্ড');
      expect(locale.t('full_name_label'), 'পূর্ণ নাম');
    });

    test('toggleLanguage toggles back and forth', () async {
      final locale = LocaleService.instance;
      await locale.setLocale(LocaleService.localeEn);
      expect(locale.isBangla, false);

      await locale.toggleLanguage();
      expect(locale.isBangla, true);

      await locale.toggleLanguage();
      expect(locale.isBangla, false);
    });
  });

  group('Auth Screen Branding & Language Switch Widget Tests', () {
    testWidgets('LoginScreen displays app logo and toggles EN <-> Bangla',
        (WidgetTester tester) async {
      await LocaleService.instance.setLocale(LocaleService.localeEn);
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(BrandLogoBadge), findsOneWidget);
      expect(find.byType(LanguageTogglePill), findsOneWidget);
      expect(find.text('Sorok Surokkha'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);

      await tester.tap(find.byType(LanguageTogglePill));
      await tester.pumpAndSettle();

      expect(find.text('সড়ক সুরক্ষা'), findsOneWidget);
      expect(find.text('সাইন ইন'), findsOneWidget);

      await LocaleService.instance.setLocale(LocaleService.localeEn);
    });

    testWidgets('SignUpScreen displays app logo and toggles EN <-> Bangla',
        (WidgetTester tester) async {
      await LocaleService.instance.setLocale(LocaleService.localeEn);
      await tester.pumpWidget(const MaterialApp(home: SignUpScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(BrandLogoBadge), findsOneWidget);
      expect(find.byType(LanguageTogglePill), findsOneWidget);
      expect(find.text('Create Account'), findsNWidgets(2));

      await tester.tap(find.byType(LanguageTogglePill));
      await tester.pumpAndSettle();

      expect(find.text('অ্যাকাউন্ট তৈরি করুন'), findsNWidgets(2));

      await LocaleService.instance.setLocale(LocaleService.localeEn);
    });

    test('AuthService.errorKeyFor maps raw server errors to friendly keys', () {
      expect(
        AuthService.errorKeyFor(
          const AuthApiException(
            'Invalid login credentials',
            statusCode: '400',
            code: 'invalid_credentials',
          ),
        ),
        'auth_err_invalid_credentials',
      );
      expect(
        AuthService.errorKeyFor(
          const AuthApiException(
            'User already registered',
            statusCode: '422',
            code: 'user_already_exists',
          ),
          isSignUp: true,
        ),
        'auth_err_user_exists',
      );
      expect(
        AuthService.errorKeyFor(
          const AuthApiException(
            'Email not confirmed',
            statusCode: '400',
            code: 'email_not_confirmed',
          ),
        ),
        'auth_err_email_not_confirmed',
      );
      expect(
        AuthService.errorKeyFor(
          const SocketException('Failed host lookup'),
        ),
        'auth_err_network',
      );
      expect(
        AuthService.errorKeyFor(Exception('unexpected raw trace')),
        'auth_err_signin_failed',
      );
      expect(
        LocaleService.instance.t('auth_err_invalid_credentials'),
        'Incorrect email or password.',
      );
    });

    test('LocaleService handles non-finite distances, extended damage labels, and AppTheme plural types', () async {
      final locale = LocaleService.instance;
      await locale.setLocale(LocaleService.localeEn);
      expect(locale.formatDistance(double.nan), 'Nearby');
      expect(locale.formatDistance(double.infinity), 'Nearby');

      await locale.setLocale(LocaleService.localeBn);
      expect(locale.formatDistance(double.nan), 'কাছাকাছি');
      expect(locale.translateDamageType('Multiple Hazards'), 'একাধিক রাস্তার ক্ষতি');
      expect(locale.translateDamageType('Manhole Defect'), 'ম্যানহোল ত্রুটি');
      expect(locale.translateDamageType('Rutting'), 'চাকার দাগে দেবে যাওয়া');
      expect(locale.t('language_switched_bn'), 'ভাষা পরিবর্তন করা হয়েছে: বাংলা');
      expect(locale.t('language_switched_en'), 'Language switched to English');

      expect(
        AppTheme.getDamageTypeColor('Potholes'),
        AppTheme.pothole,
      );
      expect(
        AppTheme.getDamageTypeIcon('Multiple Hazards'),
        Icons.warning_amber_rounded,
      );
      await locale.setLocale(LocaleService.localeEn);
    });
  });
}

