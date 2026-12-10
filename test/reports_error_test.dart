import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/widgets.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/reports/report_service.dart';
import 'package:mpesa_planner/features/reports/reports_screen.dart';

class _ThrowingReportService extends ReportService {
  // ignore: use_super_parameters
  _ThrowingReportService(AppDb db) : super(db);

  @override
  Future<ReportBundle> load(ReportPeriod p, DateTime anchor) async {
    throw StateError('boom');
  }
}

void main() {
  late AppDb db;

  setUp(() {
    db = AppDb.forTesting(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  testWidgets('reports shows a readable error and a retry action',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: ReportsScreen(
        db: db,
        reportService: (AppDb _) => _ThrowingReportService(db),
      ),
    ));

    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(ScreenError).evaluate().isNotEmpty) break;
    }

    expect(find.text('Something went wrong'), findsOneWidget);
    expect(
        find.text('Could not load reports. Your data is safe on this device.'),
        findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}
