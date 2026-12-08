import 'package:flutter_test/flutter_test.dart';
import 'package:amar_path/core/database_service.dart';
import 'package:amar_path/core/report_repository.dart';
import 'package:amar_path/main.dart';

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
}
