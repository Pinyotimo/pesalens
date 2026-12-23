import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/localization.dart';
import 'package:mpesa_planner/core/theme.dart';
import 'package:mpesa_planner/features/ai/insight_cards.dart';
import 'package:mpesa_planner/features/ai/insight_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

Insight _insight({bool ai = false, InsightTone tone = InsightTone.warning}) =>
    Insight(
      id: 'x',
      kind: InsightKind.overspending,
      title: 'Food is over budget this month by a fairly long headline',
      body: 'You have spent more on food than planned.',
      tone: tone,
      aiGenerated: ai,
    );

Future<void> _pump(
  WidgetTester tester,
  Insight insight, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool reduceMotion = false,
  String lang = LanguageController.english,
  Size size = const Size(360, 740),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = LanguageController();
  SharedPreferences.setMockInitialValues({});
  await tester.runAsync(() => controller.setLanguage(lang));
  await tester.pumpWidget(
    LocalizationScope(
      notifier: controller,
      child: MaterialApp(
        theme: buildTheme(brightness),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduceMotion,
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              child: InsightCard(
                insight: insight,
                onDismiss: () {},
                onHelpful: () {},
                onNotHelpful: () {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  for (final b in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('AI card renders in $b at ${scale}x without overflow',
          (tester) async {
        await _pump(tester, _insight(ai: true),
            brightness: b, scale: scale, size: const Size(320, 640));
        expect(tester.takeException(), isNull);
        expect(find.text('AI-generated · not financial advice'), findsOneWidget);
        expect(find.text('Watch'), findsOneWidget);
      });
    }
  }

  testWidgets('dismiss and thumbs targets are at least 48dp', (tester) async {
    await _pump(tester, _insight(), scale: 2);
    for (final tip in ['Dismiss insight', 'Helpful', 'Not helpful']) {
      final size = tester.getSize(find.byTooltip(tip));
      expect(size.width, greaterThanOrEqualTo(48), reason: tip);
      expect(size.height, greaterThanOrEqualTo(48), reason: tip);
    }
  });

  testWidgets('severity shown as text and icon, not colour alone',
      (tester) async {
    await _pump(tester, _insight(tone: InsightTone.danger));
    expect(find.text('Action needed'), findsOneWidget);
    expect(find.byIcon(Icons.warning_rounded), findsWidgets);
  });

  testWidgets('reduce motion renders immediately', (tester) async {
    await _pump(tester, _insight(), reduceMotion: true);
    expect(find.text('Watch'), findsOneWidget);
  });

  testWidgets('Swahili labels are used', (tester) async {
    await _pump(tester, _insight(ai: true), lang: LanguageController.swahili);
    expect(find.text('Imeundwa na AI · si ushauri wa kifedha'), findsOneWidget);
    expect(find.text('Angalia'), findsOneWidget);
    expect(find.byTooltip('Ondoa agizo'), findsOneWidget);
  });
}
