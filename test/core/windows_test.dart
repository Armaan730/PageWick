import 'dart:io';

import 'package:drift/native.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/platform/windows_document_source.dart';
import 'package:pagewick/core/platform/windows_files.dart';
import 'package:pagewick/core/saving/document_saver.dart';
import 'package:pagewick/core/saving/page_map.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/core/util/file_hash.dart';
import 'package:pagewick/core/util/file_problem.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/library/pdf_mover.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Windows' dialogs: answers with what a test chose.
class _Dialogs extends FileSelectorPlatform {
  String? folder;
  List<String> files = const [];

  @override
  Future<String?> getDirectoryPathWithOptions(
    FileDialogOptions options,
  ) async => folder;

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async => files.isEmpty ? null : XFile(files.first);

  @override
  Future<List<XFile>> openFiles({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async => [for (final file in files) XFile(file)];
}

/// What the Recycle Bin has of [path]: its note and the file itself. Every
/// file there has a "$I…" note with the path it came from.
List<File> _inRecycleBin(String path) {
  final sid = RegExp(r'S-1-[\d-]+')
      .stringMatch(Process.runSync('whoami', ['/user']).stdout as String);
  final bin = Directory('${path.substring(0, 2)}\\\$Recycle.Bin\\$sid');
  for (final note in bin.listSync().whereType<File>()) {
    final name = p.basename(note.path);
    if (!name.startsWith(r'$I')) continue;
    final bytes = note.readAsBytesSync();
    if (bytes.length < 28) continue;
    // Two bytes a letter, after 28 bytes of size, date and length.
    final from = String.fromCharCodes([
      for (var i = 28; i + 1 < bytes.length; i += 2)
        bytes[i] | bytes[i + 1] << 8,
    ]);
    if (from.split('\x00').first != path) continue;
    return [note, File(p.join(bin.path, '\$R${name.substring(2)}'))];
  }
  return const [];
}

/// The real Windows, so only on a Windows PC.
void main() {
  if (!Platform.isWindows) {
    test('Windows', () {}, skip: 'only on Windows');
    return;
  }

  late Directory dir;
  late SettingsStore settings;
  late _Dialogs dialogs;
  late WindowsDocumentSource source;

  setUp(() async {
    // As the app has paths: Windows may call the temporary folder ARMAA~1.
    dir = Directory(
      Directory.systemTemp
          .createTempSync('pagewick_windows')
          .resolveSymbolicLinksSync(),
    );
    SharedPreferences.setMockInitialValues({});
    settings = SettingsStore(await SharedPreferences.getInstance());
    dialogs = _Dialogs();
    source = WindowsDocumentSource(
      settings: settings,
      appStorage: Directory(p.join(dir.path, 'app')),
      dialogs: dialogs,
      documents: () async => Directory(p.join(dir.path, 'Documents')),
      downloads: () async => Directory(p.join(dir.path, 'Downloads')),
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  File file(String path, [String text = '%PDF-1.7']) =>
      File(p.join(dir.path, path))
        ..createSync(recursive: true)
        ..writeAsStringSync(text);

  group('folders', () {
    test('none until one is chosen; cancelling changes nothing', () async {
      expect(await source.hasAllFilesAccess(), isFalse);
      expect(await source.requestAllFilesAccess(), isFalse);
      expect(settings.libraryFolders, isEmpty);
    });

    test('a chosen folder is looked through, hidden ones left out', () async {
      file(r'Books\one.pdf');
      file(r'Books\Old\हिन्दी.PDF');
      file(r'Books\notes.txt');
      file(r'Books\.git\two.pdf');
      final hidden = file(r'Books\Secret\three.pdf').parent;
      Process.runSync('attrib', ['+h', hidden.path]);
      dialogs.folder = p.join(dir.path, 'Books');

      expect(await source.requestAllFilesAccess(), isTrue);
      final pdfs = await source.allPdfs();
      expect(
        pdfs.map((pdf) => p.relative(pdf.path, from: dir.path)),
        unorderedEquals([r'Books\one.pdf', r'Books\Old\हिन्दी.PDF']),
      );
      expect(pdfs.first.sizeBytes, 8);
      expect(pdfs.any((pdf) => pdf.onlineOnly), isFalse);
      expect((await source.storageRoots()).single.kind, StorageKind.folder);
    });

    test('new PDFs show without choosing their folder', () async {
      final path = await source.saveToDocuments(
        file('work.pdf').path,
        'Book.pdf',
      );
      expect(path, p.join(dir.path, 'Documents', 'PageWick', 'Book.pdf'));
      expect((await source.allPdfs()).single.path, path);

      // Not twice when the folder around it is chosen.
      dialogs.folder = p.join(dir.path, 'Documents');
      await source.requestAllFilesAccess();
      expect(await source.storageRoots(), hasLength(1));
      expect(await source.allPdfs(), hasLength(1));
    });

    test(
      'a folder that is gone is skipped, and back when it returns',
      () async {
        file(r'Stick\a.pdf');
        await settings.setLibraryFolders([p.join(dir.path, 'Stick')]);
        final away = Directory(p.join(dir.path, 'Stick'))
            .renameSync(p.join(dir.path, 'Away'));
        expect(await source.allPdfs(), isEmpty);
        away.renameSync(p.join(dir.path, 'Stick'));
        expect(await source.allPdfs(), hasLength(1));
      },
    );

    test('one inside another is only kept once', () {
      expect(withLibraryFolder([r'C:\A\B', r'D:\X'], r'C:\A'), [
        r'D:\X',
        r'C:\A',
      ]);
      expect(withLibraryFolder([r'C:\A'], r'C:\A\B'), [r'C:\A']);
      expect(withLibraryFolder([r'C:\A'], r'c:\a'), [r'C:\A']);
      expect(withLibraryFolder([r'C:\A'], r'C:\AB'), [r'C:\A', r'C:\AB']);
    });
  });

  group('files', () {
    test('the PDF Windows started PageWick with, once', () async {
      final path = p.join(dir.path, 'हिन्दी 100% #1.pdf');
      WindowsDocumentSource.startFiles = [path];
      final started = (await source.takeInitialFile())!;
      expect(await source.resolvePath(started), path);
      expect(started.displayName, 'हिन्दी 100% #1.pdf');
      expect(await source.takeInitialFile(), isNull);
    });

    test('PDFs opened while it runs, and those that came before', () async {
      final window =
          TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
      const channel = MethodChannel('pagewick/files');
      window.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'ready');
        return [r'C:\early.pdf'];
      });
      addTearDown(() => window.setMockMethodCallHandler(channel, null));
      WindowsDocumentSource.startFiles = [r'C:\first.pdf', r'C:\second.pdf'];
      final first = (await source.takeInitialFile())!;
      expect(await source.resolvePath(first), r'C:\first.pdf');

      final opened = <String>[];
      final listening = source.incomingFiles.listen(
        (file) => opened.add(file.displayName!),
      );
      addTearDown(listening.cancel);
      await pumpEventQueue();
      expect(opened, ['second.pdf', 'early.pdf']);

      await window.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(
          const MethodCall('open', [r'C:\बाद.pdf', r'C:\last.pdf']),
        ),
        null,
      );
      await pumpEventQueue();
      expect(opened.skip(2), ['बाद.pdf', 'last.pdf']);
    });

    test('a taken name gets a number, and odd letters go', () async {
      final work = file('work.pdf').path;
      Future<String> save(String name) async =>
          p.basename(await source.saveToDocuments(work, name));
      expect(await save('Book.pdf'), 'Book.pdf');
      expect(await save('Book.pdf'), 'Book (1).pdf');
      expect(await save('What? A:B.pdf'), 'What  A B.pdf');
      expect(
        await Future.wait([save('Two.pdf'), save('Two.pdf')]),
        unorderedEquals(['Two.pdf', 'Two (1).pdf']),
      );
      expect(
        await source.saveToDownloads(work, 'Page.png', mimeType: 'image/png'),
        'Page.png',
      );
    });

    test('pickers hand over copies, choosing a PDF its own path', () async {
      final backup = file('backup.zip', 'zip');
      dialogs.files = [backup.path];
      final copy = (await source.pickFile(mimeTypes: ['application/zip']))!;
      expect(copy, isNot(backup.path));
      // Restore deletes what it was given.
      File(copy).deleteSync();
      expect(backup.existsSync(), isTrue);

      dialogs.files = [file(r'a\x.jpg').path, file(r'b\x.jpg').path];
      final photos = await source.pickImages();
      expect(photos.toSet(), hasLength(2));
      expect(photos.any(dialogs.files.contains), isFalse);

      dialogs.files = [file('book.pdf').path];
      expect(await source.choosePdf(), dialogs.files.single);
      dialogs.files = const [];
      expect(await source.choosePdf(), isNull);
    });

    test('a network path is written as Windows shows it', () {
      expect(plainWindowsPath(r'\\?\UNC\pc\share\a.pdf'), r'\\pc\share\a.pdf');
      expect(plainWindowsPath(r'C:\a.pdf'), r'C:\a.pdf');
    });

    test('Delete goes to the Recycle Bin; an open file stays', () async {
      final gone = file('delete me.pdf', 'recycled').path;
      final busy = file('busy.pdf');
      // Open in another app, as far as Windows can tell.
      final open = busy.openSync(mode: FileMode.append);
      addTearDown(open.closeSync);

      expect(await source.trashFiles([gone, busy.path]), [gone]);
      expect(File(gone).existsSync(), isFalse);
      expect(busy.existsSync(), isTrue);
      final recycled = _inRecycleBin(gone);
      expect(recycled, hasLength(2));
      expect(recycled.last.readAsStringSync(), 'recycled');
      // Nothing of the test's stays in the user's bin.
      for (final file in recycled) {
        file.deleteSync();
      }
    });
  });

  group('a PDF open in the reader', () {
    final pdf = PdfrxPdfService();
    late LibraryRepository library;
    late DocumentSaver saver;
    late String path;
    late OpenedDocument opened;

    setUp(() async {
      await pdfrxInitialize();
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      library = LibraryRepository(db);
      saver = DocumentSaver(
        pdf: pdf,
        library: library,
        source: source,
        hashFile: sha256OfFile,
        backupsDir: Directory(p.join(dir.path, 'backups')),
        workDir: Directory(p.join(dir.path, 'work')),
      );
      path = p.join(dir.path, 'हिन्दी.pdf');
      File('test_assets/form.pdf').copySync(path);
      opened = await OpenDocumentUseCase(
        source: source,
        pdf: pdf,
        library: library,
      )(OpenPath(path), askPassword: () async => null);
      addTearDown(opened.pdf.document.dispose);
    });

    Future<SavedFile> save() => saver.replace(
      path: path,
      oldHash: opened.hash,
      pages: PageMap.identity(opened.pdf.pageCount),
      write: (temp) => pdf.writeUnlockedCopy(path, temp),
    );

    test('is saved over, and put back from its earlier version', () async {
      final before = sha256OfFile(path);
      final saved = await save();
      expect(await sha256OfFile(path), saved.hash);
      expect(await library.findByHash(saved.hash!), isNotNull);
      await saver.restore((await saver.backups()).single);
      expect(await sha256OfFile(path), await before);
    });

    test('is moved', () async {
      final folder = Directory(p.join(dir.path, 'To'))..createSync();
      final moves = await PdfMover(
        source: source,
        library: library,
        saver: saver,
      ).moveTo([path], folder.path);
      expect(File(moves.single.to).existsSync(), isTrue);
      expect(File(path).existsSync(), isFalse);
      expect((await library.findByHash(opened.hash))!.path, moves.single.to);
    });

    test('stays as it is when another app has it open too', () async {
      final before = await sha256OfFile(path);
      final other = File(path).openSync();
      await expectLater(
        save(),
        throwsA(
          isA<SaveFailed>().having(
            (e) => e.failure,
            'failure',
            SaveFailure.noAccess,
          ),
        ),
      );
      other.closeSync();
      expect(await sha256OfFile(path), before);
      expect(
        dir.listSync().where((e) => e.path.endsWith(DocumentSaver.tempSuffix)),
        isEmpty,
      );
    });
  });

  test('why Windows refused a file', () {
    FileProblem of(int code) =>
        FileProblem.of(FileSystemException('', '', OSError('', code)));
    expect(of(3), FileProblem.notFound);
    expect(of(5), FileProblem.noAccess);
    expect(of(32), FileProblem.noAccess);
    expect(of(112), FileProblem.noSpace);
    expect(of(28), FileProblem.other); // Android's "no space"
  });
}
