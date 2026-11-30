import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xpdf/app/app.dart';
import 'package:xpdf/core/platform/document_source.dart';
import 'package:xpdf/core/storage/settings_store.dart';
import 'package:xpdf/features/library/folder_listing.dart';

/// Stands in for Android in tests: no platform channels, fully controllable.
class FakeDocumentSource implements DocumentSource {
  FakeDocumentSource({this.access = true, this.grantOnRequest = true});

  bool access;
  bool grantOnRequest;
  int requests = 0;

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
