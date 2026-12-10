import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/profile.dart';

/// Owns the first-run onboarding lifecycle.
///
/// [ProfileController] remembers whether onboarding finished and the display
/// name; this controller owns the replay flag so the flow can be shown again
/// from About without touching the profile or the database. Keeping the flag
/// separate means "completed" and "show the flow" can differ during a replay.
class OnboardingController extends ChangeNotifier {
  static const _showKey = 'onboarding_show';
  static const _completedKey = 'onboarding_completed';

  final ProfileController profile;

  bool _show = false;
  bool _completed = false;

  OnboardingController({required this.profile});

  bool get showOnboarding => _show;
  bool get completed => _completed;

  /// Reads both flags. First run shows the flow when neither the profile nor
  /// the onboarding flag says it was finished; a previous interrupted run
  /// leaves the show flag true (or absent) and therefore shows again.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final completed = prefs.getBool(_completedKey) ?? false;
    final show = prefs.getBool(_showKey);
    _completed = completed;
    _show = show ?? (!completed && !profile.onboarded);
    notifyListeners();
  }

  /// Marks onboarding complete, persists the flag and stores the display name.
  Future<void> finish({required String name}) async {
    _show = false;
    _completed = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_showKey, false);
    await prefs.setBool(_completedKey, true);
    await profile.completeOnboarding(name);
  }

  /// Shows the flow again without erasing the completed flag. The profile
  /// name is kept unless the user types a new one on the final step.
  Future<void> replay() async {
    _show = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_showKey, true);
  }
}
