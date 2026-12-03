import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import 'search_status.dart';

/// The top bar while searching: query box, counter, previous/next, close.
class ReaderSearchBar extends StatefulWidget {
  const ReaderSearchBar({
    super.key,
    required this.searcher,
    required this.hasTextLayer,
    required this.onQuery,
    required this.onPrevious,
    required this.onNext,
    required this.onClose,
  });

  /// The current searcher; replaced when the viewer is rebuilt.
  final ValueListenable<PdfTextSearcher?> searcher;
  final bool hasTextLayer;
  final ValueChanged<String> onQuery;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onClose;

  @override
  State<ReaderSearchBar> createState() => _ReaderSearchBarState();
}

class _ReaderSearchBarState extends State<ReaderSearchBar> {
  final _text = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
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
    final text = Theme.of(context).textTheme.bodyLarge;
    // The bar may be dark (the blotter's frame): text, hint, cursor and
    // buttons all take the bar's colours.
    return IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: decor.onBar,
          disabledForegroundColor: decor.onBar.withValues(alpha: 0.38),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: l10n.searchClose,
            onPressed: widget.onClose,
          ),
          Expanded(
            child: TextField(
              controller: _text,
              autofocus: true,
              enabled: widget.hasTextLayer,
              textInputAction: TextInputAction.search,
              style: text?.copyWith(color: decor.onBar),
              cursorColor: decor.barMark,
              decoration: InputDecoration(
                hintStyle: text?.copyWith(
                  color: decor.onBar.withValues(alpha: 0.72),
                ),
                // A scanned PDF has no text layer: say so where the user
                // would type (PLAN.md: the hook for OCR later).
                hintText: widget.hasTextLayer
                    ? l10n.searchHint
                    : l10n.searchScanned,
                hintMaxLines: 2,
                border: InputBorder.none,
              ),
              onChanged: _onChanged,
              onSubmitted: _onSubmitted,
            ),
          ),
          ValueListenableBuilder(
            valueListenable: widget.searcher,
            builder: (context, searcher, _) => searcher == null
                ? const SizedBox.shrink()
                : ListenableBuilder(
                    listenable: searcher,
                    builder: (context, _) =>
                        _counterAndButtons(context, l10n, searcher),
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
  ) {
    final status = describeSearch(
      hasTextLayer: widget.hasTextLayer,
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
    };
    final canStep = status is SearchMatches && status.total > 1;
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
