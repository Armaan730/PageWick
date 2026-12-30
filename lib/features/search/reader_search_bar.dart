import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/windows_parts.dart';
import '../../app/windows_icons.dart';
import '../../core/platform/on_windows.dart';
import '../../l10n/app_localizations.dart';
import '../ocr/ocr_job.dart';
import '../ocr/ocr_repository.dart';
import '../opening/open_document.dart';

/// The search box, in the reader's top bar. The matches are on a dock
/// (`SearchDock`). On Windows it's in the Find panel, over the matches.
class ReaderSearchBar extends ConsumerStatefulWidget {
  const ReaderSearchBar({
    super.key,
    required this.document,
    required this.onRecogniseText,
    required this.onQuery,
    this.focus,
    this.onNext,
  });

  final OpenedDocument document;

  /// Starts recognising the text of a scanned PDF, so it can be searched.
  final VoidCallback onRecogniseText;
  final ValueChanged<String> onQuery;

  /// The box's, when something else moves the focus there too.
  final FocusNode? focus;

  /// Enter again, with the same words: the next match (Windows).
  final VoidCallback? onNext;

  @override
  ConsumerState<ReaderSearchBar> createState() => _ReaderSearchBarState();
}

class _ReaderSearchBarState extends ConsumerState<ReaderSearchBar> {
  final _text = TextEditingController();

  /// The viewer has the focus after a scroll or a tap on the page, so the box
  /// asks for it: `autofocus` only takes it when nothing else has it.
  late final _focus = widget.focus ?? FocusNode();
  Timer? _debounce;

  /// What was searched for last.
  String _asked = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    if (widget.focus == null) _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  /// Search a moment after typing stops, so each keystroke doesn't start a
  /// new scan of the whole document.
  void _onChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _ask(query));
  }

  void _onSubmitted(String query) {
    _debounce?.cancel();
    if (widget.onNext case final next? when query == _asked) return next();
    _ask(query);
  }

  void _ask(String query) {
    _asked = query;
    widget.onQuery(query);
  }

  /// The box in Windows' look, with what to do about a scan under it.
  Widget _windowsBox(
    AppLocalizations l10n, {
    required bool searchable,
    required bool canRecognise,
    required bool recognising,
  }) {
    if (searchable) {
      return TextField(
        controller: _text,
        focusNode: _focus,
        style: const TextStyle(fontSize: 14, height: 20 / 14),
        decoration: windowsTextBox(
          context,
          hint: l10n.searchHint,
          suffix: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: Icon(WindowsIcons.search, size: 14),
          ),
        ),
        onChanged: _onChanged,
        onSubmitted: _onSubmitted,
        // Enter goes from match to match, so the box keeps the focus.
        onEditingComplete: () {},
      );
    }
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Text(
            canRecognise
                ? l10n.searchRecognise
                : recognising
                ? l10n.searchWaitForText
                : l10n.searchScanned,
          ),
          if (canRecognise)
            FilledButton(
              onPressed: widget.onRecogniseText,
              child: Text(l10n.ocrMenu),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final document = widget.document;
    // A scanned PDF can be searched once some of its text is recognised.
    final searchable =
        document.pdf.hasTextLayer ||
        (ref.watch(recognisedPageCountProvider(document.hash)).value ?? 0) > 0;
    // With no text anywhere it's the same on every page.
    final canRecognise = !searchable && canRecogniseText(ref, document, 1);
    if (onWindows) {
      return _windowsBox(
        l10n,
        searchable: searchable,
        canRecognise: canRecognise,
        recognising: ref.watch(ocrJobProvider(document)) is OcrRunning,
      );
    }
    final text = Theme.of(context).textTheme.bodyLarge;
    final scheme = Theme.of(context).colorScheme;
    final ink = scheme.onSurface;
    final hint = text?.copyWith(color: ink.withValues(alpha: 0.72));
    final field = IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: ink,
          disabledForegroundColor: ink.withValues(alpha: 0.38),
        ),
      ),
      child: Row(
        children: [
          // The button needs its room on a narrow phone.
          if (canRecognise)
            const SizedBox(width: 18)
          else
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 18, end: 10),
              child: Icon(Icons.search, color: ink),
            ),
          Expanded(
            child: TextField(
              controller: _text,
              focusNode: _focus,
              enabled: searchable,
              textInputAction: TextInputAction.search,
              style: text?.copyWith(color: ink),
              cursorColor: scheme.primary,
              decoration: InputDecoration(
                // The reasons are two lines, in a bar of one height.
                hintStyle: searchable
                    ? hint
                    : hint?.copyWith(fontSize: 14, height: 1.2),
                contentPadding: searchable ? null : EdgeInsets.zero,
                // A scanned PDF has no text to search: say so where the user
                // would type, and how to get some.
                hintText: searchable
                    ? l10n.searchHint
                    : canRecognise
                    ? l10n.searchRecognise
                    : ref.watch(ocrJobProvider(document)) is OcrRunning
                    ? l10n.searchWaitForText
                    : l10n.searchScanned,
                hintMaxLines: 2,
                border: InputBorder.none,
              ),
              onChanged: _onChanged,
              onSubmitted: _onSubmitted,
            ),
          ),
          if (canRecognise)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: ink),
              onPressed: widget.onRecogniseText,
              child: Text(l10n.ocrMenu),
            ),
        ],
      ),
    );
    return MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2, child: field);
  }
}
