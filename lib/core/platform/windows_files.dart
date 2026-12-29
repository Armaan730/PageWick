import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart';

import 'document_source.dart';

/// What PageWick asks of Windows itself about files. Only call these on
/// Windows.

/// Whether Windows hides the file or folder at [path] (AppData, the Recycle
/// Bin's own folders …).
bool isHiddenOnWindows(String path) {
  final name = _longPath(path).toNativeUtf16();
  try {
    final attributes = GetFileAttributes(PCWSTR(name)).value;
    return attributes != _noAttributes &&
        attributes & FILE_ATTRIBUTE_HIDDEN != 0;
  } finally {
    malloc.free(name);
  }
}

/// Whether the file at [path] is only in the cloud (OneDrive's "available
/// online"): reading any of it would download it.
bool isOnlineOnly(String path) {
  final name = _longPath(path).toNativeUtf16();
  try {
    final attributes = GetFileAttributes(PCWSTR(name)).value;
    return attributes != _noAttributes &&
        attributes & FILE_ATTRIBUTE_RECALL_ON_DATA_ACCESS != 0;
  } finally {
    malloc.free(name);
  }
}

/// What Windows answers for a file that isn't there.
const _noAttributes = 0xFFFFFFFF;

/// Windows' functions take at most 260 letters without this prefix.
String _longPath(String path) => switch (path) {
  _ when path.length < 248 || path.startsWith(r'\\?\') => path,
  _ when path.startsWith(r'\\') => r'\\?\UNC\' + path.substring(2),
  _ => r'\\?\' + path,
};

/// Dart gives a network file's real path as `\\?\UNC\server\share\…`. This
/// is `\\server\share\…`, the way Windows shows it and other paths have it.
String plainWindowsPath(String path) =>
    path.startsWith(r'\\?\UNC\') ? r'\\' + path.substring(8) : path;

/// Moves the file at [path] to the Recycle Bin, away from the screen's
/// thread. True when it went. Windows asks first if it can't go there and
/// would be deleted for good (a USB stick, a network folder).
Future<bool> moveToRecycleBin(String path) {
  // The window its question belongs to: PageWick's, as Delete was just
  // clicked there.
  final window = GetForegroundWindow().address;
  return Isolate.run(() => _moveToRecycleBin(path, window));
}

bool _moveToRecycleBin(String path, int window) {
  // The Recycle Bin can't take a longer path; leave the file alone.
  if (path.length >= MAX_PATH) return false;
  final started = CoInitializeEx(COINIT_APARTMENTTHREADED);
  // The list of files ends with a second zero.
  final from = '$path\x00'.toNativeUtf16();
  final operation = calloc<SHFILEOPSTRUCT>();
  try {
    operation.ref
      ..hwnd = HWND(Pointer.fromAddress(window))
      ..wFunc = FO_DELETE
      ..pFrom = PWSTR(from)
      ..fFlags =
          FOF_ALLOWUNDO |
          FOF_NOCONFIRMATION |
          FOF_WANTNUKEWARNING |
          FOF_NOERRORUI |
          FOF_SILENT;
    final result = SHFileOperation(operation).value;
    return result == 0 &&
        !operation.ref.fAnyOperationsAborted &&
        !File(path).existsSync();
  } finally {
    calloc.free(operation);
    malloc.free(from);
    if (started.isOk) CoUninitialize();
  }
}

/// Every PDF in [roots] and their subfolders. Hidden folders, and those
/// that can't be read, are left out. Takes a second for some thousands of
/// files, so it runs away from the screen's thread.
Future<List<PdfFileInfo>> findPdfs(List<String> roots) =>
    Isolate.run(() => _findPdfs(roots));

Future<List<PdfFileInfo>> _findPdfs(List<String> roots) async {
  final found = <PdfFileInfo>[];
  final waiting = [...roots];
  while (waiting.isNotEmpty) {
    final folder = waiting.removeLast();
    try {
      // Links aren't followed: they lead to folders listed elsewhere, or
      // round in a circle.
      await for (final entry in Directory(folder).list(followLinks: false)) {
        final name = p.basename(entry.path);
        if (name.startsWith('.')) continue;
        if (entry is Directory) {
          if (!isHiddenOnWindows(entry.path)) waiting.add(entry.path);
        } else if (entry is File && name.toLowerCase().endsWith('.pdf')) {
          final stat = await entry.stat();
          if (stat.type == FileSystemEntityType.notFound) continue;
          found.add(
            PdfFileInfo(
              path: entry.path,
              name: name,
              sizeBytes: stat.size,
              modified: stat.modified,
              onlineOnly: isOnlineOnly(entry.path),
            ),
          );
        }
      }
    } on FileSystemException {
      // A folder this user may not read, or one just deleted.
    }
  }
  return found;
}
