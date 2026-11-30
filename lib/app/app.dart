import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/library/home_screen.dart';
import '../features/settings/theme_mode_provider.dart';
import '../l10n/app_localizations.dart';
import 'theme/app_theme.dart';

class XPdfApp extends ConsumerWidget {
  const XPdfApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
      home: const HomeScreen(),
    );
  }
}
