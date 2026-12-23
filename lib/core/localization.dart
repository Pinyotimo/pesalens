import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'strings/strings_en.dart';
import 'strings/strings_sw.dart';

/// The app's language choice, persisted in SharedPreferences.
///
/// English is the default. Swahili is available for the onboarding, Home,
/// navigation and Settings surfaces first; data such as transaction categories
/// and merchant names stay exactly as the user (or M-Pesa) wrote them.
class LanguageController extends ChangeNotifier {
  static const _key = 'app_language';
  static const english = 'en';
  static const swahili = 'sw';

  /// Off until a fluent speaker has reviewed the Swahili strings: it hides the
  /// language pickers and ignores a previously saved choice.
  static bool offerSwahili = false;

  String _language = english;

  String get language => _language;
  bool get isSwahili => _language == swahili;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    if (saved == english || (saved == swahili && offerSwahili)) {
      _language = saved!;
    }
    notifyListeners();
  }

  Future<void> setLanguage(String code) async {
    if (code != _language && (code == english || code == swahili)) {
      _language = code;
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, _language);
    }
  }
}

/// Provides the language controller to the widget tree.
class LocalizationScope extends InheritedNotifier<LanguageController> {
  const LocalizationScope({
    super.key,
    required LanguageController notifier,
    required super.child,
  }) : super(notifier: notifier);

  static LanguageController of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<LocalizationScope>();
    return scope?.notifier ?? LanguageController();
  }
}

/// Localised strings for the English and Swahili surfaces.
///
/// Keys are stable; the maps are the only copy of user-visible copy. Missing
/// keys fall back to the key itself so a new screen can be added incrementally.
class AppStrings {
  const AppStrings(this._map, [this._isSwahili = false]);

  final Map<String, String> _map;
  final bool _isSwahili;

  String t(String key) => _map[key] ?? key;

  String f(String key, [Map<String, String> args = const {}]) {
    var value = t(key);
    args.forEach((name, replacement) {
      value = value.replaceAll('{$name}', replacement);
    });
    return value;
  }

  String pf(int n, String oneKey, String manyKey,
      [Map<String, String> args = const {}]) {
    return f(n == 1 ? oneKey : manyKey, args);
  }

  static AppStrings of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<LocalizationScope>();
    if (scope == null) return const AppStrings(englishStrings, false);
    final code = scope.notifier?.language ?? LanguageController.english;
    return AppStrings(
      code == LanguageController.swahili ? swahiliStrings : englishStrings,
      code == LanguageController.swahili,
    );
  }

  String get greeting {
    final h = DateTime.now().hour;
    final key = h < 12
        ? 'home.goodMorning'
        : h < 17
            ? 'home.goodAfternoon'
            : h < 21
                ? 'home.goodEvening'
                : 'home.goodNight';
    return t(key);
  }

  String monthName(DateTime date) {
    const swahili = <String>[
      'Januari',
      'Machwa',
      'Marachi',
      'Aprili',
      'Mayi',
      'Jun',
      'Julili',
      'Agosti',
      'Septemba',
      'Oktoba',
      'Novemba',
      'Desemba',
    ];
    const english = <String>[
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return (isSwahili ? swahili : english)[date.month - 1];
  }

  bool get isSwahili => _isSwahili;

  List<String> get welcomeTitles =>
      [for (var i = 0; i < 4; i++) t('welcome.title$i')];

  List<String> get welcomeSubtitles =>
      [for (var i = 0; i < 4; i++) t('welcome.subtitle$i')];

  List<WhyItem> get whyItems => [
        WhyItem(
          Icons.phone_iphone_rounded,
          t('why.item0.title'),
          t('why.item0.detail'),
        ),
        WhyItem(
          Icons.lock_outline_rounded,
          t('why.item1.title'),
          t('why.item1.detail'),
        ),
        WhyItem(
          Icons.offline_bolt_rounded,
          t('why.item2.title'),
          t('why.item2.detail'),
        ),
        WhyItem(
          Icons.flag_rounded,
          t('why.item3.title'),
          t('why.item3.detail'),
        ),
      ];

  String get whyHeading => t('why.heading');
  String get whySubtitle => t('why.subtitle');
}

class WhyItem {
  const WhyItem(this.icon, this.title, this.detail);
  final IconData icon;
  final String title;
  final String detail;
}
