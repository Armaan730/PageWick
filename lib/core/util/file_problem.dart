import 'dart:io';

/// Why the system refused a file. Android and Windows number the same
/// reasons differently.
enum FileProblem {
  notFound,

  /// Not allowed, a read-only disk, or (Windows) open in another app.
  noAccess,
  noSpace,
  other;

  static FileProblem of(FileSystemException e) {
    final code = e.osError?.errorCode;
    if (Platform.isWindows) {
      return switch (code) {
        2 || 3 => notFound, // no such file, no such folder
        // Denied, write-protected, in use, locked
        5 || 19 || 32 || 33 => noAccess,
        39 || 112 => noSpace, // disk full
        _ => other,
      };
    }
    return switch (code) {
      2 => notFound, // ENOENT
      1 || 13 || 30 => noAccess, // EPERM, EACCES, EROFS
      28 => noSpace, // ENOSPC
      _ => other,
    };
  }
}
