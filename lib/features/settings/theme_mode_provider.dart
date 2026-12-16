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

/// Black backgrounds while the theme is dark (the Theme sheet).
class BlackBackgroundsNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsStoreProvider).blackBackgrounds;

  Future<void> set(bool value) async {
    state = value;
    await ref.read(settingsStoreProvider).setBlackBackgrounds(value);
  }
}

final blackBackgroundsProvider =
    NotifierProvider<BlackBackgroundsNotifier, bool>(
      BlackBackgroundsNotifier.new,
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

/// Desk blotter's leather (the Style sheet, with Desk blotter chosen).
class LeatherNotifier extends Notifier<Leather> {
  @override
  Leather build() => ref.watch(settingsStoreProvider).leather;

  Future<void> set(Leather leather) async {
    state = leather;
    await ref.read(settingsStoreProvider).setLeather(leather);
  }
}

final leatherProvider = NotifierProvider<LeatherNotifier, Leather>(
  LeatherNotifier.new,
);

/// The Material style's colour (the Style sheet, with Material chosen).
class MaterialColourNotifier extends Notifier<MaterialColour> {
  @override
  MaterialColour build() => ref.watch(settingsStoreProvider).materialColour;

  Future<void> set(MaterialColour colour) async {
    state = colour;
    await ref.read(settingsStoreProvider).setMaterialColour(colour);
  }
}

final materialColourProvider =
    NotifierProvider<MaterialColourNotifier, MaterialColour>(
      MaterialColourNotifier.new,
    );

/// How that colour becomes a palette.
class MaterialSchemeNotifier extends Notifier<MaterialScheme> {
  @override
  MaterialScheme build() => ref.watch(settingsStoreProvider).materialScheme;

  Future<void> set(MaterialScheme scheme) async {
    state = scheme;
    await ref.read(settingsStoreProvider).setMaterialScheme(scheme);
  }
}

final materialSchemeProvider =
    NotifierProvider<MaterialSchemeNotifier, MaterialScheme>(
      MaterialSchemeNotifier.new,
    );
