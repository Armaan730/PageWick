import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/page_colour.dart';
import '../../app/readable_width.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import '../backup/backup_tiles.dart';
import '../earlier_versions/earlier_versions_screen.dart';
import '../library/library_repository.dart';
import '../reader/page_colour_sheet.dart' show pageColourName;
import '../updates/update_ui.dart';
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
        padding: readableInsets(
          context,
          const EdgeInsets.symmetric(vertical: Tokens.space2),
        ),
        children: [
          _SectionTitle(l10n.settingsAppearance),
          _Labeled(label: l10n.styleLabel, child: const _StylePicker()),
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
          _Labeled(
            label: l10n.pageColourTitle,
            child: SegmentedButton<PageColour>(
              segments: [
                for (final colour in PageColour.values)
                  ButtonSegment(
                    value: colour,
                    label: Text(pageColourName(l10n, colour)),
                  ),
              ],
              selected: {ref.watch(pageColourProvider)},
              onSelectionChanged: (selection) =>
                  ref.read(pageColourProvider.notifier).set(selection.single),
            ),
          ),
          SwitchListTile(
            title: Text(l10n.twoPagesLabel),
            subtitle: Text(l10n.twoPagesSubtitle),
            value: ref.watch(twoPagesProvider),
            onChanged: ref.read(twoPagesProvider.notifier).set,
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
          ListTile(
            leading: const Icon(Icons.history),
            title: Text(l10n.earlierVersionsSettings),
            subtitle: Text(l10n.earlierVersionsSettingsSubtitle),
            onTap: () => _push(const EarlierVersionsScreen()),
          ),
          const BackupTiles(),
          UpdateSettings(title: _SectionTitle(l10n.updatesSectionTitle)),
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

/// Desk blotter or Material, each shown as a small preview drawn with its
/// real colours in the current light or dark mode.
class _StylePicker extends ConsumerWidget {
  const _StylePicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final selected = ref.watch(appStyleProvider);
    return Row(
      children: [
        for (final (style, label) in [
          (AppStyle.blotter, l10n.styleBlotter),
          (AppStyle.material, l10n.styleMaterial),
        ]) ...[
          if (style != AppStyle.blotter) const SizedBox(width: Tokens.space3),
          Expanded(
            child: _StyleOption(
              style: style,
              label: label,
              selected: style == selected,
              onTap: () => ref.read(appStyleProvider.notifier).set(style),
            ),
          ),
        ],
      ],
    );
  }
}

class _StyleOption extends StatelessWidget {
  const _StyleOption({
    required this.style,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final AppStyle style;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final current = Theme.of(context);
    final preview = buildTheme(style, current.brightness);
    final scheme = preview.colorScheme;
    final decor = preview.extension<PageWickDecor>()!;
    final radius = BorderRadius.circular(Tokens.blotterRadius);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              height: 88,
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: radius,
                border: Border.all(
                  color: selected
                      ? current.colorScheme.primary
                      : current.colorScheme.outlineVariant,
                  width: selected ? 2 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: _MiniScreen(scheme: scheme, decor: decor, theme: preview),
            ),
            const SizedBox(height: Tokens.space2),
            Text(
              label,
              style: current.textTheme.labelLarge?.copyWith(
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A few strokes of the style: its top bar, a list row with a
/// reading-progress line, and the tab bar with the selected tab's mark.
class _MiniScreen extends StatelessWidget {
  const _MiniScreen({
    required this.scheme,
    required this.decor,
    required this.theme,
  });

  final ColorScheme scheme;
  final PageWickDecor decor;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    Widget bar(double width, Color color, {double height = 4}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(height / 2),
      ),
    );
    final barColor = theme.appBarTheme.backgroundColor ?? scheme.surface;
    final onBar = theme.appBarTheme.foregroundColor ?? scheme.onSurface;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: barColor,
          padding: const EdgeInsets.fromLTRB(
            Tokens.space2,
            Tokens.space2,
            Tokens.space2,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppLocalizations.of(context).appTitle,
                maxLines: 1,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontFamily: theme.textTheme.titleLarge?.fontFamily,
                  color: onBar,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(Tokens.space2),
            child: Row(
              children: [
                Container(
                  width: 14,
                  height: 20,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLowest,
                    border: Border.all(color: decor.thumbnailBorder),
                    borderRadius: BorderRadius.circular(
                      decor.thumbnailRadius / 2,
                    ),
                  ),
                ),
                const SizedBox(width: Tokens.space2),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      bar(48, scheme.onSurface.withValues(alpha: 0.7)),
                      const SizedBox(height: Tokens.space1),
                      Stack(
                        children: [
                          bar(double.infinity, decor.progressTrack, height: 2),
                          bar(22, decor.progressFill, height: 2),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        // Home's tab bar, with the selected tab's pill.
        Container(
          height: 10,
          color: decor.barBackground,
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsetsDirectional.only(start: Tokens.space2),
          child: bar(14, decor.tabPill, height: 6),
        ),
      ],
    );
  }
}

class _BrokenWidget extends StatelessWidget {
  const _BrokenWidget();

  @override
  Widget build(BuildContext context) => throw StateError('Test build error');
}
