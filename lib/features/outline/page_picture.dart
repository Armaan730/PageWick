import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../organise/organise_pages_screen.dart' show pageThumbnailProvider;
import '../settings/reading_defaults_provider.dart';

/// A small picture of a page, shaped like it and as large as fits [size], in
/// the page colour the reader is set to.
/// Decoration: TalkBack reads the words beside it.
class PagePicture extends ConsumerWidget {
  const PagePicture({
    super.key,
    required this.document,
    required this.pageNumber,
    required this.size,
  });

  final PdfDocument document;
  final int pageNumber;
  final Size size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = document.pages[pageNumber - 1];
    final radius = BorderRadius.circular(Tokens.space2);
    Widget picture = ColoredBox(
      color: Colors.white,
      child: ref.watch(pageThumbnailProvider)(
        document,
        pageNumber,
        page.rotation,
      ),
    );
    if (ref.watch(pageColourProvider).filter case final filter?) {
      picture = ColorFiltered(colorFilter: filter, child: picture);
    }
    return ExcludeSemantics(
      child: SizedBox.fromSize(
        size: size,
        child: Center(
          child: AspectRatio(
            aspectRatio: page.width / page.height,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: PageWickDecor.of(context).thumbnailBorder,
                ),
              ),
              child: ClipRRect(borderRadius: radius, child: picture),
            ),
          ),
        ),
      ),
    );
  }
}
