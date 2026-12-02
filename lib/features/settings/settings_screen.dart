import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import '../backup/backup_tiles.dart';
import '../library/library_repository.dart';
import 'about_screen.dart';
import 'imported_copies_screen.dart';
import 'keep_screen_on_provider.dart';
import 'reading_defaults_provider.dart';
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
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: Tokens.space2),
        children: [
          _SectionTitle(l10n.settingsAppearance),
          _Labeled(
            label: l10n.themeLabel,
            child: SegmentedButton<ThemeMode>(
              segments: [
                ButtonSegment(
                  value: ThemeMode.system,
                  label: Text(l10n.themeSystem),
                ),
                ButtonSegment(
                  value: ThemeMode.light,
                  label: Text(l10n.themeLight),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  label: Text(l10n.themeDark),
                ),
              ],
              selected: {ref.watch(themeModeProvider)},
              // ref.read, not ref.watch, inside callbacks (PLAN.md, rule 5).
              onSelectionChanged: (selection) =>
                  ref.read(themeModeProvider.notifier).set(selection.single),
            ),
          ),
          _SectionTitle(l10n.settingsReading),
          _Labeled(
            label: l10n.defaultModeLabel,
            child: SegmentedButton<ScrollMode>(
              segments: [
                ButtonSegment(
                  value: ScrollMode.continuous,
                  label: Text(l10n.defaultModeScroll),
                ),
                ButtonSegment(
                  value: ScrollMode.paged,
                  label: Text(l10n.defaultModePaged),
                ),
              ],
              selected: {ref.watch(defaultModeProvider)},
              onSelectionChanged: (selection) =>
                  ref.read(defaultModeProvider.notifier).set(selection.single),
            ),
          ),
          _Labeled(
            label: l10n.defaultFitLabel,
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: true, label: Text(l10n.defaultFitWidth)),
                ButtonSegment(value: false, label: Text(l10n.defaultFitPage)),
              ],
              selected: {ref.watch(defaultFitWidthProvider)},
              onSelectionChanged: (selection) => ref
                  .read(defaultFitWidthProvider.notifier)
                  .set(selection.single),
            ),
          ),
          SwitchListTile(
            title: Text(l10n.keepScreenOnLabel),
            value: ref.watch(keepScreenOnProvider),
            onChanged: ref.read(keepScreenOnProvider.notifier).set,
          ),
          _SectionTitle(l10n.settingsLibrary),
          ListTile(
            leading: const Icon(Icons.history),
            title: Text(l10n.clearRecentTitle),
            subtitle: Text(l10n.clearRecentSubtitle),
            onTap: _confirmClearRecent,
          ),
          ListTile(
            leading: const Icon(Icons.file_copy_outlined),
            title: Text(l10n.importedCopiesTitle),
            subtitle: Text(l10n.importedCopiesSubtitle),
            onTap: () => _push(const ImportedCopiesScreen()),
          ),
          const BackupTiles(),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(l10n.aboutTitle),
            onTap: () => _push(const AboutScreen()),
          ),
          if (kDebugMode) ...[
            _SectionTitle(l10n.debugSectionTitle),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Tokens.space4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _push(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _confirmClearRecent() async {
    final l10n = AppLocalizations.of(context);
    final library = ref.read(libraryRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.clearRecentConfirmTitle),
        content: Text(l10n.clearRecentConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.clearRecentConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await library.clearRecent();
    messenger.showSnackBar(SnackBar(content: Text(l10n.recentCleared)));
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Tokens.space4,
        Tokens.space6,
        Tokens.space4,
        Tokens.space2,
      ),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

/// A small label above a control that doesn't fit in a ListTile.
class _Labeled extends StatelessWidget {
  const _Labeled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      Tokens.space4,
      Tokens.space2,
      Tokens.space4,
      Tokens.space2,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: Tokens.space2),
        SizedBox(width: double.infinity, child: child),
      ],
    ),
  );
}

class _BrokenWidget extends StatelessWidget {
  const _BrokenWidget();

  @override
  Widget build(BuildContext context) => throw StateError('Test build error');
}
