import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../ocr/ocr_job.dart';
import '../ocr/ocr_repository.dart';
import '../opening/open_document.dart';

/// The search box, in the reader's top bar. The matches are on a dock
/// (`SearchDock`).
class ReaderSearchBar extends ConsumerStatefulWidget {
  const ReaderSearchBar({
    super.key,
    required this.document,
    required this.onRecogniseText,
    required this.onQuery,
  });

  final OpenedDocument document;

  /// Starts recognising the text of a scanned PDF, so it can be searched.
  final VoidCallback onRecogniseText;
  final ValueChanged<String> onQuery;

  @override
  ConsumerState<ReaderSearchBar> createState() => _ReaderSearchBarState();
}

class _ReaderSearchBarState extends ConsumerState<ReaderSearchBar> {
  final _text = TextEditingController();

  /// The viewer has the focus after a scroll or a tap on the page, so the box
  /// asks for it: `autofocus` only takes it when nothing else has it.
  final _focus = FocusNode();
  Timer? _debounce;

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
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  /// Search a moment after typing stops, so each keystroke doesn't start a
  /// new scan of the whole document.
  void _onChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 400),
      () => widget.onQuery(query),
    );
  }

  void _onSubmitted(String query) {
    _debounce?.cancel();
    widget.onQuery(query);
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
