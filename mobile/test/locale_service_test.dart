import 'package:flutter_test/flutter_test.dart';
import 'package:amar_path/core/locale_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LocaleService & Translations Tests', () {
    test('Default locale is English with RoadGuard app name', () {
      final locale = LocaleService.instance;
      locale.setLocale(LocaleService.localeEn);

      expect(locale.currentLocale, 'en');
      expect(locale.isBangla, false);
      expect(locale.appName, 'RoadGuard');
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
}

