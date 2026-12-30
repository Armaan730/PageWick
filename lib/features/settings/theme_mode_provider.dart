import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../../app/theme/windows_accent.dart';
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

/// The look (Settings → Appearance → Style).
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

/// The Expressive style's colours (the Style sheet, with Expressive chosen).
class ExpressiveColourNotifier extends Notifier<ExpressiveColour> {
  @override
  ExpressiveColour build() => ref.watch(settingsStoreProvider).expressiveColour;

  Future<void> set(ExpressiveColour colour) async {
    state = colour;
    await ref.read(settingsStoreProvider).setExpressiveColour(colour);
  }
}

final expressiveColourProvider =
    NotifierProvider<ExpressiveColourNotifier, ExpressiveColour>(
      ExpressiveColourNotifier.new,
    );

/// How the Material colour becomes a palette.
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

/// The Windows app's accent colour (Settings → Accent colour); null for the
/// one set in Windows.
class AccentNotifier extends Notifier<ExpressiveColour?> {
  @override
  ExpressiveColour? build() => ref.watch(settingsStoreProvider).accent;

  Future<void> set(ExpressiveColour? colour) async {
    state = colour;
    await ref.read(settingsStoreProvider).setAccent(colour);
  }
}

final accentProvider = NotifierProvider<AccentNotifier, ExpressiveColour?>(
  AccentNotifier.new,
);

/// The accent set in Windows. `main` has it read from there; the app asks
/// again whenever its window is back in front.
final systemAccentProvider = Provider<WindowsAccent>((ref) => windowsBlue);

/// The accent the Windows app shows.
final windowsAccentProvider = Provider<WindowsAccent>(
  (ref) => switch (ref.watch(accentProvider)) {
    final colour? => (light: colour.light.primary, dark: colour.dark.primary),
    null => ref.watch(systemAccentProvider),
  },
);

/// Gives the window's title bar the app's colour. Does nothing in tests.
final paintTitleBarProvider =
    Provider<void Function(Color background, {required bool dark})>(
      (ref) => (_, {required dark}) {},
    );
