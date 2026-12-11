import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/library/pdf_thumbnails.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

const _folder = '/storage/emulated/0/Download';

PdfFileInfo _file(String name, {int day = 1, int size = 2048}) => PdfFileInfo(
  path: '$_folder/$name',
  name: name,
  sizeBytes: size,
  modified: DateTime(2026, 11, day),
);

Document _row(
  String name, {
  int size = 2048,
  int? pages = 212,
  int lastPage = 48,
  bool favourite = false,
}) => Document(
  hash: 'h-$name',
  path: '$_folder/$name',
  sourceKind: SourceKind.path,
  displayName: name,
  sizeBytes: size,
  mtime: DateTime(2026, 11),
  pageCount: pages,
  isEncrypted: false,
  lastOpenedAt: pages == null ? null : DateTime(2026, 12, 1),
  lastPage: lastPage,
  isFavorite: favourite,
);

/// Draws a picture for every file it opens, and can hold the first one
/// back to see what's asked for meanwhile.
class _DrawingPdf extends FakePdfService {
  _DrawingPdf({super.password});

  final opened = <String>[];
  Completer<void>? gate;

  @override
  Future<OpenedPdf> open(String path, PdfPasswordProvider askPassword) async {
    opened.add(path);
    final waitFor = gate;
    if (waitFor != null) await waitFor.future;
    return super.open(path, askPassword);
  }

  @override
  Future<Uint8List?> renderThumbnailPng(
    PdfDocument document, {
    int width = 160,
  }) async => Uint8List.fromList([137, 80, 78, 71]);
}

void main() {
  group('first pages of PDFs never opened', () {
    late Directory storage;
    setUp(() => storage = Directory.systemTemp.createTempSync('pw_thumbs'));
    tearDown(() => storage.deleteSync(recursive: true));

    test('drawn once, then found on disk', () async {
      final pdf = _DrawingPdf();
      final first = PdfThumbnails(appStorage: storage, pdf: pdf);
      final path = await first.request(_file('a.pdf'));
      expect(path, isNotNull);
      expect(File(path!).existsSync(), isTrue);
      expect(first.known(_file('a.pdf')), path);

      // Another launch: kept from last time.
      final again = PdfThumbnails(appStorage: storage, pdf: pdf);
      expect(await again.request(_file('a.pdf')), path);
      expect(pdf.opened, hasLength(1));

      // Changed since: drawn again.
      expect(await again.request(_file('a.pdf', size: 9)), isNot(path));
      expect(pdf.opened, hasLength(2));
    });

    test('the rows asked for last are drawn first', () async {
      final pdf = _DrawingPdf()..gate = Completer();
      final thumbnails = PdfThumbnails(appStorage: storage, pdf: pdf);
      final all = [
        for (final name in ['a.pdf', 'b.pdf', 'c.pdf'])
          thumbnails.request(_file(name)),
      ];
      await Future<void>.delayed(Duration.zero);
      pdf.gate!.complete();
      await Future.wait(all);
      expect(pdf.opened, [
        '$_folder/a.pdf',
        '$_folder/c.pdf',
        '$_folder/b.pdf',
      ]);
    });

    test('a row scrolled away before its turn is not drawn', () async {
      final pdf = _DrawingPdf()..gate = Completer();
      final thumbnails = PdfThumbnails(appStorage: storage, pdf: pdf);
      final a = thumbnails.request(_file('a.pdf'));
      final b = thumbnails.request(_file('b.pdf'));
      await Future<void>.delayed(Duration.zero);
      thumbnails.cancel(_file('b.pdf'));
      expect(await b, isNull);
      pdf.gate!.complete();
      await a;
      expect(pdf.opened, ['$_folder/a.pdf']);
    });

    test('a locked PDF keeps the icon and is not tried again', () async {
      final pdf = _DrawingPdf(password: 'secret');
      final thumbnails = PdfThumbnails(appStorage: storage, pdf: pdf);
      expect(await thumbnails.request(_file('locked.pdf')), isNull);
      final again = PdfThumbnails(appStorage: storage, pdf: pdf);
      expect(await again.request(_file('locked.pdf')), isNull);
      expect(pdf.opened, hasLength(1));
    });

    test('pictures of PDFs that are gone are deleted', () async {
      final thumbnails = PdfThumbnails(appStorage: storage, pdf: _DrawingPdf());
      final kept = await thumbnails.request(_file('kept.pdf'));
      final gone = await thumbnails.request(_file('gone.pdf'));
      await thumbnails.prune([_file('kept.pdf')]);
      expect(File(kept!).existsSync(), isTrue);
      expect(File(gone!).existsSync(), isFalse);
    });
  });

  group('All PDFs', () {
    Future<SharedPreferences> open(
      WidgetTester tester, {
      required List<PdfFileInfo> files,
      List<Document> library = const [],
      Map<String, Object> prefs = const {},
      AppDatabase? db,
    }) async {
      final prefsOut = await pumpApp(
        tester,
        source: FakeDocumentSource()..pdfsOnDevice = files,
        startOnFolders: false,
        recent: library,
        db: db,
        prefsValues: {'onboardingDone': true, ...prefs},
      );
      await tester.tap(find.text('All PDFs'));
      await tester.pumpAndSettle();
      return prefsOut;
    }

    testWidgets('an opened PDF shows how far it has been read', (tester) async {
      await open(
        tester,
        files: [_file('Novel.pdf', day: 2), _file('Menu.pdf')],
        library: [_row('Novel.pdf', favourite: true)],
      );
      expect(find.text('Page 48 of 212'), findsOneWidget);
      // One star filled, for the favourite.
      expect(find.byTooltip('Remove from favourites'), findsOneWidget);
      expect(find.byTooltip('Add to favourites'), findsOneWidget);
    });

    testWidgets('a file changed since it was opened starts afresh', (
      tester,
    ) async {
      await open(
        tester,
        files: [_file('Novel.pdf', size: 4096)],
        library: [_row('Novel.pdf')],
      );
      expect(find.textContaining('Page 48'), findsNothing);
    });

    testWidgets('a PDF starred before it is opened has no progress line', (
      tester,
    ) async {
      await open(
        tester,
        files: [_file('Novel.pdf')],
        library: [_row('Novel.pdf', pages: null, favourite: true)],
      );
      expect(find.textContaining('Page '), findsNothing);
      expect(find.byTooltip('Remove from favourites'), findsOneWidget);
    });

    testWidgets('starring a PDF never opened makes it a favourite', (
      tester,
    ) async {
      final db = AppDatabase(NativeDatabase.memory());
      await open(tester, files: [_file('Menu.pdf')], db: db);
      await tester.tap(find.byTooltip('Add to favourites'));
      final hash = 'hash-of-$_folder/Menu.pdf';
      Document? row;
      for (var i = 0; i < 50 && row == null; i++) {
        await tester.runAsync(() async {
          row = await LibraryRepository(db).findByHash(hash);
        });
        await tester.pump();
      }
      expect(row?.isFavorite, isTrue);
      expect(row?.path, '$_folder/Menu.pdf');
      // Not opened, so not in Recent.
      expect(row?.lastOpenedAt, isNull);
      expect(row?.pageCount, isNull);
    });

    testWidgets('sort and search are remembered', (tester) async {
      await open(
        tester,
        files: [
          _file('Notes b.pdf', day: 1),
          _file('Novel.pdf', day: 3),
          _file('Notes a.pdf', day: 2),
          _file('Menu.pdf', day: 4),
        ],
        prefs: {'allPdfsSort': 'name', 'allPdfsSearch': 'no'},
      );
      expect(find.text('Menu.pdf'), findsNothing);
      final names = ['Notes a.pdf', 'Notes b.pdf', 'Novel.pdf'];
      final tops = [for (final n in names) tester.getTopLeft(find.text(n)).dy];
      expect(tops, orderedEquals([...tops]..sort()));
    });

    testWidgets('a new sort and search are saved', (tester) async {
      final prefs = await open(tester, files: [_file('Menu.pdf')]);
      await tester.enterText(find.byType(TextField), 'men');
      await tester.tap(find.byTooltip('Sort'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Name'));
      await tester.pumpAndSettle();
      expect(prefs.getString('allPdfsSearch'), 'men');
      expect(prefs.getString('allPdfsSort'), 'name');
    });
  });
}
