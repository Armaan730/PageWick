import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../ocr/ocr_job.dart';
import '../ocr/ocr_repository.dart';
import '../opening/open_document.dart';
import 'search_status.dart';

/// The top bar while searching: query box, counter, previous/next, close.
class ReaderSearchBar extends ConsumerStatefulWidget {
  const ReaderSearchBar({
    super.key,
    required this.searcher,
    required this.document,
    required this.onRecogniseText,
    required this.onQuery,
    required this.onPrevious,
    required this.onNext,
    required this.onClose,
  });

  /// The current searcher; replaced when the viewer is rebuilt.
  final ValueListenable<PdfTextSearcher?> searcher;
  final OpenedDocument document;

  /// Starts recognising the text of a scanned PDF, so it can be searched.
  final VoidCallback onRecogniseText;
  final ValueChanged<String> onQuery;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onClose;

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
    final decor = PageWickDecor.of(context);
    final document = widget.document;
    // A scanned PDF can be searched once some of its text is recognised.
    final searchable =
        document.pdf.hasTextLayer ||
        (ref.watch(recognisedPageCountProvider(document.hash)).value ?? 0) > 0;
    // With no text anywhere it's the same on every page.
    final canRecognise = !searchable && canRecogniseText(ref, document, 1);
    final text = Theme.of(context).textTheme.bodyLarge;
    // The bar may be dark (the blotter's frame): text, hint, cursor and
    // buttons all take the bar's colours. Where bars float the box is a pale
    // pill, with Close beside it and the matches on the dock.
    final scheme = Theme.of(context).colorScheme;
    final floating = decor.floatingBars;
    final ink = floating ? scheme.onSurface : decor.onBar;
    return IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: ink,
          disabledForegroundColor: ink.withValues(alpha: 0.38),
        ),
      ),
      child: Row(
        children: [
          if (floating)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 18, end: 10),
              child: Icon(Icons.search, color: ink),
            )
          else
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: l10n.searchClose,
              onPressed: widget.onClose,
            ),
          Expanded(
            child: TextField(
              controller: _text,
              focusNode: _focus,
              enabled: searchable,
              textInputAction: TextInputAction.search,
              style: text?.copyWith(color: ink),
              cursorColor: floating ? scheme.primary : decor.barMark,
              decoration: InputDecoration(
                hintStyle: text?.copyWith(color: ink.withValues(alpha: 0.72)),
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
          // Nothing to step through until there's text to search.
          if (searchable && !floating)
            ValueListenableBuilder(
              valueListenable: widget.searcher,
              builder: (context, searcher, _) => searcher == null
                  ? const SizedBox.shrink()
                  : ListenableBuilder(
                      listenable: searcher,
                      builder: (context, _) => _counterAndButtons(
                        context,
                        l10n,
                        searcher,
                        searchable,
                      ),
                    ),
            ),
        ],
      ),
    );
  }

  Widget _counterAndButtons(
    BuildContext context,
    AppLocalizations l10n,
    PdfTextSearcher searcher,
    bool searchable,
  ) {
    final status = describeSearch(
      searchable: searchable,
      query: _text.text,
      isSearching: searcher.isSearching,
      matchCount: searcher.matches.length,
      currentIndex: searcher.currentIndex,
      limitReached: searcher.isResultLimitReached,
    );
    final label = switch (status) {
      SearchIdle() => '',
      SearchUnavailable() => '',
      SearchRunning() => l10n.searchRunning,
      SearchNoMatches() => l10n.searchNoMatches,
      SearchMatches(:final current, :final total, :final more) =>
        more
            ? l10n.searchCounterMore(current, total)
            : l10n.searchCounter(current, total),
      SearchFound(:final total, :final more) =>
        more ? l10n.searchFoundMore(total) : l10n.searchFound(total),
    };
    final canStep = switch (status) {
      SearchMatches(:final total) => total > 1,
      SearchFound() => true,
      _ => false,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Tokens.space1),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: PageWickDecor.of(context).onBar,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.keyboard_arrow_up),
          tooltip: l10n.searchPrevious,
          onPressed: canStep ? widget.onPrevious : null,
        ),
        IconButton(
          icon: const Icon(Icons.keyboard_arrow_down),
          tooltip: l10n.searchNext,
          onPressed: canStep ? widget.onNext : null,
        ),
      ],
    );
  }
}
