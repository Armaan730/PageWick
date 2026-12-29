import 'dart:io';

import '../../core/platform/document_source.dart';
import '../../core/platform/on_windows.dart';
import '../../core/storage/tables.dart';

/// A local file the app can open by path, and how it got there.
class ObtainedFile {
  const ObtainedFile(this.path, this.sourceKind);

  final String path;
  final SourceKind sourceKind;
}

/// Step 1 of the opening pipeline (PLAN.md, Phase 2): open the file where it
/// is when possible, otherwise copy it into the app.
/// Throws [DocumentAccessException] when neither works.
Future<ObtainedFile> obtainPath(
  IncomingFile file,
  DocumentSource source,
) async {
  // Without All files access, always import. Android 11+ lets an app read a
  // shared file's real path while it holds the sender's temporary grant, but
  // that grant expires, and the path would then fail to reopen from Recent.
  // On Windows every file has a path, chosen folders or not.
  final path = onWindows || await source.hasAllFilesAccess()
      ? await source.resolvePath(file)
      : null;
  if (path != null) return ObtainedFile(path, SourceKind.path);
  return ObtainedFile(await source.importCopy(file), SourceKind.imported);
}

/// True when [path] starts like a PDF. The PDF format allows a little junk
/// before the `%PDF-` marker, so the first 1024 bytes are searched.
Future<bool> looksLikePdf(String path) async {
  final raf = await File(path).open();
  try {
    final head = await raf.read(1024);
    const marker = [0x25, 0x50, 0x44, 0x46, 0x2D]; // "%PDF-"
    for (var i = 0; i + marker.length <= head.length; i++) {
      var match = true;
      for (var j = 0; j < marker.length; j++) {
        if (head[i + j] != marker[j]) {
          match = false;
          break;
        }
      }
      if (match) return true;
    }
    return false;
  } finally {
    await raf.close();
  }
}
