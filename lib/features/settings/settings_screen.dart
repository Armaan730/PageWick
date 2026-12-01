import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import 'keep_screen_on_provider.dart';
import 'theme_mode_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  // Debug only: when true, the next build throws, to test the error screen.
  bool _breakBuild = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final themeMode = ref.watch(themeModeProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.all(Tokens.space4),
        children: [
          Text(l10n.themeLabel, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: Tokens.space2),
          SegmentedButton<ThemeMode>(
            segments: [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text(l10n.themeSystem),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text(l10n.themeLight),
              ),
              ButtonSegment(value: ThemeMode.dark, label: Text(l10n.themeDark)),
            ],
            selected: {themeMode},
            // ref.read, not ref.watch, inside callbacks (PLAN.md, rule 5).
            onSelectionChanged: (selection) =>
                ref.read(themeModeProvider.notifier).set(selection.single),
          ),
          const SizedBox(height: Tokens.space4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.keepScreenOnLabel),
            value: ref.watch(keepScreenOnProvider),
            onChanged: ref.read(keepScreenOnProvider.notifier).set,
          ),
          if (kDebugMode) ...[
            const SizedBox(height: Tokens.space8),
            Text(
              l10n.debugSectionTitle,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: Tokens.space2),
            OutlinedButton(
              onPressed: () => setState(() => _breakBuild = true),
              child: Text(l10n.debugThrowBuildError),
            ),
            if (_breakBuild) const _BrokenWidget(),
            const SizedBox(height: Tokens.space2),
            OutlinedButton(
              onPressed: () {
                // Nobody awaits this Future, so its error reaches
                // PlatformDispatcher.onError in main.dart.
                Future<void>.error(StateError('Test async error'));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.debugAsyncErrorThrown)),
                );
              },
              child: Text(l10n.debugThrowAsyncError),
            ),
          ],
        ],
      ),
    );
  }
}

class _BrokenWidget extends StatelessWidget {
  const _BrokenWidget();

  @override
  Widget build(BuildContext context) => throw StateError('Test build error');
}
