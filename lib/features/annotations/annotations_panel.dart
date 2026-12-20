import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import 'annotation_list.dart';
import 'annotations_repository.dart';
import 'mark_colours.dart';

/// How the annotations are handed out.
enum AnnotationExportFormat {
  /// A Markdown file in Downloads.
  markdown,

  /// Plain text through Android's share sheet (into a notes app, an email…).
  text,

  /// A copy of the PDF with all its annotations written in, whatever is
  /// shown, drawings too.
  pdf,
}

/// The Annotations tab of the contents sheet: every highlight, underline,
/// strikethrough and note, page by page. Tapping one goes to it. Chips show
/// one kind at a time (when there's more than one kind), a second row one
/// colour (when there's more than one, notes aside), and Export hands out
/// what's shown.
class AnnotationsList extends ConsumerStatefulWidget {
  const AnnotationsList({
    super.key,
    required this.documentHash,
    required this.onSelect,
    required this.onExport,
  });

  final String documentHash;
  final ValueChanged<AnnotationEntry> onSelect;
  final void Function(
    AnnotationExportFormat format,
    List<AnnotationEntry> entries,
  )
  onExport;

  @override
  ConsumerState<AnnotationsList> createState() => _AnnotationsListState();
}

class _AnnotationsListState extends ConsumerState<AnnotationsList> {
  /// The kind shown; null for all.
  AnnotationKind? _only;

  /// The colour shown, by name (a green highlight and a green line are both
  /// green); null for all.
  String? _colour;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final annotations = ref.watch(annotationsProvider(widget.documentHash));
    final all = switch (annotations) {
      AsyncData(:final value) => annotationEntries(value),
      AsyncError() => const <AnnotationEntry>[],
      _ => null,
    };
    if (all == null) return const Center(child: CircularProgressIndicator());
    if (all.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(Tokens.space4),
        child: Text(l10n.annotationsEmpty),
      );
    }
    final kinds = [
      for (final kind in AnnotationKind.values)
        if (all.any((e) => e.kind == kind)) kind,
    ];
    // A kind whose last one was deleted elsewhere: show them all again.
    final only = kinds.contains(_only) ? _only : null;
    final ofKind = only == null
        ? all
        : [
            for (final e in all)
              if (e.kind == only) e,
          ];
    // Null for notes: they all have the same colour, which can't be changed,
    // so filtering by it would only repeat the Notes chip.
    String? nameOf(AnnotationEntry e) =>
        e.kind == AnnotationKind.note ? null : colourName(l10n, Color(e.color));
    // The colours among them, in the order the colour menus list them, each
    // with the first of its shades to show on the chip.
    final order = [
      for (final c in [...highlightColours, ...lineColours]) c.name(l10n),
    ];
    final colours = <String, Color>{
      for (final e in ofKind) ?nameOf(e): Color(e.color),
    };
    final names = colours.keys.toList()
      ..sort((a, b) {
        int rank(String name) {
          final i = order.indexOf(name);
          return i < 0 ? order.length : i;
        }

        return rank(a).compareTo(rank(b));
      });
    final colour = colours.containsKey(_colour) ? _colour : null;
    final shown = colour == null
        ? ofKind
        : [
            for (final e in ofKind)
              if (nameOf(e) == colour) e,
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(
            start: Tokens.space4,
            end: Tokens.space2,
            top: Tokens.space2,
          ),
          child: Row(
            children: [
              Expanded(
                child: kinds.length < 2
                    ? const SizedBox.shrink()
                    : _KindChips(
                        kinds: kinds,
                        selected: only,
                        onSelected: (kind) => setState(() => _only = kind),
                      ),
              ),
              const SizedBox(width: Tokens.space2),
              _ExportButton(
                onExport: (format) => widget.onExport(format, shown),
              ),
            ],
          ),
        ),
        if (names.length > 1)
          _ColourChips(
            colours: {for (final name in names) name: colours[name]!},
            selected: colour,
            onSelected: (name) => setState(() => _colour = name),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: Tokens.space4),
            children: [
              for (final (i, entry) in shown.indexed) ...[
                if (i == 0 || shown[i - 1].page != entry.page)
                  _PageHeading(page: entry.page),
                _AnnotationTile(
                  entry: entry,
                  onTap: () => widget.onSelect(entry),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _KindChips extends StatelessWidget {
  const _KindChips({
    required this.kinds,
    required this.selected,
    required this.onSelected,
  });

  final List<AnnotationKind> kinds;
  final AnnotationKind? selected;
  final ValueChanged<AnnotationKind?> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget chip(String label, AnnotationKind? kind) => Padding(
      padding: const EdgeInsetsDirectional.only(end: Tokens.space2),
      child: ChoiceChip(
        label: Text(label),
        showCheckmark: false,
        selected: selected == kind,
        onSelected: (_) => onSelected(kind),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip(l10n.annotationsFilterAll, null),
          for (final kind in kinds)
            chip(switch (kind) {
              AnnotationKind.highlight => l10n.annotationsFilterHighlights,
              AnnotationKind.underline => l10n.annotationsFilterUnderlines,
              AnnotationKind.strikeout => l10n.annotationsFilterStrikeouts,
              AnnotationKind.note => l10n.annotationsFilterNotes,
              AnnotationKind.ink => l10n.annotationsFilterDrawings,
            }, kind),
        ],
      ),
    );
  }
}

/// One chip per colour: tapping one shows only that colour, tapping it
/// again shows them all.
class _ColourChips extends StatelessWidget {
  const _ColourChips({
    required this.colours,
    required this.selected,
    required this.onSelected,
  });

  /// Each colour's name, with a shade of it for the chip.
  final Map<String, Color> colours;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.outline;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsetsDirectional.only(
        start: Tokens.space4,
        end: Tokens.space2,
        top: Tokens.space1,
      ),
      child: Row(
        children: [
          for (final MapEntry(key: name, value: colour) in colours.entries)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: Tokens.space2),
              child: ChoiceChip(
                avatar: Container(
                  decoration: BoxDecoration(
                    color: colour,
                    shape: BoxShape.circle,
                    border: Border.all(color: outline),
                  ),
                ),
                label: Text(name),
                showCheckmark: false,
                selected: selected == name,
                onSelected: (on) => onSelected(on ? name : null),
              ),
            ),
        ],
      ),
    );
  }
}

class _ExportButton extends StatelessWidget {
  const _ExportButton({required this.onExport});

  final ValueChanged<AnnotationExportFormat> onExport;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.download),
          onPressed: () => onExport(AnnotationExportFormat.markdown),
          child: Text(l10n.annotationsSaveMarkdown),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.share),
          onPressed: () => onExport(AnnotationExportFormat.text),
          child: Text(l10n.annotationsShareText),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.border_color_outlined),
          onPressed: () => onExport(AnnotationExportFormat.pdf),
          child: Text(l10n.annotatedCopyMenu),
        ),
      ],
      builder: (context, menu, _) => TextButton.icon(
        icon: const Icon(Icons.ios_share),
        label: Text(l10n.annotationsExport),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

class _PageHeading extends StatelessWidget {
  const _PageHeading({required this.page});

  final int page;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: Tokens.space4,
        end: Tokens.space4,
        top: Tokens.space4,
        bottom: Tokens.space1,
      ),
      child: Semantics(
        header: true,
        child: Text(
          AppLocalizations.of(context).bookmarkPage(page),
          style: theme.textTheme.titleSmall!.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _AnnotationTile extends StatelessWidget {
  const _AnnotationTile({required this.entry, required this.onTap});

  final AnnotationEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final kindName = annotationKindName(l10n, entry.kind);
    final quote = entry.quote;
    final note = entry.note;
    // The marked text, or else the note, or else just what it is (text
    // marked in a PDF that doesn't allow copying).
    final title = quote != null ? quoted(l10n, quote) : (note ?? kindName);
    return ListTile(
      // The badge says what it is, unless the title already does.
      leading: _KindBadge(
        entry: entry,
        label: title == kindName ? null : kindName,
      ),
      title: Text(title, maxLines: 4, overflow: TextOverflow.ellipsis),
      // A highlight with a comment shows both.
      subtitle: quote != null && note != null
          ? Text(note, maxLines: 3, overflow: TextOverflow.ellipsis)
          : null,
      onTap: onTap,
    );
  }
}

/// The kind's icon on a disc of the annotation's colour.
class _KindBadge extends StatelessWidget {
  const _KindBadge({required this.entry, required this.label});

  final AnnotationEntry entry;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final colour = Color(entry.color);
    final onColour =
        ThemeData.estimateBrightnessForColor(colour) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: colour,
        shape: BoxShape.circle,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Icon(
        switch (entry.kind) {
          AnnotationKind.highlight => Icons.border_color,
          AnnotationKind.underline => Icons.format_underlined,
          AnnotationKind.strikeout => Icons.format_strikethrough,
          AnnotationKind.note => Icons.sticky_note_2,
          AnnotationKind.ink => Icons.gesture,
        },
        size: 20,
        color: onColour,
        semanticLabel: label,
      ),
    );
  }
}
