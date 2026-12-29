import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/platform/windows_files.dart' show isHiddenOnWindows;
import '../../core/storage/settings_store.dart';

class FolderEntry {
  const FolderEntry({
    required this.path,
    required this.isDirectory,
    required this.modified,
    this.sizeBytes = 0,
  });

  final String path;
  final bool isDirectory;
  final DateTime modified;
  final int sizeBytes;

  String get name => p.basename(path);
}

enum FolderSort { name, date }

/// Sub-folders and PDF files directly inside [path]. Hidden entries
/// (names starting with ".") and the unreadable `Android/data` and
/// `Android/obb` folders are left out, and folders Windows hides.
Future<List<FolderEntry>> listFolder(String path) async {
  final entries = <FolderEntry>[];
  await for (final entity in Directory(path).list(followLinks: false)) {
    final name = p.basename(entity.path);
    if (name.startsWith('.')) continue;
    final isDirectory = entity is Directory;
    if (isDirectory && _isAppPrivate(entity.path)) continue;
    if (isDirectory && Platform.isWindows && isHiddenOnWindows(entity.path)) {
      continue;
    }
    if (!isDirectory && !(entity is File && _isPdfName(name))) continue;

    // stat() doesn't throw; a file deleted since the listing began comes
    // back as "not found", with no real date or size.
    final stat = await entity.stat();
    if (stat.type == FileSystemEntityType.notFound) continue;
    entries.add(
      FolderEntry(
        path: entity.path,
        isDirectory: isDirectory,
        modified: stat.modified,
        sizeBytes: isDirectory ? 0 : stat.size,
      ),
    );
  }
  return entries;
}

/// Folders always come first; within each group, sort by name (A→Z,
/// ignoring case) or by date (newest first).
List<FolderEntry> sortEntries(List<FolderEntry> entries, FolderSort sort) {
  int byName(FolderEntry a, FolderEntry b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return [...entries]..sort((a, b) {
    if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
    return switch (sort) {
      FolderSort.name => byName(a, b),
      FolderSort.date => b.modified.compareTo(a.modified),
    };
  });
}

bool _isPdfName(String name) => name.toLowerCase().endsWith('.pdf');

bool _isAppPrivate(String path) {
  final parts = p.split(path);
  return parts.length >= 2 &&
      parts[parts.length - 2] == 'Android' &&
      (parts.last == 'data' || parts.last == 'obb');
}

/// The contents of one folder. `autoDispose` drops the list when no screen
/// shows that folder any more, so going back and in again re-reads it.
final folderContentsProvider = FutureProvider.autoDispose
    .family<List<FolderEntry>, String>((ref, path) => listFolder(path));

/// How Folders is sorted: by name (the default) or by date modified (the
/// folder with the newest PDF first). Remembered.
class FolderSortNotifier extends Notifier<FolderSort> {
  @override
  FolderSort build() =>
      FolderSort.values.asNameMap()[ref
          .watch(settingsStoreProvider)
          .folderSort] ??
      FolderSort.name;

  void set(FolderSort sort) {
    state = sort;
    unawaited(ref.read(settingsStoreProvider).setFolderSort(sort.name));
  }
}

final folderSortProvider = NotifierProvider<FolderSortNotifier, FolderSort>(
  FolderSortNotifier.new,
);

/// The folders pinned at the top of Folders, by path. A pinned folder stays
/// pinned while it holds no PDFs (it's just not listed), so it comes back
/// with its next PDF. Remembered.
class PinnedFoldersNotifier extends Notifier<List<String>> {
  @override
  List<String> build() => ref.watch(settingsStoreProvider).pinnedFolders;

  void toggle(String path) {
    state = state.contains(path)
        ? [
            for (final pinned in state)
              if (pinned != path) pinned,
          ]
        : [...state, path];
    unawaited(ref.read(settingsStoreProvider).setPinnedFolders(state));
  }
}

final pinnedFoldersProvider =
    NotifierProvider<PinnedFoldersNotifier, List<String>>(
      PinnedFoldersNotifier.new,
    );
