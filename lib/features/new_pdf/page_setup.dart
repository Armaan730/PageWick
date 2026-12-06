import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart' show immutable;

/// The paper a photo is put on (PLAN.md, Phase 10).
enum PageSize {
  a4(Size(595.28, 841.89)),
  letter(Size(612, 792)),

  /// The page takes the photo's shape, with no white around it.
  fit(null);

  const PageSize(this.paper);

  /// Portrait paper in points (72 to the inch); null for [fit].
  final Size? paper;
}

/// How sharp the pictures in the PDF are, against how big the file gets.
enum PhotoQuality {
  smaller(dpi: 150, jpegQuality: 60),
  standard(dpi: 200, jpegQuality: 75),
  best(dpi: 300, jpegQuality: 90);

  const PhotoQuality({required this.dpi, required this.jpegQuality});

  /// Pixels per inch of the printed page. A photo with fewer pixels than
  /// this needs is never blown up.
  final int dpi;

  /// JPEG quality, 1–100.
  final int jpegQuality;
}

/// One photo on its way to becoming a page: the photo, and how far the user
/// has turned it.
@immutable
class PhotoPage {
  const PhotoPage(this.path, {this.quarterTurns = 0});

  /// A copy of the photo in the app's cache. Each pick gets its own copy,
  /// so the path also tells pages apart.
  final String path;

  /// Clockwise quarter turns, 0–3, on top of the photo's own orientation.
  final int quarterTurns;

  /// The photo turned a further quarter turn clockwise.
  PhotoPage rotated() => PhotoPage(path, quarterTurns: (quarterTurns + 1) % 4);

  /// [photo] (its size upright as the camera recorded it), as it stands
  /// after the user's turns.
  Size turnedSize(Size photo) => quarterTurns.isOdd ? photo.flipped : photo;

  @override
  bool operator ==(Object other) =>
      other is PhotoPage &&
      other.path == path &&
      other.quarterTurns == quarterTurns;

  @override
  int get hashCode => Object.hash(path, quarterTurns);

  @override
  String toString() => 'PhotoPage($path, $quarterTurns)';
}

/// The long side of a [PageSize.fit] page: as long as an A4 page, so photo
/// pages come out about the size of a document page.
const fitLongSide = 841.89;

/// Where a photo goes on its page, in points.
class PageLayout {
  const PageLayout({required this.page, required this.image});

  /// The page's size.
  final Size page;

  /// Where the photo is drawn on the page.
  final Rect image;

  @override
  bool operator ==(Object other) =>
      other is PageLayout && other.page == page && other.image == image;

  @override
  int get hashCode => Object.hash(page, image);

  @override
  String toString() => 'PageLayout($page, $image)';
}

/// Lays a photo of [photo] pixels (any unit; only its shape matters) on a
/// page of [size]. The page turns sideways for a landscape photo, and the
/// photo is as large as fits, centred, with nothing cut off.
PageLayout layoutPage(Size photo, PageSize size) {
  final landscape = photo.width > photo.height;
  final paper = size.paper;
  if (paper == null) {
    final scale = fitLongSide / math.max(photo.width, photo.height);
    final page = photo * scale;
    return PageLayout(page: page, image: Offset.zero & page);
  }
  final page = landscape ? paper.flipped : paper;
  final scale = math.min(page.width / photo.width, page.height / photo.height);
  final drawn = photo * scale;
  return PageLayout(
    page: page,
    image:
        Offset(
          (page.width - drawn.width) / 2,
          (page.height - drawn.height) / 2,
        ) &
        drawn,
  );
}

/// How many pixels per point to draw [layout] at for [quality]: the
/// quality's resolution, or less when the photo has only [photoWidth]
/// pixels across, so it's never enlarged.
double pixelsPerPoint(PageLayout layout, PhotoQuality quality, int photoWidth) {
  final scale = quality.dpi / 72;
  final needed = layout.image.width * scale;
  return needed > photoWidth ? photoWidth / layout.image.width : scale;
}

/// The most pixels a photo's long side needs at [quality]: what fills the
/// longest page side. Photos are decoded no larger than this.
int maxPhotoSide(PhotoQuality quality) =>
    (fitLongSide * quality.dpi / 72).ceil();

/// Letter in the countries that use it, A4 everywhere else.
PageSize defaultPageSize(String? countryCode) =>
    const {'US', 'CA', 'MX', 'PH', 'CL', 'CO', 'VE'}.contains(countryCode)
    ? PageSize.letter
    : PageSize.a4;
