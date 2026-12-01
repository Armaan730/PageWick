import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';

/// Opens the page grid. Returns the tapped page number, or null on Back.
Future<int?> showThumbnails(
  BuildContext context, {
  required PdfDocument document,
  required int currentPage,
}) => Navigator.of(context).push<int>(
  MaterialPageRoute(
    builder: (_) =>
        ThumbnailsScreen(document: document, currentPage: currentPage),
  ),
);

/// Grid layout shared by the screen and [thumbnailScrollOffset].
abstract final class ThumbnailGrid {
  static const maxTileWidth = 132.0;
  static const spacing = Tokens.space2;
  static const padding = Tokens.space3;

  /// A page preview plus its page number underneath.
  static const tileAspectRatio = 0.62;

  static int columnsFor(double width) => math.max(
    1,
    ((width - 2 * padding + spacing) / (maxTileWidth + spacing)).ceil(),
  );
}

/// How far to scroll so the row holding [pageNumber] starts at the top.
/// The grid builds lazily, so we can't ask an unbuilt tile to scroll itself
/// into view; we compute the row's position instead.
double thumbnailScrollOffset({
  required int pageNumber,
  required double gridWidth,
}) {
  final columns = ThumbnailGrid.columnsFor(gridWidth);
  final inner = gridWidth - 2 * ThumbnailGrid.padding;
  final tileWidth = (inner - (columns - 1) * ThumbnailGrid.spacing) / columns;
  final rowHeight =
      tileWidth / ThumbnailGrid.tileAspectRatio + ThumbnailGrid.spacing;
  final row = (pageNumber - 1) ~/ columns;
  return row * rowHeight;
}

class ThumbnailsScreen extends StatelessWidget {
  const ThumbnailsScreen({
    super.key,
    required this.document,
    required this.currentPage,
  });

  final PdfDocument document;
  final int currentPage;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.pagesTitle)),
      body: LayoutBuilder(
        builder: (context, constraints) => _Grid(
          document: document,
          currentPage: currentPage,
          width: constraints.maxWidth,
        ),
      ),
    );
  }
}

class _Grid extends StatefulWidget {
  const _Grid({
    required this.document,
    required this.currentPage,
    required this.width,
  });

  final PdfDocument document;
  final int currentPage;
  final double width;

  @override
  State<_Grid> createState() => _GridState();
}

class _GridState extends State<_Grid> {
  // Starts with the current page's row at the top, so it's in view at once.
  late final _scroll = ScrollController(
    initialScrollOffset: thumbnailScrollOffset(
      pageNumber: widget.currentPage,
      gridWidth: widget.width,
    ),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final pageCount = widget.document.pages.length;
    // Builds only the tiles on screen (plus a little margin), so a
    // 1000-page book doesn't render 1000 previews at once.
    return GridView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(ThumbnailGrid.padding),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: ThumbnailGrid.columnsFor(widget.width),
        mainAxisSpacing: ThumbnailGrid.spacing,
        crossAxisSpacing: ThumbnailGrid.spacing,
        childAspectRatio: ThumbnailGrid.tileAspectRatio,
      ),
      itemCount: pageCount,
      itemBuilder: (context, index) {
        final page = index + 1;
        final current = page == widget.currentPage;
        return InkWell(
          onTap: () => Navigator.of(context).pop(page),
          borderRadius: BorderRadius.circular(Tokens.space1),
          child: Column(
            children: [
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: current ? colors.primary : colors.outlineVariant,
                      width: current ? 3 : 1,
                    ),
                  ),
                  // Low resolution: these are small, and PDFium renders one
                  // page at a time (PLAN.md, rule 3).
                  child: PdfPageView(
                    document: widget.document,
                    pageNumber: page,
                    maximumDpi: 72,
                    backgroundColor: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: Tokens.space1),
              Text(
                '$page',
                style: TextStyle(
                  fontWeight: current ? FontWeight.bold : FontWeight.normal,
                  color: current ? colors.primary : null,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
