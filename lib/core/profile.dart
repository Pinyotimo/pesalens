import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The user's display name and whether they have finished the welcome flow.
class ProfileController extends ChangeNotifier {
  static const _nameKey = 'user_name';
  static const _doneKey = 'onboarded';

  String _name = '';
  bool _onboarded = false;

  String get name => _name;
  bool get onboarded => _onboarded;

  String get initials {
    final parts = _name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return 'M';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  String get firstName => _name.trim().split(RegExp(r'\s+')).first;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _name = p.getString(_nameKey) ?? '';
    _onboarded = p.getBool(_doneKey) ?? false;
    notifyListeners();
  }

  Future<void> setName(String n) async {
    _name = n.trim();
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setString(_nameKey, _name);
  }

  Future<void> completeOnboarding(String name) async {
    _onboarded = true;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_doneKey, true);
    await setName(name);
  }
}
