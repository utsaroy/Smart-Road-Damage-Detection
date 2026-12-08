import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:amar_path/core/database_service.dart';
import 'package:amar_path/core/locale_service.dart';
import 'package:amar_path/core/report_repository.dart';
import 'package:amar_path/main.dart';
import 'package:amar_path/screens/profile_screen.dart';

void main() {
  setUpAll(() {
    DatabaseService.enableInMemoryForTest();
  });

  tearDown(() {
    ReportRepository.instance.disposeTimersForTest();
  });

  testWidgets('Smart Road App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const SmartRoadApp());
    expect(find.byType(SmartRoadApp), findsOneWidget);
  });

  testWidgets('ProfileScreen toggles Hazard Alert Radar switch cleanly', (
    WidgetTester tester,
  ) async {
    await LocaleService.instance.setLocale(LocaleService.localeEn);
    final repo = ReportRepository.instance;
    final initialRadar = repo.radarActive;

    await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
    await tester.pumpAndSettle();

    final radarFinder = find.text('Hazard Alert Radar');
    expect(radarFinder, findsOneWidget);

    final rowFinder = find.ancestor(
      of: radarFinder,
      matching: find.byType(Row),
    );
    final switchFinder = find.descendant(
      of: rowFinder.first,
      matching: find.byType(Switch),
    );
    await tester.ensureVisible(switchFinder);
    await tester.pumpAndSettle();
    await tester.tap(switchFinder);
    await tester.pumpAndSettle();
    expect(repo.radarActive, !initialRadar);

    await tester.tap(switchFinder);
    await tester.pumpAndSettle();
    expect(repo.radarActive, initialRadar);
  });
}
