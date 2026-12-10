import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/styling.dart';

void main() {
  test('AppTouch uses the 48dp minimum', () {
    expect(AppTouch.minimum, 48);
  });

  testWidgets('AppTouch buttons are at least 48dp tall and wide',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: FilledButton(
              style: AppTouch.button,
              onPressed: () {},
              child: const Text('Save'),
            ),
          ),
        ),
      ),
    );

    final size = tester.getSize(find.byType(FilledButton));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
  });
}
