import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mpesa_planner/core/widgets.dart';

void main() {
  testWidgets('screen error shows a clear message and retry action',
      (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScreenError(
            message: 'Could not load your data.',
            onRetry: () => retries++,
          ),
        ),
      ),
    );

    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('Could not load your data.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    expect(retries, 1);
  });
}
