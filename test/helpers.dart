import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xpdf/app/app.dart';
import 'package:xpdf/core/platform/document_source.dart';
import 'package:xpdf/core/storage/settings_store.dart';
import 'package:xpdf/core/util/logger.dart';
import 'package:xpdf/features/library/folder_listing.dart';

/// Stands in for Android in tests: no platform channels, fully controllable.
class FakeDocumentSource implements DocumentSource {
  FakeDocumentSource({
    this.access = true,
    this.grantOnRequest = true,
    this.initialFile,
    this.resolvedPath,
    this.importedPath = '/data/imported/shared.pdf',
    this.importError,
  });

  bool access;
  bool grantOnRequest;
  int requests = 0;

  IncomingFile? initialFile;
  String? resolvedPath;
  String importedPath;
  DocumentAccessException? importError;
  int imports = 0;

  final incoming = StreamController<IncomingFile>.broadcast();
  final progress = StreamController<ImportProgress>.broadcast();

  @override
  Future<IncomingFile?> takeInitialFile() async {
    final file = initialFile;
    initialFile = null; // only once, like the real bridge
    return file;
  }

  @override
  Stream<IncomingFile> get incomingFiles => incoming.stream;

  @override
  Future<String?> resolvePath(IncomingFile file) async => resolvedPath;

  @override
  Future<String> importCopy(IncomingFile file) async {
    imports++;
    if (importError != null) throw importError!;
    return importedPath;
  }

  @override
  Stream<ImportProgress> get importProgress => progress.stream;

  @override
  Future<bool> hasAllFilesAccess() async => access;

  @override
  Future<bool> requestAllFilesAccess() async {
    requests++;
    access = grantOnRequest;
    return access;
  }

  @override
  Future<List<StorageRoot>> storageRoots() async => const [
    StorageRoot('/storage/emulated/0', StorageKind.internal),
  ];
}

final sampleEntries = [
  FolderEntry(
    path: '/storage/emulated/0/Download',
    isDirectory: true,
    modified: DateTime(2026, 11, 1),
  ),
  FolderEntry(
    path: '/storage/emulated/0/book.pdf',
    isDirectory: false,
    modified: DateTime(2026, 11, 30),
    sizeBytes: 1536,
  ),
];

/// For screens that read real files: the test clock doesn't advance real I/O,
/// so alternate short real waits with frames until [finder] shows up.
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int attempts = 50,
}) async {
  for (var i = 0; i < attempts && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

/// Starts the whole app with a fake platform and in-memory settings.
Future<SharedPreferences> pumpApp(
  WidgetTester tester, {
  FakeDocumentSource? source,
  Map<String, Object> prefsValues = const {'onboardingDone': true},
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsStoreProvider.overrideWithValue(SettingsStore(prefs)),
        loggerProvider.overrideWithValue(
          AppLogger(Directory.systemTemp.createTempSync('xpdf_test_log')),
        ),
        documentSourceProvider.overrideWithValue(
          source ?? FakeDocumentSource(),
        ),
        folderContentsProvider.overrideWith((ref, path) async => sampleEntries),
      ],
      child: const XPdfApp(),
    ),
  );
  await tester.pumpAndSettle();
  return prefs;
}
