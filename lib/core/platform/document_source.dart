import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'android_document_source.dart';

/// Everything the app needs from the operating system to find and open
/// documents. Android implements it now; Windows implements it in Phase 13.
/// Screens use this interface and never call platform code directly.
abstract interface class DocumentSource {
  /// Whether the app may read any file on shared storage
  /// (Android's "All files access").
  Future<bool> hasAllFilesAccess();

  /// Opens the system screen where the user grants All files access.
  /// Completes when they come back, with the new state.
  Future<bool> requestAllFilesAccess();

  /// Top-level places to browse: internal storage first, then SD cards.
  Future<List<StorageRoot>> storageRoots();
}

enum StorageKind { internal, sdCard }

class StorageRoot {
  const StorageRoot(this.path, this.kind);

  final String path;
  final StorageKind kind;
}

final documentSourceProvider = Provider<DocumentSource>(
  (ref) => AndroidDocumentSource(),
);
