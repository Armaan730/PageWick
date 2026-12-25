import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/parts/floating_panel.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/settings_store.dart';
import '../../l10n/app_localizations.dart';
import '../library/folder_view.dart' show formatBytes;
import '../settings/about_screen.dart' show packageInfoProvider;
import '../settings/settings_group.dart';
import '../tools/tool_sheets.dart';
import 'app_release.dart';
import 'update_controller.dart';

/// Sits at the top of the home screen. On the first launch it asks whether
/// to check for updates; afterwards it shows the "Update available" bar.
class UpdateArea extends ConsumerStatefulWidget {
  const UpdateArea({super.key});

  @override
  ConsumerState<UpdateArea> createState() => _UpdateAreaState();
}

class _UpdateAreaState extends ConsumerState<UpdateArea> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (!mounted || !ref.read(updaterConfigProvider).enabled) return;
    if (ref.read(updateChecksProvider) == null) {
      final yes = await showUpdateQuestion(context);
      if (!mounted) return;
      // Closing the question without an answer counts as no.
      await ref.read(updateChecksProvider.notifier).set(yes ?? false);
    }
    await ref.read(updateControllerProvider.notifier).start();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(updateControllerProvider);
    final release = state.release;
    final l10n = AppLocalizations.of(context);
    return AnimatedSize(
      duration: Tokens.barSlide,
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: release == null || !state.showBanner
          ? const SizedBox(width: double.infinity)
          : MaterialBanner(
              content: Text(l10n.updateBanner(release.version)),
              leading: const Icon(Icons.system_update_outlined),
              actions: [
                TextButton(
                  onPressed: ref
                      .read(updateControllerProvider.notifier)
                      .dismissBanner,
                  child: Text(l10n.updateBannerLater),
                ),
                TextButton(
                  onPressed: () => showUpdateSheet(context),
                  child: Text(l10n.updateBannerShow),
                ),
              ],
            ),
    );
  }
}

/// "Check for updates?", asked once on the first launch.
Future<bool?> showUpdateQuestion(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.system_update_outlined),
      title: Text(l10n.updatePromptTitle),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.updatePromptBody),
            const SizedBox(height: Tokens.space3),
            Text(l10n.updatePromptLater),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.updatePromptNo),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.updatePromptYes),
        ),
      ],
    ),
  );
}

/// The release, its notes, and the button that downloads and installs it.
Future<void> showUpdateSheet(BuildContext context) =>
    PageWickDecor.of(context).floatingBars
    ? showFloatingSheet<void>(
        context,
        // Where the other sheet has its handle.
        builder: (_) => const Padding(
          padding: EdgeInsets.only(top: Tokens.space6),
          child: _UpdateSheet(),
        ),
      )
    : showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => const _UpdateSheet(),
      );

class _UpdateSheet extends ConsumerWidget {
  const _UpdateSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(updateControllerProvider);
    final release = state.release;
    if (release == null) return const SizedBox.shrink();
    final height = MediaQuery.sizeOf(context).height;
    final about = [
      Text(
        l10n.updateSheetTitle(release.version),
        style: theme.textTheme.headlineSmall,
      ),
      const SizedBox(height: Tokens.space1),
      Text(
        l10n.updateSize(formatBytes(release.apkSize)),
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      if (release.notes.isNotEmpty) ...[
        const SizedBox(height: Tokens.space6),
        Text(l10n.updateWhatsNew, style: theme.textTheme.titleMedium),
        const SizedBox(height: Tokens.space2),
        ReleaseNotes(release.notes),
      ],
    ];
    final actions = [
      _Action(state: state, release: release),
      const SizedBox(height: Tokens.space2),
      TextButton(
        onPressed: () => _openPage(context, release.pageUrl),
        child: Text(l10n.updateOpenReleasePage),
      ),
    ];
    const sides = EdgeInsets.symmetric(horizontal: Tokens.space6);
    // The buttons stay below the notes, however long they are; on a short
    // screen (a phone on its side) everything scrolls together instead.
    final pinned = height >= 560;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: height * 0.8),
        child: pinned
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      padding: sides.copyWith(bottom: Tokens.space4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: about,
                      ),
                    ),
                  ),
                  Divider(height: 1, color: theme.colorScheme.outlineVariant),
                  Padding(
                    padding: sides.copyWith(
                      top: Tokens.space4,
                      bottom: Tokens.space4,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: actions,
                    ),
                  ),
                ],
              )
            : SingleChildScrollView(
                padding: sides.copyWith(bottom: Tokens.space6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...about,
                    const SizedBox(height: Tokens.space6),
                    ...actions,
                  ],
                ),
              ),
      ),
    );
  }
}

/// A release's notes: headings, bullet points with their lines kept clear of
/// the bullet, and room between them.
class ReleaseNotes extends StatelessWidget {
  const ReleaseNotes(this.notes, {super.key});

  final String notes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.45);
    final soft = theme.colorScheme.onSurfaceVariant;
    InlineSpan rich(String text) => TextSpan(
      children: [
        for (final s in noteSpans(text))
          TextSpan(
            text: s.text,
            style: TextStyle(
              fontWeight: s.bold ? FontWeight.w600 : null,
              fontStyle: s.italic ? FontStyle.italic : null,
            ),
          ),
      ],
    );
    final blocks = noteBlocks(notes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, block) in blocks.indexed)
          Padding(
            padding: EdgeInsets.only(
              top: i == 0
                  ? 0
                  : block.kind == NoteKind.heading
                  ? Tokens.space6
                  : Tokens.space2,
            ),
            child: switch (block.kind) {
              NoteKind.heading => Semantics(
                header: true,
                child: Text.rich(
                  rich(block.text),
                  style: theme.textTheme.titleSmall,
                ),
              ),
              NoteKind.paragraph => Text.rich(
                rich(block.text),
                style: body?.copyWith(color: soft),
              ),
              NoteKind.bullet => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The dot sits on the first line, whatever the text size.
                  ExcludeSemantics(
                    child: SizedBox(
                      width: Tokens.space4,
                      child: Text('•', style: body?.copyWith(color: soft)),
                    ),
                  ),
                  Expanded(child: Text.rich(rich(block.text), style: body)),
                ],
              ),
            },
          ),
      ],
    );
  }
}

/// The main button, or progress, or what went wrong.
class _Action extends ConsumerWidget {
  const _Action({required this.state, required this.release});

  final UpdateState state;
  final AppRelease release;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final controller = ref.read(updateControllerProvider.notifier);
    Widget note(String text, {bool error = false}) => Padding(
      padding: const EdgeInsets.only(bottom: Tokens.space3),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: error ? theme.colorScheme.error : null,
        ),
      ),
    );
    return switch (state.step) {
      UpdateStep.downloading => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // At 100% the file is still being written and checked.
          LinearProgressIndicator(
            value: state.progress >= 1 ? null : state.progress,
          ),
          const SizedBox(height: Tokens.space2),
          Text(
            state.progress >= 1
                ? l10n.updateVerifying
                : l10n.updateDownloading((state.progress * 100).floor()),
          ),
        ],
      ),
      UpdateStep.installing => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LinearProgressIndicator(),
          const SizedBox(height: Tokens.space2),
          Text(l10n.updateInstalling),
        ],
      ),
      UpdateStep.needsPermission => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          note(l10n.updatePermissionBody),
          FilledButton(
            onPressed: controller.allowInstalls,
            child: Text(l10n.updatePermissionAllow),
          ),
        ],
      ),
      UpdateStep.failed => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          note(_failureText(l10n, state.failure), error: true),
          // A copy signed by someone else can't be updated from here.
          if (state.failure != UpdateFailure.conflict)
            FilledButton(
              onPressed: controller.downloadAndInstall,
              child: Text(l10n.updateDownloadInstall),
            ),
        ],
      ),
      _ => FilledButton(
        onPressed: controller.downloadAndInstall,
        child: Text(l10n.updateDownloadInstall),
      ),
    };
  }
}

String _failureText(AppLocalizations l10n, UpdateFailure? failure) =>
    switch (failure) {
      UpdateFailure.check => l10n.updatesCheckFailed,
      UpdateFailure.download => l10n.updateFailedDownload,
      UpdateFailure.corrupt => l10n.updateFailedCorrupt,
      UpdateFailure.conflict => l10n.updateFailedConflict,
      UpdateFailure.storage => l10n.updateFailedStorage,
      UpdateFailure.install || null => l10n.updateFailedInstall,
    };

/// The installed version's notes, from the CHANGELOG.md built into the app,
/// so they show offline and in every build. Null when it has none.
final whatsNewProvider = FutureProvider<({String version, String notes})?>((
  ref,
) async {
  final version = (await ref.watch(packageInfoProvider.future)).version;
  final notes = changelogSection(
    // Not rootBundle's cache: the provider keeps the result anyway.
    await rootBundle.loadString('CHANGELOG.md', cache: false),
    version,
  );
  return notes == null ? null : (version: version, notes: notes);
});

/// Settings' last group: automatic checks and "Check for updates" with when
/// it last asked (only in builds GitHub releases can update), what's new in
/// the installed version, and About.
class UpdateSettings extends ConsumerWidget {
  const UpdateSettings({super.key, required this.about});

  /// The row that opens About, drawn by Settings.
  final Widget about;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final config = ref.watch(updaterConfigProvider);
    final whatsNew = ref.watch(whatsNewProvider).value;
    final state = ref.watch(updateControllerProvider);
    final release = state.release;
    // Read on every rebuild: a check changes the state, and saves the time.
    final lastCheck = ref.read(settingsStoreProvider).lastUpdateCheck;
    final status = switch (state.step) {
      UpdateStep.checking => l10n.updatesChecking,
      UpdateStep.upToDate => l10n.updatesLatest(config.installedVersion),
      UpdateStep.failed when state.failure == UpdateFailure.check =>
        l10n.updatesCheckFailed,
      _ when release != null => l10n.updatesAvailableShort(release.version),
      // Nothing to report: when it last checked says enough.
      _ when lastCheck != null => null,
      _ => l10n.updatesInstalled(config.installedVersion),
    };
    return SettingsGroup(
      title: config.enabled || whatsNew != null
          ? l10n.settingsUpdatesAndAbout
          : l10n.aboutTitle,
      children: [
        if (config.enabled) ...[
          SwitchListTile(
            secondary: const SettingsIcon(Icons.update),
            title: Text(l10n.updatesAutoLabel),
            subtitle: Text(l10n.updatesAutoSubtitle),
            value: ref.watch(updateChecksProvider) ?? false,
            onChanged: ref.read(updateChecksProvider.notifier).set,
          ),
          SettingsRow(
            icon: Icons.system_update_outlined,
            title: l10n.updatesCheckNow,
            subtitle: [
              ?status,
              if (lastCheck != null && state.step != UpdateStep.checking)
                _lastChecked(
                  context,
                  lastCheck,
                  ref.read(updateClockProvider)(),
                ),
            ].join('\n'),
            enabled: !state.busy,
            onTap: () async {
              final controller = ref.read(updateControllerProvider.notifier);
              await controller.check();
              if (context.mounted &&
                  ref.read(updateControllerProvider).release != null) {
                await showUpdateSheet(context);
              }
            },
          ),
        ],
        if (whatsNew != null)
          SettingsRow(
            icon: Icons.new_releases_outlined,
            title: l10n.updateWhatsNew,
            value: whatsNew.version,
            onTap: () =>
                _showWhatsNew(context, whatsNew.version, whatsNew.notes),
          ),
        about,
      ],
    );
  }
}

/// "Last checked today at 10:24", "yesterday at …", or "on 3 Dec 2026".
String _lastChecked(BuildContext context, DateTime at, DateTime now) {
  final l10n = AppLocalizations.of(context);
  final locale = Localizations.localeOf(context).toLanguageTag();
  final time = DateFormat.jm(locale).format(at);
  // Rounded, so a day with a clock change still counts as one.
  final days =
      DateUtils.dateOnly(now).difference(DateUtils.dateOnly(at)).inHours / 24;
  return switch (days.round()) {
    0 => l10n.updatesCheckedToday(time),
    1 => l10n.updatesCheckedYesterday(time),
    _ => l10n.updatesCheckedOn(DateFormat.yMMMd(locale).format(at)),
  };
}

/// The installed version's notes, as the update sheet shows a new one's.
Future<void> _showWhatsNew(
  BuildContext context,
  String version,
  String notes,
) => PageWickDecor.of(context).floatingBars
    ? showToolSheet<void>(
        context,
        title: AppLocalizations.of(context).updatesWhatsNewTitle(version),
        children: (_) => [ReleaseNotes(notes)],
      )
    : showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.8,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                Tokens.space6,
                0,
                Tokens.space6,
                Tokens.space6,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    AppLocalizations.of(context).updatesWhatsNewTitle(version),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: Tokens.space4),
                  ReleaseNotes(notes),
                ],
              ),
            ),
          ),
        ),
      );

Future<void> _openPage(BuildContext context, Uri page) async {
  final messenger = ScaffoldMessenger.of(context);
  final message = AppLocalizations.of(context).linkCannotOpen;
  final opened = await launchUrl(
    page,
    mode: LaunchMode.externalApplication,
  ).catchError((Object _) => false);
  if (!opened) messenger.showSnackBar(SnackBar(content: Text(message)));
}
