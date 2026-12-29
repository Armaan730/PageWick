import 'package:path/path.dart' as p;

import '../../core/platform/document_source.dart';
import 'folder_listing.dart';
import 'pdf_groups.dart' show compareNames;

/// A folder on the Folders tab, with every PDF in it and its subfolders,
/// newest first.
class PdfFolder {
  const PdfFolder({required this.path, this.pdfs = const []});

  /// The folder at [path] with the PDFs among [pdfs] that are in it or its
  /// subfolders, newest first: for a pinned folder, which can be anywhere.
  factory PdfFolder.within(String path, Iterable<PdfFileInfo> pdfs) =>
      PdfFolder(path: path, pdfs: pdfsUnder(pdfs, path));

  final String path;
  final List<PdfFileInfo> pdfs;

  String get name => p.basename(path);

  /// When its newest PDF was last changed; null without PDFs.
  DateTime? get newest => pdfs.isEmpty ? null : pdfs.first.modified;
}

/// What Folders lists for the storage at [root], worked out from the PDFs
/// All PDFs finds (Android's media index), so nothing has to walk the
/// phone's folders: each folder just under [root] that holds PDFs, at any
/// depth, and the PDFs lying in [root] itself ([loose]).
class FolderOverview {
  FolderOverview._(this.folders, this.loose);

  factory FolderOverview.of(Iterable<PdfFileInfo> pdfs, String root) {
    final byFolder = <String, List<PdfFileInfo>>{};
    final loose = <PdfFileInfo>[];
    for (final pdf in pdfs) {
      if (!p.isWithin(root, pdf.path)) continue;
      final parts = p.split(p.relative(pdf.path, from: root));
      if (parts.length == 1) {
        loose.add(pdf);
        continue;
      }
      // Hidden folders and the apps' own (Android/data, Android/obb) are
      // never listed, as in the folder browser.
      if (parts.first.startsWith('.')) continue;
      // Cut from the PDF's own path, so it keeps the phone's separator.
      final start = pdf.path.indexOf(parts.first, root.length);
      final folder = pdf.path.substring(0, start + parts.first.length);
      (byFolder[folder] ??= []).add(pdf);
    }
    int newestFirst(PdfFileInfo a, PdfFileInfo b) =>
        b.modified.compareTo(a.modified);
    return FolderOverview._([
      for (final MapEntry(:key, :value) in byFolder.entries)
        PdfFolder(path: key, pdfs: value..sort(newestFirst)),
    ], loose..sort(newestFirst));
  }

  /// The same for several [roots], none inside another (the folders chosen
  /// on Windows), together.
  factory FolderOverview.ofAll(
    Iterable<PdfFileInfo> pdfs,
    Iterable<String> roots,
  ) {
    final each = [for (final root in roots) FolderOverview.of(pdfs, root)];
    return FolderOverview._(
      [for (final one in each) ...one.folders],
      [for (final one in each) ...one.loose]
        ..sort((a, b) => b.modified.compareTo(a.modified)),
    );
  }

  /// Folders holding PDFs, in no particular order (see [sortFolders]).
  final List<PdfFolder> folders;

  /// PDFs directly in the storage's top folder, newest first.
  final List<PdfFileInfo> loose;
}

/// By name (`#` then A to Z, as in All PDFs) or by date modified: the
/// folder with the newest PDF first, folders without PDFs last, by name.
List<PdfFolder> sortFolders(Iterable<PdfFolder> folders, FolderSort sort) {
  int byName(PdfFolder a, PdfFolder b) => compareNames(a.name, b.name);
  return [...folders]..sort((a, b) {
    if (sort == FolderSort.name) return byName(a, b);
    final (an, bn) = (a.newest, b.newest);
    if (an == null || bn == null) {
      return an == bn ? byName(a, b) : (an == null ? 1 : -1);
    }
    final byDate = bn.compareTo(an);
    return byDate != 0 ? byDate : byName(a, b);
  });
}

/// The PDFs anywhere under [root] (an SD card, a folder), newest first.
List<PdfFileInfo> pdfsUnder(Iterable<PdfFileInfo> pdfs, String root) => [
  for (final pdf in pdfs)
    if (p.isWithin(root, pdf.path)) pdf,
]..sort((a, b) => b.modified.compareTo(a.modified));
