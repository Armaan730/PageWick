import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/saving/document_saver.dart';
import 'package:pagewick/core/saving/page_map.dart';
import 'package:pagewick/core/storage/app_storage.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/earlier_versions/earlier_versions_screen.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;

import '../helpers.dart';

/// [saver], except that the version of [stuck] can't be deleted.
class _StuckSaver extends DocumentSaver {
  _StuckSaver(DocumentSaver saver, {required this.stuck})
    : super(
        pdf: saver.pdf,
        library: saver.library,
        source: saver.source,
        hashFile: saver.hashFile,
        backupsDir: saver.backupsDir,
        workDir: saver.workDir,
      );

  final String stuck;

  @override
  Future<void> deleteBackup(DocumentBackup backup) async {
    if (backup.name == stuck) {
      throw FileSystemException('Deletion failed', backup.folder);
    }
    await super.deleteBackup(backup);
  }
}

void main() {
  group('versionFolder', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    String folder(String path) =>
        versionFolder(path, appStorage: '/data/app/files', l10n: l10n);

    test('names folders the way people know them', () {
      expect(folder('/storage/emulated/0/Download/a.pdf'), 'Download');
      expect(folder('/sdcard/Documents/Taxes/a.pdf'), 'Documents/Taxes');
      expect(folder('/storage/emulated/0/a.pdf'), 'Internal storage');
      expect(folder('/data/app/files/imported/a.pdf'), 'Imported copies');
      expect(
        folder('/storage/1234-5678/Books/a.pdf'),
        '/storage/1234-5678/Books',
      );
    });

    test('a copy is named after the file', () {
      expect(earlierVersionCopyName('Book.pdf'), 'Book (earlier version).pdf');
    });
  });

  late Directory dir;
  late File book;
  late File notes;
  late FakeDocumentSource source;
  late AppDatabase db;
  late DocumentSaver saver;
  String? result;
  late bool closed;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('pagewick_versions');
    book = File(p.join(dir.path, 'Book.pdf'))..writeAsStringSync('%PDF v1');
    notes = File(p.join(dir.path, 'Notes.pdf'))..writeAsStringSync('%PDF n1');
    source = FakeDocumentSource();
    db = AppDatabase(NativeDatabase.memory());
    var clock = DateTime(2026, 12, 7, 10, 30);
    saver = DocumentSaver(
      pdf: FakePdfService(pageCount: 3),
      library: LibraryRepository(db),
      source: source,
      hashFile: (path) async => File(path).readAsStringSync(),
      backupsDir: Directory(p.join(dir.path, 'backups')),
      workDir: Directory(p.join(dir.path, 'work')),
      now: () => clock = clock.add(const Duration(hours: 1)),
    );
    // Book saved over once (11:30), then Notes (12:30).
    for (final (file, text) in [(book, '%PDF v2'), (notes, '%PDF n2')]) {
      await saver.replace(
        path: file.path,
        oldHash: file.readAsStringSync(),
        pages: const PageMap([1, 2, 3]),
        write: (path) => File(path).writeAsString(text),
      );
    }
    result = null;
    closed = false;
  });
  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> pumpVersions(WidgetTester tester, {String? path}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          documentSaverProvider.overrideWithValue(saver),
          appStorageDirProvider.overrideWithValue(
            Directory(p.join(dir.path, 'storage')),
          ),
          loggerProvider.overrideWithValue(
            AppLogger(Directory(p.join(dir.path, 'logs'))),
          ),
        ],
        child: MaterialApp(
          theme: buildTheme(AppStyle.expressive, Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<String>(
                    MaterialPageRoute(
                      builder: (_) => EarlierVersionsScreen(path: path),
                    ),
                  );
                  closed = true;
                },
                child: const Text('versions'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('versions'));
    await pumpUntilFound(tester, find.byType(ListTile));
    await tester.pumpAndSettle();
  }

  /// The file names listed, top to bottom.
  List<String> listed(WidgetTester tester) => [
    for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
      (tile.title! as Text).data!,
  ];

  Future<void> choose(WidgetTester tester, String name, String action) async {
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
    await tester.tap(find.text(action));
    // Not pumpAndSettle: saving shows a spinner until real files are done.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('lists every version, newest first, with where it was', (
    tester,
  ) async {
    await pumpVersions(tester);

    expect(listed(tester), ['Notes.pdf', 'Book.pdf']);
    expect(find.text('2 earlier versions, 14 B'), findsOneWidget);
    final tile = find.ancestor(
      of: find.text('Book.pdf'),
      matching: find.byType(ListTile),
    );
    final subtitle = (tester.widget<ListTile>(tile).subtitle! as Text).data!;
    expect(subtitle, startsWith('Replaced Dec 7, 2026, 11:30'));
    expect(subtitle, endsWith(', 7 B\n${dir.path}'));
  });

  testWidgets('restores a version, and says so', (tester) async {
    await pumpVersions(tester);

    await choose(tester, 'Book.pdf', 'Restore this version');
    expect(find.text('Restore this version?'), findsOneWidget);
    expect(find.textContaining('“Book.pdf” goes back'), findsOneWidget);
    await tester.tap(find.text('Restore'));
    await pumpUntilFound(
      tester,
      find.text('Restored the earlier version of “Book.pdf”'),
    );
    await tester.pumpAndSettle();

    expect(book.readAsStringSync(), '%PDF v1');
    expect(closed, isFalse);
    // What it replaced is now an earlier version itself, the newest.
    await pumpUntil(tester, () => listed(tester).first == 'Book.pdf');
    expect(listed(tester), ['Book.pdf', 'Notes.pdf']);
  });

  testWidgets('from the reader: its file only, and closes once restored', (
    tester,
  ) async {
    await pumpVersions(tester, path: notes.path);
    expect(listed(tester), ['Notes.pdf']);
    expect(find.textContaining(dir.path), findsNothing);

    await choose(tester, 'Notes.pdf', 'Restore this version');
    await tester.tap(find.text('Restore'));
    await pumpUntil(tester, () => closed);

    expect(result, notes.path);
    expect(notes.readAsStringSync(), '%PDF n1');
  });

  testWidgets('Cancel restores nothing', (tester) async {
    await pumpVersions(tester);
    await choose(tester, 'Book.pdf', 'Restore this version');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(book.readAsStringSync(), '%PDF v2');
    expect(listed(tester), ['Notes.pdf', 'Book.pdf']);
  });

  testWidgets('saves a version as a copy', (tester) async {
    await pumpVersions(tester);

    await choose(tester, 'Book.pdf', 'Save as copy');
    await pumpUntilFound(
      tester,
      find.text('Saved as “Book (earlier version).pdf” in Documents/PageWick'),
    );

    expect(source.documents.keys, ['Book (earlier version).pdf']);
    expect(book.readAsStringSync(), '%PDF v2');
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('deletes one version, then all of them', (tester) async {
    await pumpVersions(tester);

    await choose(tester, 'Book.pdf', 'Delete this version');
    expect(find.text('Delete this version?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await pumpUntilFound(tester, find.text('Version deleted'));
    await pumpUntil(tester, () => listed(tester).length == 1);
    expect(listed(tester), ['Notes.pdf']);

    await tester.tap(find.byTooltip('Delete all'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'This deletes 1 version and frees 7 B. It can\'t be brought back.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Delete all'));
    await pumpUntilFound(tester, find.textContaining('No earlier versions.'));

    expect(await tester.runAsync(saver.backups), isEmpty);
    expect(book.readAsStringSync(), '%PDF v2');
  });

  testWidgets('a failed restore says so and keeps the file', (tester) async {
    await pumpVersions(tester);
    final backup = (await tester.runAsync(saver.backups))!.last;
    File(backup.file).deleteSync();

    await choose(tester, 'Book.pdf', 'Restore this version');
    await tester.tap(find.text('Restore'));
    await pumpUntilFound(
      tester,
      find.text("Couldn't restore this version. The file is as it was."),
    );

    expect(book.readAsStringSync(), '%PDF v2');
  });

  testWidgets("a version that can't be deleted says so and stays listed", (
    tester,
  ) async {
    saver = _StuckSaver(saver, stuck: 'Book.pdf');
    await pumpVersions(tester);

    await choose(tester, 'Book.pdf', 'Delete this version');
    await tester.tap(find.text('Delete'));
    await pumpUntilFound(
      tester,
      find.text("Couldn't delete this version. It's still here."),
    );
    await tester.pumpAndSettle();
    expect(find.text('Version deleted'), findsNothing);
    expect(listed(tester), ['Notes.pdf', 'Book.pdf']);

    // Delete all still deletes the others.
    ScaffoldMessenger.of(tester.element(find.byType(EarlierVersionsScreen)))
        .clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete all'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete all'));
    await pumpUntilFound(
      tester,
      find.text("Some versions couldn't be deleted."),
    );
    await pumpUntil(tester, () => listed(tester).length == 1);
    expect(listed(tester), ['Book.pdf']);
    expect(find.text('Earlier versions deleted'), findsNothing);
  });

  testWidgets('with nothing kept, says what will be', (tester) async {
    for (final backup in (await tester.runAsync(saver.backups))!) {
      await tester.runAsync(() => saver.deleteBackup(backup));
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          documentSaverProvider.overrideWithValue(saver),
          appStorageDirProvider.overrideWithValue(
            Directory(p.join(dir.path, 'storage')),
          ),
        ],
        child: MaterialApp(
          theme: buildTheme(AppStyle.expressive, Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const EarlierVersionsScreen(),
        ),
      ),
    );
    await pumpUntilFound(tester, find.textContaining('No earlier versions.'));

    expect(find.byTooltip('Delete all'), findsNothing);
  });
}
