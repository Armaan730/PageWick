import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/large_app_bar.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/readable_width.dart';
import '../../app/theme/page_colour.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/on_windows.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import '../backup/backup_tiles.dart';
import '../earlier_versions/earlier_versions_screen.dart';
import '../library/folder_view.dart' show formatBytes;
import '../library/library_repository.dart';
import '../reader/page_colour_sheet.dart';
import '../updates/update_ui.dart';
import 'about_screen.dart';
import 'imported_copies.dart';
import 'imported_copies_screen.dart';
import 'keep_screen_on_provider.dart';
import 'reading_defaults_provider.dart';
import 'settings_group.dart';
import 'settings_sheets.dart';
import 'theme_mode_provider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: titleAppBar(context, AppLocalizations.of(context).settingsTitle),
    body: SettingsList(
      padding: readableInsets(
        context,
        const EdgeInsets.only(bottom: Tokens.space6),
      ),
    ),
  );
}

/// Every setting. The Windows library shows it in its own window.
class SettingsList extends ConsumerStatefulWidget {
  const SettingsList({super.key, required this.padding});

  final EdgeInsets padding;

  @override
  ConsumerState<SettingsList> createState() => _SettingsListState();
}

class _SettingsListState extends ConsumerState<SettingsList> {
  // Debug only: when true, the next build throws, to test the error screen.
  bool _breakBuild = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: widget.padding,
      children: [
        SettingsGroup(
          title: l10n.settingsAppearance,
          badge: BadgeShape.cookie,
          children: onWindows
              ? _windowsAppearance(l10n)
              : [
                  SettingsRow(
                    icon: Icons.palette_outlined,
                    title: l10n.styleLabel,
                    value: styleSummary(
                      l10n,
                      ref.watch(appStyleProvider),
                      ref.watch(expressiveColourProvider),
                    ),
                    onTap: () => showStyleSheet(context),
                  ),
                  SettingsRow(
                    icon: Icons.brightness_6_outlined,
                    title: l10n.themeLabel,
                    value: themeSummary(
                      l10n,
                      ref.watch(themeModeProvider),
                      black: ref.watch(blackBackgroundsProvider),
                    ),
                    onTap: () => showThemeSheet(context),
                  ),
                ],
        ),
        SettingsGroup(
          title: l10n.settingsReading,
          children: [
            if (onWindows)
              ..._windowsReading(l10n)
            else ...[
              SettingsRow(
                icon: Icons.menu_book_outlined,
                title: l10n.pdfsOpenWith,
                value: openWithSummary(
                  l10n,
                  mode: ref.watch(defaultModeProvider),
                  fitWidth: ref.watch(defaultFitWidthProvider),
                ),
                onTap: () => showOpenWithSheet(context),
              ),
              SettingsRow(
                icon: Icons.contrast,
                title: l10n.pageColourTitle,
                value: pageColourName(l10n, ref.watch(pageColourProvider)),
                onTap: () => showPageColourSheet(context),
              ),
            ],
            SettingsSwitch(
              icon: Icons.auto_stories_outlined,
              title: l10n.twoPagesLabel,
              subtitle: onWindows
                  ? l10n.windowTwoPagesNote
                  : l10n.twoPagesSubtitle,
              value: ref.watch(twoPagesProvider),
              // ref.read, not ref.watch, inside callbacks (PLAN.md, rule 5).
              onChanged: ref.read(twoPagesProvider.notifier).set,
            ),
            SettingsSwitch(
              icon: Icons.brightness_high_outlined,
              title: l10n.keepScreenOnLabel,
              value: ref.watch(keepScreenOnProvider),
              onChanged: ref.read(keepScreenOnProvider.notifier).set,
            ),
          ],
        ),
        SettingsGroup(
          title: l10n.settingsLibrary,
          badge: BadgeShape.circle,
          children: [
            SettingsRow(
              icon: Icons.file_copy_outlined,
              title: l10n.importedCopiesTitle,
              value: _space(
                l10n,
                ref
                    .watch(importedCopiesProvider)
                    .value
                    ?.map((copy) => copy.sizeBytes),
              ),
              onTap: () => _push(const ImportedCopiesScreen()),
            ),
            SettingsRow(
              icon: Icons.history,
              title: l10n.earlierVersionsSettings,
              value: _space(
                l10n,
                ref
                    .watch(earlierVersionsProvider)
                    .value
                    ?.map((version) => version.sizeBytes),
              ),
              onTap: () => _push(const EarlierVersionsScreen()),
            ),
            SettingsRow(
              icon: Icons.playlist_remove,
              title: l10n.clearRecentTitle,
              onTap: _confirmClearRecent,
            ),
          ],
        ),
        const BackupSettings(),
        UpdateSettings(
          about: SettingsRow(
            icon: Icons.info_outline,
            title: l10n.settingsAbout,
            onTap: () => _push(const AboutScreen()),
          ),
        ),
        if (kDebugMode) ...[
          const SizedBox(height: Tokens.space6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Tokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
            ),
          ),
        ],
      ],
    );
  }

  /// On Windows a choice is made on its row, without a sheet. The look is
  /// Windows' own, so only its accent can be another colour.
  List<Widget> _windowsAppearance(AppLocalizations l10n) => [
    SettingsChoice(
      icon: Icons.brightness_6_outlined,
      title: l10n.themeLabel,
      subtitle: l10n.windowThemeNote,
      choices: [
        (ThemeMode.system, l10n.windowThemeSystem),
        (ThemeMode.light, l10n.themeLight),
        (ThemeMode.dark, l10n.themeDark),
      ],
      chosen: ref.watch(themeModeProvider),
      onChosen: ref.read(themeModeProvider.notifier).set,
    ),
    SettingsChoice<ExpressiveColour?>(
      icon: Icons.palette_outlined,
      title: l10n.windowAccent,
      subtitle: l10n.windowAccentNote,
      choices: [
        (null, l10n.windowAccentSystem),
        for (final colour in ExpressiveColour.values)
          (colour, expressiveColourName(l10n, colour)),
      ],
      chosen: ref.watch(accentProvider),
      onChosen: ref.read(accentProvider.notifier).set,
    ),
  ];

  List<Widget> _windowsReading(AppLocalizations l10n) {
    final mode = ref.watch(defaultModeProvider);
    final fitWidth = ref.watch(defaultFitWidthProvider);
    // One page always shows the whole page.
    const onePage = (ScrollMode.paged, false);
    return [
      SettingsChoice(
        icon: Icons.menu_book_outlined,
        title: l10n.pdfsOpenWith,
        subtitle: l10n.openWithNote,
        choices: [
          for (final (mode, fitWidth) in const [
            (ScrollMode.continuous, true),
            (ScrollMode.continuous, false),
            onePage,
          ])
            (
              (mode, fitWidth),
              openWithSummary(l10n, mode: mode, fitWidth: fitWidth),
            ),
        ],
        chosen: mode == ScrollMode.paged ? onePage : (mode, fitWidth),
        onChosen: (choice) {
          ref.read(defaultModeProvider.notifier).set(choice.$1);
          if (choice != onePage) {
            ref.read(defaultFitWidthProvider.notifier).set(choice.$2);
          }
        },
      ),
      SettingsChoice(
        icon: Icons.contrast,
        title: l10n.pageColourTitle,
        subtitle: l10n.windowPageColourNote,
        choices: [
          for (final colour in PageColour.values)
            (colour, pageColourName(l10n, colour)),
        ],
        chosen: ref.watch(pageColourProvider),
        onChosen: ref.read(pageColourProvider.notifier).set,
      ),
    ];
  }

  /// How much space the files take together, "None" if there are none, or
  /// nothing until they've been counted.
  String? _space(AppLocalizations l10n, Iterable<int>? sizes) =>
      switch (sizes) {
        null => null,
        _ when sizes.isEmpty => l10n.settingsNone,
        _ => formatBytes(sizes.fold(0, (sum, size) => sum + size)),
      };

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

class _BrokenWidget extends StatelessWidget {
  const _BrokenWidget();

  @override
  Widget build(BuildContext context) => throw StateError('Test build error');
}
