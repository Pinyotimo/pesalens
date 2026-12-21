import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/features/settings/backup_passphrase_dialogs.dart';

Future<NewPassphrase?> _open(WidgetTester tester) async {
  NewPassphrase? result;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async => result = await askNewPassphrase(context),
          child: const Text('go'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('short and mismatched passphrases are refused', (tester) async {
    await _open(tester);
    await tester.enterText(find.byKey(const ValueKey('passphrase')), 'short');
    await tester.tap(find.byKey(const ValueKey('encrypt')));
    await tester.pump();
    expect(find.textContaining('at least 8'), findsOneWidget);

    await tester.enterText(
        find.byKey(const ValueKey('passphrase')), 'long enough pass');
    await tester.enterText(
        find.byKey(const ValueKey('passphrase-confirm')), 'different pass');
    await tester.tap(find.byKey(const ValueKey('encrypt')));
    await tester.pump();
    expect(find.textContaining('do not match'), findsOneWidget);
  });

  testWidgets('a matching passphrase is returned', (tester) async {
    NewPassphrase? got;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => got = await askNewPassphrase(context),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('passphrase')), 'long enough pass');
    await tester.enterText(
        find.byKey(const ValueKey('passphrase-confirm')), 'long enough pass');
    await tester.tap(find.byKey(const ValueKey('encrypt')));
    await tester.pumpAndSettle();
    expect(got!.choice, PassphraseChoice.encrypt);
    expect(got!.passphrase, 'long enough pass');
  });

  testWidgets('"No passphrase" exports unencrypted and cancel aborts',
      (tester) async {
    NewPassphrase? got;
    Future<void> run(String button) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => got = await askNewPassphrase(context),
              child: const Text('go'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
    }

    await run('No passphrase');
    expect(got!.choice, PassphraseChoice.none);
    expect(got!.passphrase, isNull);
    await run('Cancel');
    expect(got!.choice, PassphraseChoice.cancel);
  });

  testWidgets('unlock dialog returns the typed passphrase', (tester) async {
    String? got;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async =>
                got = await askPassphrase(context, error: 'Wrong passphrase.'),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Wrong passphrase.'), findsOneWidget);
    await tester.enterText(
        find.byKey(const ValueKey('passphrase')), 'secret pass');
    await tester.tap(find.byKey(const ValueKey('unlock')));
    await tester.pumpAndSettle();
    expect(got, 'secret pass');
  });
}
