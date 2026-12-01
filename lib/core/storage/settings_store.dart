import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Small user preferences, stored with shared_preferences.
/// Library data (documents, reading positions) lives in the database instead.
class SettingsStore {
  SettingsStore(this._prefs);

  final SharedPreferences _prefs;

  static const _themeModeKey = 'themeMode';

  ThemeMode get themeMode =>
      ThemeMode.values.asNameMap()[_prefs.getString(_themeModeKey)] ??
      ThemeMode.system;

  Future<void> setThemeMode(ThemeMode mode) =>
      _prefs.setString(_themeModeKey, mode.name);

  static const _onboardingDoneKey = 'onboardingDone';

  /// True once the user has answered the All files access screen,
  /// whether they allowed it or chose "Not now".
  bool get onboardingDone => _prefs.getBool(_onboardingDoneKey) ?? false;

  Future<void> setOnboardingDone() => _prefs.setBool(_onboardingDoneKey, true);

  static const _keepScreenOnKey = 'keepScreenOn';

  /// Keep the screen awake while a document is open. On by default.
  bool get keepScreenOn => _prefs.getBool(_keepScreenOnKey) ?? true;

  Future<void> setKeepScreenOn(bool value) =>
      _prefs.setBool(_keepScreenOnKey, value);
}

/// Created in `main()` and handed to Riverpod with `overrideWithValue`.
final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => throw UnimplementedError('Overridden in main()'),
);
