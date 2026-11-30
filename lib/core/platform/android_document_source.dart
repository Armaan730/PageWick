import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import 'document_source.dart';

class AndroidDocumentSource implements DocumentSource {
  @override
  Future<bool> hasAllFilesAccess() => Permission.manageExternalStorage.isGranted;

  @override
  Future<bool> requestAllFilesAccess() async =>
      (await Permission.manageExternalStorage.request()).isGranted;

  @override
  Future<List<StorageRoot>> storageRoots() async {
    // Android gives each app a private folder on every storage volume, e.g.
    // /storage/1A2B-3C4D/Android/data/app.xpdf.xpdf/files. Cutting at
    // "/Android/" leaves the volume's root, which is what we browse.
    final appDirs = await getExternalStorageDirectories() ?? const [];
    return [
      for (final dir in appDirs)
        if (dir.path.contains('/Android/'))
          StorageRoot(
            dir.path.substring(0, dir.path.indexOf('/Android/')),
            dir.path.startsWith('/storage/emulated/')
                ? StorageKind.internal
                : StorageKind.sdCard,
          ),
    ];
  }
}
