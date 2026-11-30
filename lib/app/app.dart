import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/library/folder_listing.dart';
import '../features/library/home_screen.dart';
import '../features/library/storage_access.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/settings/theme_mode_provider.dart';
import '../l10n/app_localizations.dart';
import 'theme/app_theme.dart';

class XPdfApp extends ConsumerStatefulWidget {
  const XPdfApp({super.key});

  @override
  ConsumerState<XPdfApp> createState() => _XPdfAppState();
}

class _XPdfAppState extends ConsumerState<XPdfApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      // Back from the background: the user may have changed All files access
      // in system settings, or added PDFs with another app.
      onResume: () {
        ref.invalidate(storageAccessProvider);
        ref.invalidate(folderContentsProvider);
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      // Flutter 3.50: Material's own translations now come from material_ui,
      // not from the generated AppLocalizations.localizationsDelegates.
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: _home(),
    );
  }

  Widget _home() {
    if (ref.watch(onboardingDoneProvider)) return const HomeScreen();
    return switch (ref.watch(storageAccessProvider).value) {
      null => const Scaffold(), // still checking; lasts a few milliseconds
      true => const HomeScreen(), // already allowed, e.g. after a reinstall
      false => const OnboardingScreen(),
    };
  }
}
