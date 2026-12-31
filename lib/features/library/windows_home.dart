import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/windows_parts.dart';
import '../../app/theme/tokens.dart';
import '../../app/windows_icons.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import '../reader/reader_screen.dart' show ReaderStart;
import 'home_cards.dart';
import 'home_screen.dart' show startNewPdf;
import 'home_tab.dart' show EmptyRecent, continueIndex;
import 'home_tools.dart';
import 'new_pdf_menu.dart' show NewPdf;
import 'pdf_table.dart' show pdfTitle;
import 'recent_list.dart' show openedAgo;

/// Home in the Windows library: the PDF to go on with, a few recent ones,
/// and the tools, all on cards. Favourites are in the list at the side.
class WindowsHome extends ConsumerWidget {
  const WindowsHome({
    super.key,
    required this.recent,
    required this.now,
    required this.onRemove,
    required this.onSeeAll,
    required this.onBrowseFolders,
  });

  /// Newest first.
  final List<Document> recent;
  final DateTime now;
  final void Function(Document) onRemove;
  final VoidCallback onSeeAll;
  final VoidCallback onBrowseFolders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final continueAt = continueIndex(ref, recent);
    final rest = [
      for (final (i, document) in recent.indexed)
        if (i != continueAt) document,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final columns = (constraints.maxWidth / (270 * scale)).floor().clamp(
          1,
          4,
        );
        // Two rows of recent ones in a window tall enough for the tools too.
        final shown = rest.take(
          constraints.maxHeight > 760 ? 2 * columns : columns,
        );
        return ListView(
          padding: const EdgeInsets.only(bottom: Tokens.space6),
          children: [
            if (recent.isEmpty)
              EmptyRecent(onBrowseFolders: onBrowseFolders)
            else ...[
              if (continueAt >= 0)
                _ContinueCard(
                  document: recent[continueAt],
                  now: now,
                  onRemove: onRemove,
                ),
              _Heading(
                l10n.tabRecent,
                end: TextButton(
                  onPressed: onSeeAll,
                  child: Text(
                    l10n.homeSeeAll,
                    semanticsLabel: l10n.homeSeeAllRecent,
                  ),
                ),
              ),
              if (rest.isEmpty)
                Text(
                  l10n.homeNoOtherRecent,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                )
              else
                _Cards(
                  columns: columns,
                  children: [
                    for (final document in shown)
                      _RecentCard(
                        key: ValueKey(document.hash),
                        document: document,
                        now: now,
                        onRemove: onRemove,
                      ),
                  ],
                ),
            ],
            _Heading(l10n.homeTools),
            _Cards(columns: columns, children: _tools(context, ref, l10n)),
          ],
        );
      },
    );
  }

  List<Widget> _tools(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) {
    VoidCallback open(ReaderStart start) =>
        () => openToolOnChosenPdf(context, ref, start);
    return [
      for (final (icon, name, note, onTap) in [
        (
          WindowsIcons.sign,
          l10n.signMenu,
          l10n.windowToolSign,
          open(ReaderStart.sign),
        ),
        (
          WindowsIcons.form,
          l10n.formMenu,
          l10n.windowToolForm,
          open(ReaderStart.fillIn),
        ),
        (
          WindowsIcons.photos,
          l10n.windowToolPhotos,
          l10n.windowToolPhotosNote,
          () => startNewPdf(context, ref, NewPdf.photos),
        ),
        (
          WindowsIcons.organise,
          l10n.organiseMenu,
          l10n.windowToolOrganise,
          open(ReaderStart.organise),
        ),
        (
          WindowsIcons.extract,
          l10n.toolExtract,
          l10n.windowToolExtract,
          open(ReaderStart.extract),
        ),
        (
          WindowsIcons.combine,
          l10n.newPdfCombine,
          l10n.windowToolCombine,
          () => startNewPdf(context, ref, NewPdf.combine),
        ),
        (
          WindowsIcons.compress,
          l10n.compressMenu,
          l10n.windowToolCompress,
          open(ReaderStart.compress),
        ),
        (
          WindowsIcons.share,
          l10n.sharePdf,
          l10n.windowToolShare,
          () => shareChosenPdf(context, ref),
        ),
      ])
        _ToolCard(icon: icon, name: name, note: note, onTap: onTap),
    ];
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.end});

  final String text;
  final Widget? end;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(text, style: Theme.of(context).textTheme.titleSmall),
            ),
          ),
          ?end,
        ],
      ),
    ),
  );
}

/// [children] in rows of [columns], each row as high as its highest.
class _Cards extends StatelessWidget {
  const _Cards({required this.columns, required this.children});

  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    spacing: Tokens.space2,
    children: [
      for (var i = 0; i < children.length; i += columns)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Tokens.space2,
            children: [
              for (var j = i; j < i + columns; j++)
                Expanded(
                  child: j < children.length
                      ? children[j]
                      : const SizedBox.shrink(),
                ),
            ],
          ),
        ),
    ],
  );
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({
    required this.icon,
    required this.name,
    required this.note,
    required this.onTap,
  });

  final IconData icon;
  final String name;
  final String note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: WindowsCard(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            spacing: 14,
            children: [
              Icon(icon, size: 20, color: scheme.primary),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name),
                    Text(
                      note,
                      style: TextStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The PDF opened last, with how far it has been read.
class _ContinueCard extends ConsumerStatefulWidget {
  const _ContinueCard({
    required this.document,
    required this.now,
    required this.onRemove,
  });

  final Document document;
  final DateTime now;
  final void Function(Document) onRemove;

  @override
  ConsumerState<_ContinueCard> createState() => _ContinueCardState();
}

class _ContinueCardState extends ConsumerState<_ContinueCard>
    with CardActions<_ContinueCard> {
  @override
  Document get document => widget.document;

  @override
  void Function(Document)? get onRemove => widget.onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final pages = document.pageCount ?? 0;
    final page = document.lastPage.clamp(1, math.max(pages, 1)).toInt();
    final soft = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    return RightClickMenu(
      choices: menu,
      child: Semantics(
        button: true,
        excludeSemantics: true,
        label: pages > 0
            ? l10n.homeContinueLabel(document.displayName, page, pages)
            : describe(l10n, widget.now),
        onTap: open,
        child: WindowsCard(
          onTap: open,
          padding: const EdgeInsets.all(16),
          child: Row(
            spacing: 20,
            children: [
              CardPage(path: document.thumbPath, width: 104),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.homeContinueReading,
                      style: soft.copyWith(fontSize: 12),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      pdfTitle(document.displayName),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: 20,
                        height: 28 / 20,
                      ),
                    ),
                    if (pages > 0) ...[
                      const SizedBox(height: 2),
                      Text(l10n.recentProgress(page, pages), style: soft),
                      const SizedBox(height: 14),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: CardProgress(document: document),
                      ),
                    ],
                    const SizedBox(height: 14),
                    // The whole card opens it; this says so.
                    FilledButton(
                      onPressed: open,
                      child: Text(l10n.windowContinue),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentCard extends ConsumerStatefulWidget {
  const _RecentCard({
    super.key,
    required this.document,
    required this.now,
    required this.onRemove,
  });

  final Document document;
  final DateTime now;
  final void Function(Document) onRemove;

  @override
  ConsumerState<_RecentCard> createState() => _RecentCardState();
}

class _RecentCardState extends ConsumerState<_RecentCard>
    with CardActions<_RecentCard> {
  @override
  Document get document => widget.document;

  @override
  void Function(Document)? get onRemove => widget.onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final missing = this.missing;
    final pages = document.pageCount ?? 0;
    final openedAt = document.lastOpenedAt;
    final under = missing
        ? l10n.recentMissing
        : pages > 0
        ? l10n.recentProgress(document.lastPage.clamp(1, pages), pages)
        : openedAt != null
        ? openedAgo(l10n, openedAt, widget.now)
        : null;
    return RightClickMenu(
      choices: menu,
      child: Semantics(
        button: true,
        excludeSemantics: true,
        label: describe(l10n, widget.now),
        onTap: open,
        child: WindowsCard(
          onTap: open,
          padding: const EdgeInsets.all(10),
          child: Row(
            spacing: 12,
            children: [
              CardPage(path: document.thumbPath, width: 54, faded: missing),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pdfTitle(document.displayName),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    if (under != null)
                      Text(
                        under,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: cardLineStyle(context, error: missing),
                      ),
                    if (!missing && pages > 0) ...[
                      const SizedBox(height: Tokens.space2),
                      CardProgress(document: document),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
