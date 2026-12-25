import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/page_colour.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../organise/organise_pages_screen.dart' show pageThumbnailProvider;
import '../tools/tool_sheets.dart';
import 'stamps.dart';

/// Says the signed copy [name] is saved, with the first signed page, and
/// offers to share or open it. True when Open was tapped. A filled-in form
/// says so with its own [title] and [note], and shows [picture], a page of
/// the copy itself (a PNG).
Future<bool> showSignedSheet(
  BuildContext context, {
  required OpenedDocument document,
  required String name,
  required List<PlacedStamp> placed,
  required VoidCallback onShare,
  String? title,
  String? note,
  Future<Uint8List?>? picture,
}) async {
  final l10n = AppLocalizations.of(context);
  final open = await showToolSheet<bool>(
    context,
    title: title ?? l10n.signSavedTitle,
    children: (context) {
      final theme = Theme.of(context);
      return [
        const SizedBox(height: Tokens.space2),
        Row(
          children: [
            _SignedPage(document: document, placed: placed, picture: picture),
            const SizedBox(width: Tokens.space4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: PageWickDecor.of(context).documentTitle
                        .copyWith(fontSize: 17),
                  ),
                  const SizedBox(height: Tokens.space1),
                  Text(
                    l10n.signSavedWhere,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (note != null) ...[
          const SizedBox(height: Tokens.space3),
          Text(
            note,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: Tokens.space6),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(64, 48),
                ),
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(l10n.organiseOpenCopy),
              ),
            ),
            const SizedBox(width: Tokens.space3),
            Expanded(
              // The sheet stays, so the copy can be opened after sharing.
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
                onPressed: onShare,
                icon: const Icon(Icons.share_outlined, size: 20),
                label: Text(l10n.allPdfsShare),
              ),
            ),
          ],
        ),
      ];
    },
  );
  return open ?? false;
}

/// The first page that was signed, small, with what was put on it.
class _SignedPage extends ConsumerWidget {
  const _SignedPage({
    required this.document,
    required this.placed,
    this.picture,
  });

  final OpenedDocument document;
  final List<PlacedStamp> placed;
  final Future<Uint8List?>? picture;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decor = PageWickDecor.of(context);
    if (picture != null) {
      return ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(
            minWidth: 66,
            minHeight: 66,
            maxWidth: 93,
            maxHeight: 93,
          ),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(decor.thumbnailRadius),
          ),
          foregroundDecoration: BoxDecoration(
            border: Border.all(color: decor.thumbnailBorder),
            borderRadius: BorderRadius.circular(decor.thumbnailRadius),
          ),
          child: FutureBuilder(
            future: picture,
            builder: (context, shown) => switch (shown.data) {
              final png? => Image.memory(
                png,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
              null => const SizedBox.shrink(),
            },
          ),
        ),
      );
    }
    final first = placed.isEmpty
        ? 1
        : placed.map((p) => p.page).reduce((a, b) => a < b ? a : b);
    final page = document.pdf.document.pages[first - 1];
    final size = Size(page.width, page.height);
    return ExcludeSemantics(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 93, maxHeight: 93),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(decor.thumbnailRadius),
        ),
        foregroundDecoration: BoxDecoration(
          border: Border.all(color: decor.thumbnailBorder),
          borderRadius: BorderRadius.circular(decor.thumbnailRadius),
        ),
        child: AspectRatio(
          aspectRatio: size.aspectRatio,
          child: CustomPaint(
            foregroundPainter: _StampsPainter(size, [
              for (final one in placed)
                if (one.page == first) one,
            ]),
            child: ref.watch(pageThumbnailProvider)(
              document.pdf.document,
              first,
              page.rotation,
            ),
          ),
        ),
      ),
    );
  }
}

class _StampsPainter extends CustomPainter {
  const _StampsPainter(this.page, this.stamps);

  final Size page;
  final List<PlacedStamp> stamps;

  @override
  void paint(Canvas canvas, Size size) => paintStamps(
    canvas,
    Offset.zero & size,
    page,
    stamps,
    pageColour: PageColour.normal,
  );

  @override
  bool shouldRepaint(_StampsPainter old) => old.stamps != stamps;
}
