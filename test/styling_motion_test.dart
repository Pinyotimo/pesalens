import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/styling.dart';
import 'package:mpesa_planner/core/widgets.dart';
import 'package:mpesa_planner/core/theme.dart';

Widget harness(Widget child, {bool reduceMotion = false}) {
  return MaterialApp(
    theme: buildTheme(Brightness.light),
    home: Scaffold(
      body: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: child,
      ),
    ),
  );
}

void main() {
  group('styling tokens', () {
    test('motion durations stay inside 150-400 ms', () {
      for (final duration in const [
        AppMotion.fast,
        AppMotion.base,
        AppMotion.enter,
        AppMotion.moderate,
        AppMotion.slow,
        AppMotion.shimmer,
      ]) {
        expect(duration.inMilliseconds, inInclusiveRange(150, 400));
      }
    });

    test('spacing is a 4pt scale', () {
      final values = <double>[
        AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.xxl,
        AppSpacing.xxxl,
      ];
      expect(values, isNotEmpty);
      for (var i = 1; i < values.length; i++) {
        expect(values[i], greaterThan(values[i - 1]));
      }
      for (final value in values) {
        expect(value % 4, 0, reason: 'spacing $value is not on the 4pt grid');
      }
      expect(AppSpacing.screen, AppSpacing.lg);
      expect(AppSpacing.screenWide, AppSpacing.xxl);
    });

    test('touch targets are at least 48dp', () {
      expect(AppTouch.minimum, greaterThanOrEqualTo(48));
    });
  });

  group('AnimatedCounter', () {
    testWidgets('counts up and settles on the final value', (tester) async {
      await tester.pumpWidget(harness(AnimatedCounter(
        value: 1234,
        formatter: (v) => v.toStringAsFixed(0),
      )));

      expect(find.text('0'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 120));
      final mid = tester.widget<Text>(find.byType(Text)).data;
      expect(mid, isNot('0'));
      expect(mid, isNot('1234'));

      await tester.pump(const Duration(milliseconds: 240));
      expect(find.text('1234'), findsOneWidget);
    });

    testWidgets('jumps to the final value when animations are disabled',
        (tester) async {
      await tester.pumpWidget(harness(
        AnimatedCounter(
          value: 9876,
          formatter: (v) => v.toStringAsFixed(0),
        ),
        reduceMotion: true,
      ));

      expect(find.text('9876'), findsOneWidget);
      expect(find.text('0'), findsNothing);

      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('9876'), findsOneWidget);
    });

    testWidgets('continues from the current value when value changes',
        (tester) async {
      await tester.pumpWidget(harness(AnimatedCounter(
        value: 100,
        formatter: (v) => v.toStringAsFixed(0),
      )));
      await tester.pumpAndSettle();
      expect(find.text('100'), findsOneWidget);

      await tester.pumpWidget(harness(AnimatedCounter(
        value: 300,
        formatter: (v) => v.toStringAsFixed(0),
      )));
      await tester.pump(const Duration(milliseconds: 120));
      final mid = tester.widget<Text>(find.byType(Text)).data!;
      expect(mid, isNot('0'));
      expect(mid, isNot('300'));

      await tester.pump(const Duration(milliseconds: 240));
      expect(find.text('300'), findsOneWidget);
    });

    testWidgets('resumes from its final value when motion returns',
        (tester) async {
      final value = ValueNotifier<int>(500);
      final reduced = ValueNotifier<bool>(false);
      addTearDown(value.dispose);
      addTearDown(reduced.dispose);

      Widget host(int v, bool r) => MediaQuery(
            data: MediaQueryData(disableAnimations: r),
            child: AnimatedCounter(
              value: v,
              formatter: (x) => x.toStringAsFixed(0),
            ),
          );

      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: ValueListenableBuilder<int>(
            valueListenable: value,
            builder: (context, v, _) => ValueListenableBuilder<bool>(
              valueListenable: reduced,
              builder: (context, r, _) => host(v, r),
            ),
          ),
        ),
      ));

      await tester.pumpAndSettle();
      expect(find.text('500'), findsOneWidget);

      reduced.value = true;
      await tester.pump();
      expect(find.text('500'), findsOneWidget);

      reduced.value = false;
      await tester.pump();
      expect(find.text('500'), findsOneWidget);

      value.value = 1200;
      await tester.pump(); // let the new animation start
      await tester.pump(const Duration(milliseconds: 120));
      final mid = tester.widget<Text>(find.byType(Text)).data!;
      expect(int.parse(mid), greaterThan(500));
      expect(int.parse(mid), lessThan(1200));

      await tester.pump(const Duration(milliseconds: 240));
      expect(find.text('1200'), findsOneWidget);
    });

    testWidgets(
        'shows the final value immediately when animations are disabled',
        (tester) async {
      await tester.pumpWidget(
          harness(const AnimatedMoney(value: 4321), reduceMotion: true));
      expect(find.text('KSh 4,321'), findsOneWidget);
    });
  });

  group('motion primitives', () {
    testWidgets('FadeSlideIn renders without a slide when reduce motion is on',
        (tester) async {
      await tester.pumpWidget(harness(
        const FadeSlideIn(
          child: KeyedSubtree(
            key: Key('fade-child'),
            child: Text('ready'),
          ),
        ),
        reduceMotion: true,
      ));

      expect(find.text('ready'), findsOneWidget);

      var animated = false;
      tester.element(find.byKey(const Key('fade-child'))).visitAncestorElements(
        (element) {
          if (element.widget is FadeSlideIn) return false; // our widget
          if (element.widget is SlideTransition) animated = true;
          return true;
        },
      );
      expect(animated, isFalse);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('ready'), findsOneWidget);
    });

    testWidgets('FadeSlideIn settles with animation enabled', (tester) async {
      await tester.pumpWidget(harness(
        const FadeSlideIn(index: 2, child: Text('staggered')),
      ));

      expect(find.text('staggered'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('staggered'), findsOneWidget);
    });

    testWidgets('Shimmer is static when animations are disabled',
        (tester) async {
      await tester.pumpWidget(harness(
        const Shimmer(
            child: SizedBox(key: Key('skeleton'), width: 80, height: 20)),
        reduceMotion: true,
      ));

      expect(find.byKey(const Key('skeleton')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('skeleton')), findsOneWidget);
    });

    testWidgets('SkeletonList renders every row', (tester) async {
      await tester.pumpWidget(harness(const SkeletonList(rows: 3)));

      expect(find.byType(SkeletonBox), findsNWidgets(3));
      expect(find.byType(Shimmer), findsNWidgets(3));
    });
  });

  group('state views', () {
    testWidgets('LoadingState shows a message and progress', (tester) async {
      await tester.pumpWidget(
        harness(const LoadingState(message: 'Loading transactions…')),
      );

      expect(find.text('Loading transactions…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('ErrorState offers a working retry action at 48dp',
        (tester) async {
      var retries = 0;
      await tester.pumpWidget(harness(ErrorState.retry(
        message: 'Could not load transactions',
        onRetry: () => retries++,
      )));

      expect(find.text('Could not load transactions'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      final button = tester.getSize(find.byType(FilledButton));
      expect(button.height, greaterThanOrEqualTo(48));

      await tester.tap(find.text('Try again'));
      expect(retries, 1);
    });

    testWidgets('EmptyState offers a clear action at 48dp', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(harness(EmptyState(
        icon: Icons.inbox_outlined,
        title: 'No transactions',
        message: 'Add your first M-Pesa message or transaction.',
        actionLabel: 'Add transaction',
        onAction: () => tapped++,
      )));

      expect(find.text('No transactions'), findsOneWidget);
      expect(find.text('Add your first M-Pesa message or transaction.'),
          findsOneWidget);

      final button = tester.getSize(find.byType(FilledButton));
      expect(button.height, greaterThanOrEqualTo(48));

      await tester.tap(find.text('Add transaction'));
      expect(tapped, 1);
    });

    testWidgets('PullToRefresh triggers onRefresh when pulled', (tester) async {
      var refreshes = 0;
      await tester.pumpWidget(harness(
        PullToRefresh(
          onRefresh: () async => refreshes++,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: const [
              Text('First item'),
              SizedBox(height: 1200),
            ],
          ),
        ),
      ));

      await tester.drag(find.byType(ListView), const Offset(0, 400));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(refreshes, 1);
    });

    testWidgets('progress widgets render under reduce motion', (tester) async {
      await tester.pumpWidget(harness(
        Builder(
          builder: (context) {
            final color = Theme.of(context).colorScheme.primary;
            return Column(
              children: [
                AnimatedBar(value: 0.6, color: color),
                RingGauge(value: 0.4, color: color),
              ],
            );
          },
        ),
        reduceMotion: true,
      ));

      expect(find.byType(AnimatedBar), findsOneWidget);
      expect(find.byType(RingGauge), findsOneWidget);
    });

    testWidgets('StaggeredListView renders every row', (tester) async {
      await tester.pumpWidget(harness(
        StaggeredListView(
          itemCount: 3,
          itemBuilder: (_, index) => Text('Row $index'),
        ),
      ));

      expect(find.text('Row 0'), findsOneWidget);
      expect(find.text('Row 2'), findsOneWidget);
      await tester.pumpAndSettle();
    });
  });

  group('runRefresh', () {
    testWidgets('shows a retryable snackbar and retries the action',
        (tester) async {
      var attempts = 0;
      await tester.pumpWidget(harness(
        Center(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => runRefresh(
                context,
                () async {
                  attempts++;
                  throw Exception('boom');
                },
              ),
              child: const Text('Refresh'),
            ),
          ),
        ),
      ));

      await tester.tap(find.text('Refresh'));
      await tester.pumpAndSettle();

      expect(find.text('Could not refresh. Please try again.'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
    });
  });
}
