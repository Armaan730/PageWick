import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../../core/storage/settings_store.dart';

/// The current theme mode. Widgets `watch` it; the settings screen calls
/// [ThemeModeNotifier.set] to change it, which also saves it to disk.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ref.watch(settingsStoreProvider).themeMode;

  Future<void> set(ThemeMode mode) async {
    state = mode; // updates the UI immediately
    await ref.read(settingsStoreProvider).setThemeMode(mode);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// The look: Desk blotter or Material (Settings → Appearance → Style).
class AppStyleNotifier extends Notifier<AppStyle> {
  @override
  AppStyle build() => ref.watch(settingsStoreProvider).appStyle;

  Future<void> set(AppStyle style) async {
    state = style;
    await ref.read(settingsStoreProvider).setAppStyle(style);
  }
}

final appStyleProvider = NotifierProvider<AppStyleNotifier, AppStyle>(
  AppStyleNotifier.new,
);
