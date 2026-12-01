import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The app's private storage folder (Android: filesDir's sibling for app
/// support files). Thumbnails, logs and later backups live here.
/// Created in `main()` and handed to Riverpod with `overrideWithValue`, so
/// tests can use a temporary folder instead.
final appStorageDirProvider = Provider<Directory>(
  (ref) => throw UnimplementedError('Overridden in main()'),
);
