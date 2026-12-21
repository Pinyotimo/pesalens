import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/strings/strings_en.dart';
import 'package:mpesa_planner/core/strings/strings_sw.dart';

void main() {
  test('English and Swahili define the same keys', () {
    final en = englishStrings.keys.toSet();
    final sw = swahiliStrings.keys.toSet();
    expect(en.difference(sw), isEmpty, reason: 'missing in Swahili');
    expect(sw.difference(en), isEmpty, reason: 'only in Swahili');
  });

  test('placeholders match between languages', () {
    final ph = RegExp(r'\{(\w+)\}');
    final bad = <String>[];
    for (final k in englishStrings.keys) {
      final sw = swahiliStrings[k];
      if (sw == null) continue;
      final a = ph.allMatches(englishStrings[k]!).map((m) => m[1]).toSet();
      final b = ph.allMatches(sw).map((m) => m[1]).toSet();
      if (a.length != b.length || !a.containsAll(b)) bad.add(k);
    }
    expect(bad, isEmpty);
  });
}
