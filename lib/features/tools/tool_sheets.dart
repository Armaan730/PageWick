import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/parts/floating_panel.dart';
import '../../app/parts/windows_parts.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/on_windows.dart';
import '../../l10n/app_localizations.dart';
import 'windows_tool.dart';

/// A tool's sheet: [title], then [children], scrolling if they don't fit and
/// staying above the keyboard. See [showFloatingSheet] for [dim].
Future<T?> showToolSheet<T>(
  BuildContext context, {
  required String title,
  bool dim = true,
  required List<Widget> Function(BuildContext context) children,
}) {
  return showFloatingSheet<T>(
    context,
    dim: dim,
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        Tokens.space6,
        Tokens.space4,
        Tokens.space6,
        Tokens.space6,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(title),
          const SizedBox(height: Tokens.space2),
          ...children(context),
        ],
      ),
    ),
  );
}

/// The top of a floating sheet: its title, and ✕.
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          namesRoute: true,
          child: Text(
            title,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontSize: 22, height: 26 / 22),
          ),
        ),
      ),
      const SizedBox(width: Tokens.space2),
      IconButtonTheme(
        data: roundButtons(context),
        child: IconButton(
          icon: const Icon(Icons.close),
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
    ],
  );
}

/// Asks where [count] selected pages of [pageCount] should go. Returns the
/// number of the page they go after (0 for the start), or null.
Future<int?> askWhereToMove(
  BuildContext context, {
  required int count,
  required int pageCount,
}) {
  if (onWindows) {
    return showDialog<int>(
      context: context,
      builder: (_) => _MoveDialog(count: count, pageCount: pageCount),
    );
  }
  final l10n = AppLocalizations.of(context);
  return showToolSheet<int>(
    context,
    title: l10n.movePagesTitle(count),
    children: (context) => [
      _SheetRow(
        icon: Icons.vertical_align_top,
        label: l10n.moveToStart,
        onTap: () => Navigator.of(context).pop(0),
      ),
      _SheetRow(
        icon: Icons.vertical_align_bottom,
        label: l10n.moveToEnd,
        onTap: () => Navigator.of(context).pop(pageCount),
      ),
      const SizedBox(height: Tokens.space3),
      _AfterPage(pageCount: pageCount),
    ],
  );
}

/// The same question on Windows.
class _MoveDialog extends StatefulWidget {
  const _MoveDialog({required this.count, required this.pageCount});

  final int count;
  final int pageCount;

  @override
  State<_MoveDialog> createState() => _MoveDialogState();
}

class _MoveDialogState extends State<_MoveDialog> {
  final _page = TextEditingController();

  /// The first or the last page; null for the one typed.
  int? _end;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  int? get _after {
    if (_end case final end?) return end;
    final page = int.tryParse(_page.text);
    return page == null || page < 1 || page > widget.pageCount ? null : page;
  }

  void _step(int by) => setState(() {
    final page = (int.tryParse(_page.text) ?? 0) + by;
    _page.text = '${page.clamp(1, widget.pageCount)}';
    _end = null;
  });

  void _done() {
    if (_after case final after?) Navigator.of(context).pop(after);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return WindowsDialog(
      title: l10n.movePagesTitle(widget.count),
      width: 420,
      actions: [
        FilledButton(
          onPressed: _after == null ? null : _done,
          child: Text(l10n.allPdfsMove),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
      ],
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            WindowsRadios<int?>(
              choices: [
                WindowsRadio(0, l10n.moveToStart),
                WindowsRadio(widget.pageCount, l10n.moveToEnd),
                WindowsRadio(null, l10n.moveAfterPage),
              ],
              chosen: _end,
              onChosen: (end) => setState(() => _end = end),
            ),
            ToolNumberBox(
              label: l10n.moveAfterPage,
              controller: _page,
              autofocus: true,
              onChanged: (_) => setState(() => _end = null),
              onDone: _done,
              onLess: () => _step(-1),
              onMore: () => _step(1),
            ),
            ToolNote(l10n.pageRangesOutOfRange(widget.pageCount)),
          ],
        ),
      ),
    );
  }
}

class _SheetRow extends StatelessWidget {
  const _SheetRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(label),
    onTap: onTap,
  );
}

/// "After page", a number, and Move.
class _AfterPage extends StatefulWidget {
  const _AfterPage({required this.pageCount});

  final int pageCount;

  @override
  State<_AfterPage> createState() => _AfterPageState();
}

class _AfterPageState extends State<_AfterPage> {
  final _page = TextEditingController();

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  /// The page typed, or null while it isn't one of the document's.
  int? get _valid {
    final page = int.tryParse(_page.text.trim());
    return page == null || page < 1 || page > widget.pageCount ? null : page;
  }

  void _move() {
    if (_valid case final page?) Navigator.of(context).pop(page);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            controller: _page,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: l10n.moveAfterPage,
              helperText: l10n.pageRangesOutOfRange(widget.pageCount),
              helperMaxLines: 3,
              errorMaxLines: 3,
              errorText: _page.text.isNotEmpty && _valid == null
                  ? l10n.pageRangesOutOfRange(widget.pageCount)
                  : null,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _move(),
          ),
        ),
        const SizedBox(width: Tokens.space3),
        Padding(
          padding: const EdgeInsets.only(top: Tokens.space1),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: _valid == null ? null : _move,
            child: Text(l10n.allPdfsMove),
          ),
        ),
      ],
    );
  }
}

/// The longest name given to a file, in bytes: Android allows 255, and adds
/// " (1)" when the name is taken.
const _longestName = 200;

/// What the user [typed] as a file name: without the characters Android or
/// Windows refuse in one, ending in ".pdf". Null when nothing is left.
String? pdfFileName(String typed) {
  var stem = typed.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ').trim();
  if (stem.toLowerCase().endsWith('.pdf')) {
    stem = stem.substring(0, stem.length - 4);
  }
  // A leading dot would hide the file.
  stem = stem.replaceFirst(RegExp(r'^[.\s]+'), '').trimRight();
  while (utf8.encode(stem).length > _longestName) {
    stem = stem.characters.skipLast(1).toString().trimRight();
  }
  return stem.isEmpty ? null : '$stem.pdf';
}

/// The new PDF's name on Windows, typed at the side without its ending.
class ToolNameBox extends StatefulWidget {
  const ToolNameBox({
    super.key,
    required this.name,
    required this.enabled,
    required this.onChanged,
  });

  /// The name it starts with.
  final String name;
  final bool enabled;

  /// The file name for what's typed; null when nothing usable is.
  final ValueChanged<String?> onChanged;

  @override
  State<ToolNameBox> createState() => _ToolNameBoxState();
}

class _ToolNameBoxState extends State<ToolNameBox> {
  late final _name = TextEditingController(
    text: p.basenameWithoutExtension(widget.name),
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = AppLocalizations.of(context).nameLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToolHeading(label),
        Semantics(
          label: label,
          child: TextField(
            controller: _name,
            enabled: widget.enabled,
            style: Theme.of(context).textTheme.bodyMedium,
            decoration: windowsTextBox(context),
            onChanged: (typed) => widget.onChanged(pdfFileName(typed)),
          ),
        ),
      ],
    );
  }
}

/// Asks for the new PDF's name, starting from [name]. Null when the user
/// leaves it as it was.
Future<String?> askPdfName(BuildContext context, String name) =>
    showToolSheet<String>(
      context,
      title: AppLocalizations.of(context).nameTitle,
      children: (context) => [_NameField(name: name)],
    );

class _NameField extends StatefulWidget {
  const _NameField({required this.name});

  final String name;

  @override
  State<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<_NameField> {
  /// The name is selected, all but ".pdf", so typing replaces it.
  late final _name = TextEditingController.fromValue(
    TextEditingValue(
      text: widget.name,
      selection: TextSelection(
        baseOffset: 0,
        extentOffset: p.basenameWithoutExtension(widget.name).length,
      ),
    ),
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    if (pdfFileName(_name.text) case final name?) {
      Navigator.of(context).pop(name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Tokens.space2),
        TextField(
          controller: _name,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: l10n.nameLabel,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _done(),
        ),
        const SizedBox(height: Tokens.space4),
        Row(
          children: [
            Expanded(
              child: Text(l10n.savedWhere, style: theme.textTheme.bodySmall),
            ),
            const SizedBox(width: Tokens.space3),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
              onPressed: pdfFileName(_name.text) == null ? null : _done,
              child: Text(l10n.selectionDone),
            ),
          ],
        ),
      ],
    );
  }
}
