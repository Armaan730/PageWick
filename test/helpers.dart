import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ColoredBox, Colors;
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pagewick/app/app.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/app_installer.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/platform/ocr_service.dart';
import 'package:pagewick/core/platform/print_job.dart';
import 'package:pagewick/core/platform/scanner_service.dart';
import 'package:pagewick/core/storage/app_storage.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/library/all_pdfs.dart';
import 'package:pagewick/features/library/folder_listing.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/library/pdf_mover.dart';
import 'package:pagewick/features/library/recent_list.dart';
import 'package:pagewick/features/new_pdf/photo_pdf_maker.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/organise/organise_pages_screen.dart';
import 'package:pagewick/features/sign/signature.dart';
import 'package:pagewick/features/sign/signature_store.dart';
import 'package:pagewick/features/updates/app_release.dart';
import 'package:pagewick/features/updates/update_controller.dart';
import 'package:pagewick/features/updates/update_source.dart';

/// What the system running the tests says when the disk is full, and when
/// it doesn't allow something. Android and Windows number them differently.
final diskFull = OSError('Disk full', Platform.isWindows ? 112 : 28);
final notAllowed = OSError('Not allowed', Platform.isWindows ? 5 : 13);

/// A release for update tests.
AppRelease testRelease([String version = '1.2.0', int size = 4]) => AppRelease(
  version: version,
  apkUrl: Uri.parse('https://example.invalid/PageWick-$version.apk'),
  apkSize: size,
  pageUrl: Uri.parse('https://example.invalid/releases/v$version'),
  notes:
      'Bookmarks and a two-page view.\n\n'
      '### Reading\n'
      '- *Bookmarks*: tap the ribbon in the top bar to mark a page, and find '
      'it again in the contents.\n'
      '- Two pages side by side when the phone is on its side.\n\n'
      '### Fixes\n'
      '- The page counter no longer **jumps** while zooming.',
);

/// GitHub, as far as the updater can tell.
class FakeUpdateSource implements UpdateSource {
  FakeUpdateSource({this.release});

  AppRelease? release;
  UpdateCheckException? checkError;
  UpdateDownloadException? downloadError;
  int checks = 0;
  int downloads = 0;

  @override
  Future<AppRelease?> latest() async {
    checks++;
    if (checkError case final error?) throw error;
    return release;
  }

  @override
  Future<void> download(
    AppRelease release,
    File target, {
    void Function(double fraction)? onProgress,
  }) async {
    downloads++;
    if (downloadError case final error?) throw error;
    await target.parent.create(recursive: true);
    await target.writeAsBytes(List.filled(release.apkSize, 7));
    onProgress?.call(0.5);
    onProgress?.call(1);
  }
}

/// The camera scanner: hands back [scans] one at a time (each a list of
/// page paths), and records each call's `fresh`. Unavailable unless
/// [available]; [fails] makes the next scan throw [ScannerUnavailable].
/// Recognises whatever [images] says, in the order asked; an image of a
/// page with no text when it runs out.
class FakeOcr implements OcrService {
  FakeOcr({this.available = true});

  bool available;
  final images = <OcrImage>[];

  @override
  String get engine => 'fake';

  /// The paths asked about, and whether each file was there at the time.
  final asked = <(String, bool)>[];
  Object? error;

  @override
  Future<bool> isAvailable() async => available;

  /// Pages (by the picture's name, page-N.png) that can't be read.
  final failPages = <int>{};

  /// When set, recognising waits for it to complete.
  Completer<void>? hold;

  @override
  Future<OcrImage> recognize(String imagePath) async {
    asked.add((imagePath, File(imagePath).existsSync()));
    await hold?.future;
    if (error case final error?) throw error;
    final page = RegExp(r'page-(\d+)').firstMatch(imagePath)?.group(1);
    if (failPages.contains(int.tryParse(page ?? ''))) {
      throw const OcrFailed('test');
    }
    return images.isEmpty
        ? const OcrImage(width: 1700, height: 2200, lines: [])
        : images.removeAt(0);
  }
}

class FakeScanner implements ScannerService {
  FakeScanner({this.available = false});

  bool available;
  bool fails = false;
  final scans = <List<String>>[];
  final calls = <bool>[];

  @override
  Future<bool> isAvailable() async => available;

  /// When set, the scanner stays open until it completes.
  Completer<void>? hold;
  bool _open = false;

  @override
  Future<List<String>> scan({bool fresh = false}) async {
    // As DocumentScanner.kt: one scan at a time.
    if (_open) throw const ScannerUnavailable('already open');
    calls.add(fresh);
    if (fails) throw const ScannerUnavailable('test');
    _open = true;
    try {
      await hold?.future;
      return scans.isEmpty ? const [] : scans.removeAt(0);
    } finally {
      _open = false;
    }
  }
}

/// Android's installer: records what it was asked to install.
class FakeAppInstaller implements AppInstaller {
  FakeAppInstaller({
    this.allowed = true,
    this.outcome = InstallOutcome.success,
  });

  bool allowed;
  InstallOutcome outcome;
  int settingsOpened = 0;
  final installed = <String>[];

  @override
  Future<bool> canInstall() async => allowed;

  @override
  Future<void> openInstallSettings() async => settingsOpened++;

  @override
  Future<InstallOutcome> install(String apkPath) async {
    installed.add(apkPath);
    return outcome;
  }
}

/// The updater switched on, as in the release app.
UpdaterConfig enabledUpdater({String installed = '1.0.0'}) => UpdaterConfig(
  enabled: true,
  installedVersion: installed,
  downloadDir: Directory.systemTemp.createTempSync('pagewick_updates'),
);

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

  /// What [allPdfs] returns; set by tests. By default the PDFs in
  /// [sampleEntries]: book.pdf at the top, and one in Download.
  List<PdfFileInfo> pdfsOnDevice = samplePdfs;

  @override
  Future<List<PdfFileInfo>> allPdfs() async => pdfsOnDevice;

  /// Files "saved to Downloads": name → a copy of the bytes.
  final downloads = <String, List<int>>{};

  @override
  Future<String> saveToDownloads(
    String path,
    String name, {
    required String mimeType,
  }) async {
    downloads[name] = await File(path).readAsBytes();
    return name;
  }

  /// PDFs "saved to Documents/PageWick": name → a copy of the bytes.
  final documents = <String, List<int>>{};

  @override
  Future<String> saveToDocuments(String path, String name) async {
    documents[name] = await File(path).readAsBytes();
    return '/storage/emulated/0/Documents/PageWick/$name';
  }

  /// Paths passed to [scanFile].
  final scannedFiles = <String>[];

  @override
  Future<void> scanFile(String path) async => scannedFiles.add(path);

  @override
  Future<void> scanFiles(List<String> paths) async =>
      scannedFiles.addAll(paths);

  /// What the photo picker returns, one list per pick; an empty list (or
  /// none left) = the user cancelled. [imagePicks] records `fresh`.
  final pickedImages = <List<String>>[];
  final imagePicks = <bool>[];

  /// When set, the picker stays open until it completes.
  Completer<void>? holdImages;
  bool _imagesOpen = false;

  @override
  Future<List<String>> pickImages({bool fresh = false}) async {
    // As FileBridge.kt: one picker at a time.
    if (_imagesOpen) {
      throw const DocumentAccessException(
        DocumentAccessFailure.io,
        'A picker is already open',
      );
    }
    imagePicks.add(fresh);
    _imagesOpen = true;
    try {
      await holdImages?.future;
      return pickedImages.isEmpty ? const [] : pickedImages.removeAt(0);
    } finally {
      _imagesOpen = false;
    }
  }

  /// What the file picker returns; null = the user cancelled.
  String? pickedFile;
  List<String>? pickedMimeTypes;

  @override
  Future<String?> pickFile({required List<String> mimeTypes}) async {
    pickedMimeTypes = mimeTypes;
    return pickedFile;
  }

  /// What Windows' file dialog returns; null = the user cancelled.
  String? chosenPdf;

  @override
  Future<String?> choosePdf() async => chosenPdf;

  /// Print jobs started: (path, job name, delete after).
  final printed = <(String, String, bool)>[];

  @override
  Future<PrintJob?> printPdf(
    String path, {
    required String jobName,
    required int pageCount,
    required int currentPage,
    bool deleteAfter = false,
  }) async {
    printed.add((path, jobName, deleteAfter));
    printedFrom = currentPage;
    return printJob;
  }

  /// The page that was being read when [printed] was last added to.
  int? printedFrom;

  /// The job the app prints itself, as on Windows.
  PrintJob? printJob;

  /// What was asked to go to the trash, one list per request.
  final trashRequests = <List<String>>[];

  /// Whether Android lets the files go to the trash.
  bool allowTrash = true;

  /// Holds the files back on their way to the trash until it completes.
  Completer<void>? trashGate;

  /// Files that can't be moved to the trash.
  Set<String> trashRefuses = {};

  /// Told which files went to the trash, so a test can update its folders.
  void Function(List<String> paths)? onTrashed;

  @override
  Future<List<String>> trashFiles(List<String> paths) async {
    trashRequests.add(paths);
    if (!allowTrash) return const [];
    await trashGate?.future;
    paths = [
      for (final path in paths)
        if (!trashRefuses.contains(path)) path,
    ];
    onTrashed?.call(paths);
    pdfsOnDevice = [
      for (final pdf in pdfsOnDevice)
        if (!paths.contains(pdf.path)) pdf,
    ];
    return paths;
  }

  @override
  Future<bool> hasAllFilesAccess() async => access;

  @override
  Future<bool> requestAllFilesAccess() async {
    requests++;
    access = grantOnRequest;
    return access;
  }

  /// The phone's storage; tests add an SD card.
  List<StorageRoot> roots = const [
    StorageRoot('/storage/emulated/0', StorageKind.internal),
  ];

  @override
  Future<List<StorageRoot>> storageRoots() async => roots;
}

/// Stands in for pdfrx: no PDFium, just the password flow and outcomes.
class FakePdfService implements PdfService {
  FakePdfService({this.password, this.damaged = false, this.pageCount = 3});

  /// When set, the file is "encrypted" and opens only with this password.
  final String? password;
  bool damaged;

  /// How many pages every file has, except those [writeArranged] wrote.
  int pageCount;

  /// The page count of each file [writeArranged] wrote, by path.
  final _written = <String, int>{};

  /// Files [writeCombined] wrote: they have no password, like the real ones.
  final _unlocked = <String>{};
  int opens = 0;

  @override
  Future<OpenedPdf> open(String path, PdfPasswordProvider askPassword) async {
    opens++;
    if (damaged) throw const PdfDamaged('fake damage');
    if (password != null && !_unlocked.contains(path)) {
      while (true) {
        final attempt = await askPassword();
        if (attempt == null) throw const PasswordCancelled();
        if (attempt == password) break;
      }
    }
    final pages = _written[path] ?? pageCount;
    return OpenedPdf(
      FakePdfDocument(pageCount: pages),
      pageCount: pages,
      isEncrypted: password != null && !_unlocked.contains(path),
      hasTextLayer: true,
    );
  }

  @override
  Future<Uint8List?> renderThumbnailPng(
    PdfDocument document, {
    int width = 160,
  }) async => null;

  /// The pages [pageHasText] says have text of their own; it throws for
  /// [textCheckFails].
  Set<int> pagesWithText = {};
  Set<int> textCheckFails = {};

  @override
  Future<bool> pageHasText(PdfDocument document, int pageNumber) async {
    if (textCheckFails.contains(pageNumber)) {
      throw const PdfException('page failed');
    }
    return pagesWithText.contains(pageNumber);
  }

  /// What [renderPagePng] returns; null means the page couldn't be drawn.
  Uint8List? pagePng = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47]);
  final renderedPages = <int>[];

  /// The pages of [renderedPages] drawn as background work.
  final backgroundPages = <int>[];

  @override
  Future<Uint8List?> renderPagePng(
    PdfDocument document,
    int pageNumber, {
    double dpi = 200,
    int maxSide = 4000,
    bool background = false,
  }) async {
    renderedPages.add(pageNumber);
    if (background) backgroundPages.add(pageNumber);
    return pagePng;
  }

  /// Paths [writeUnlockedCopy] wrote to; set [copyFails] to make it throw.
  final unlockedCopies = <String>[];

  /// What each copy was written from: the file, its password and the turns.
  final unlockedFrom = <(String, String?, int)>[];
  bool copyFails = false;

  @override
  Future<void> writeUnlockedCopy(
    String source,
    String path, {
    String? password,
    int quarterTurns = 0,
  }) async {
    await File(path).writeAsString('%PDF-1.7 unlocked');
    if (copyFails) throw const PdfException('copy failed');
    unlockedCopies.add(path);
    unlockedFrom.add((source, password, quarterTurns));
  }

  /// The pages of every PDF [writeJpegPdf] made, one list per PDF.
  final jpegPdfs = <List<JpegPage>>[];

  @override
  Future<void> writeJpegPdf(
    String path, {
    required int pageCount,
    required Future<JpegPage> Function(int index) pageAt,
  }) async {
    final pages = [for (var i = 0; i < pageCount; i++) await pageAt(i)];
    jpegPdfs.add(pages);
    await File(path).writeAsString('%PDF-1.7 ${pages.length} pages');
  }

  /// Every [writeArranged] call: the pages and the password it was given.
  final arranged = <(List<ArrangedPage>, String?)>[];

  /// Set to make [writeArranged] throw.
  Object? arrangeError;

  @override
  Future<void> writeArranged(
    String sourcePath,
    String path,
    List<ArrangedPage> pages, {
    String? password,
  }) async {
    if (arrangeError case final error?) throw error;
    arranged.add((pages, password));
    _written[path] = pages.length;
    await File(path).writeAsString('%PDF-1.7 arranged $pages');
  }

  /// Every [writeCombined] call's sources.
  final combined = <List<PdfSource>>[];

  @override
  Future<void> writeCombined(String path, List<PdfSource> sources) async {
    if (arrangeError case final error?) throw error;
    combined.add(sources);
    var pages = 0;
    for (final source in sources) {
      pages += _written[source.path] ?? pageCount;
    }
    _written[path] = pages;
    _unlocked.add(path);
    await File(path).writeAsString('%PDF-1.7 combined ${sources.length}');
  }

  /// Every [writeAnnotated] call: the marks and the password it was given.
  final annotated = <(List<PdfMark>, String?)>[];

  /// Set to make [writeAnnotated] throw.
  Object? annotateError;

  @override
  Future<void> writeAnnotated(
    String sourcePath,
    String path,
    List<PdfMark> marks, {
    String? password,
  }) async {
    if (annotateError case final error?) throw error;
    annotated.add((marks, password));
    _written[path] = _written[sourcePath] ?? pageCount;
    await File(path).writeAsString('%PDF-1.7 annotated ${marks.length}');
  }

  /// Every [writeTextLayer] call: the pages and the password it was given.
  final textLayers = <(List<TextLayerPage>, String?)>[];

  /// Set to make [writeTextLayer] throw.
  Object? textLayerError;

  @override
  Future<void> writeTextLayer(
    String sourcePath,
    String path,
    List<TextLayerPage> pages, {
    String? password,
  }) async {
    if (textLayerError case final error?) throw error;
    textLayers.add((pages, password));
    _written[path] = _written[sourcePath] ?? pageCount;
    await File(path).writeAsString('%PDF-1.7 searchable ${pages.length}');
  }

  /// Every [writeStamped] call: the stamps and the password it was given.
  final stamped = <(List<PdfStamp>, String?)>[];

  /// Set to make [writeStamped] throw.
  Object? stampError;

  @override
  Future<void> writeStamped(
    String sourcePath,
    String path,
    List<PdfStamp> stamps, {
    String? password,
  }) async {
    if (stampError case final error?) throw error;
    stamped.add((stamps, password));
    _written[path] = _written[sourcePath] ?? pageCount;
    await File(path).writeAsString('%PDF-1.7 signed ${stamps.length}');
  }

  /// What [openShrinker] gives.
  final shrinker = FakePdfShrinker();

  /// Set to make [openShrinker] throw.
  Object? shrinkError;

  @override
  Future<PdfShrinker> openShrinker(
    String path, {
    required String workPath,
    String? password,
  }) async {
    if (shrinkError case final error?) throw error;
    return shrinker
      .._onWritten = (written) {
        _written[written] = _written[path] ?? pageCount;
        // Its copies have no password.
        _unlocked.add(written);
      };
  }

  /// What [hasDigitalSignature] says.
  bool digitallySigned = false;

  @override
  Future<bool> hasDigitalSignature(String path, {String? password}) async =>
      digitallySigned;

  /// What [readForm] gives (for every file).
  PdfForm form = PdfForm.none;

  /// Every [readForm] call's pages.
  final formReads = <(int, int?)>[];

  @override
  Future<PdfForm> readForm(
    String path, {
    String? password,
    int first = 1,
    int? last,
  }) async {
    formReads.add((first, last));
    return PdfForm(
      kind: form.kind,
      fillingAllowed: form.fillingAllowed,
      widgets: [
        for (final widget in form.widgets)
          if (widget.page >= first && (last == null || widget.page <= last))
            widget,
      ],
    );
  }

  /// Every [writeFilled] call: the values, stamps and password.
  final filled = <(List<PdfFieldEntry>, List<PdfStamp>, String?)>[];

  /// Set to make [writeFilled] throw.
  Object? fillError;

  @override
  Future<void> writeFilled(
    String sourcePath,
    String path,
    List<PdfFieldEntry> entries, {
    List<PdfFieldLook> looks = const [],
    List<PdfStamp> stamps = const [],
    String? password,
  }) async {
    if (fillError case final error?) throw error;
    filled.add((entries, stamps, password));
    _written[path] = _written[sourcePath] ?? pageCount;
    await File(path).writeAsString('%PDF-1.7 filled ${entries.length}');
  }
}

/// A 10 MB PDF whose images get smaller with every level.
class FakePdfShrinker implements PdfShrinker {
  late void Function(String path) _onWritten;

  @override
  int bytesBefore = 10 << 20;
  @override
  bool hasImages = true;
  @override
  ShrinkSample? sample;

  /// How large it is at a level with this sharpness.
  int Function(int dpi) sizeAtDpi = (dpi) => dpi * 10000;

  /// How much larger what [write] makes is than was guessed.
  double off = 1;

  /// Set to hold [write] up until it completes.
  Completer<void>? gate;

  /// Every [write] call's level.
  final writes = <ShrinkLevel>[];
  bool cancelled = false;
  bool disposed = false;

  @override
  Future<void> measure(List<ShrinkLevel> levels) async {}

  @override
  int sizeAt(ShrinkLevel level) => sizeAtDpi(level.dpi);

  @override
  Future<int> write(
    String outPath,
    ShrinkLevel level, {
    void Function(int done, int total)? onProgress,
  }) async {
    writes.add(level);
    onProgress?.call(1, 4);
    await gate?.future;
    if (cancelled) throw const ShrinkCancelled();
    await File(outPath).writeAsString('%PDF-1.7 smaller $level');
    _onWritten(outPath);
    return (sizeAt(level) * off).round();
  }

  @override
  void cancel() => cancelled = true;

  @override
  Future<void> dispose() async => disposed = true;
}

/// A small PDF made of [objects], the first of them its catalog.
Uint8List pdfOf(List<String> objects) {
  final out = StringBuffer('%PDF-1.7\n');
  final starts = <int>[];
  for (final (i, object) in objects.indexed) {
    starts.add(out.length);
    out.write('${i + 1} 0 obj\n$object\nendobj\n');
  }
  final xref = out.length;
  out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final start in starts) {
    out.write('${'$start'.padLeft(10, '0')} 00000 n \n');
  }
  out.write(
    'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n'
    'startxref\n$xref\n%%EOF\n',
  );
  return latin1.encode(out.toString());
}

class FakePdfDocument extends Fake implements PdfDocument {
  FakePdfDocument({int pageCount = 3})
    : pages = [
        for (var page = 1; page <= pageCount; page++)
          FakePdfPage(page, landscape: page == 2),
      ];

  bool disposed = false;

  @override
  String get sourceName => 'file%/a.pdf';

  /// Portrait Letter pages, except page 2, which is landscape.
  @override
  final List<PdfPage> pages;

  @override
  Future<void> dispose() async => disposed = true;
}

/// A page of [FakePdfDocument]: a size, and no rotation of its own.
class FakePdfPage extends Fake implements PdfPage {
  FakePdfPage(this.pageNumber, {bool landscape = false})
    : width = landscape ? 792 : 612,
      height = landscape ? 612 : 792;

  @override
  final int pageNumber;
  @override
  final double width;
  @override
  final double height;
  @override
  PdfPageRotation get rotation => PdfPageRotation.none;
}

/// Saved signatures in memory: the real file never finishes on the test
/// clock.
class FakeSignatureStore implements SignatureStore {
  FakeSignatureStore([this.saved = const []]);

  List<Signature> saved;

  /// Set to make [save] throw.
  Object? error;

  @override
  Future<List<Signature>> load() async => saved;

  @override
  Future<void> save(List<Signature> signatures) async {
    if (error case final error?) throw error;
    saved = signatures;
  }
}

/// A small file that passes the %PDF- check, in a fresh temp folder.
File tempPdf([String name = 'sample.pdf', String body = '']) {
  final dir = Directory.systemTemp.createTempSync('pagewick_test');
  return File('${dir.path}/$name')..writeAsStringSync('%PDF-1.4 $body');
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

/// The PDFs Android's index finds on the fake phone, matching
/// [sampleEntries] (Folders lists folders from these).
final samplePdfs = [
  PdfFileInfo(
    path: '/storage/emulated/0/book.pdf',
    name: 'book.pdf',
    sizeBytes: 1536,
    modified: DateTime(2026, 11, 30),
  ),
  PdfFileInfo(
    path: '/storage/emulated/0/Download/notes.pdf',
    name: 'notes.pdf',
    sizeBytes: 2048,
    modified: DateTime(2026, 11, 1),
  ),
];

/// For screens that read real files: the test clock doesn't advance real I/O,
/// so alternate short real waits with frames until [condition] holds.
Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int attempts = 50,
}) async {
  for (var i = 0; i < attempts && !condition(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

Future<void> pumpUntilFound(WidgetTester tester, Finder finder) =>
    pumpUntil(tester, () => finder.evaluate().isNotEmpty);

Future<void> pumpUntilGone(WidgetTester tester, Finder finder) =>
    pumpUntil(tester, () => finder.evaluate().isEmpty);

/// The home screen opens on Recent; most tests want the folder browser.
Future<void> openFoldersTab(WidgetTester tester) => openTab(tester, 'Folders');

/// Goes to another tab of the library, which the dock shows as an icon.
Future<void> openTab(WidgetTester tester, String name) async {
  await tester.tap(find.byTooltip(name));
  await tester.pumpAndSettle();
}

/// Starts the whole app with a fake platform and in-memory settings.
Future<SharedPreferences> pumpApp(
  WidgetTester tester, {
  FakeDocumentSource? source,
  PdfService? pdf,
  AppDatabase? db,
  List<Document> recent = const [],
  // Recent as it changes; [recent] once if null.
  Stream<List<Document>>? recentStream,
  Set<String> missingPaths = const {},
  Future<String> Function(String path)? hashFile,
  bool startOnFolders = true,
  // False when the app starts into a screen that reads real files (its
  // spinner never settles on the test clock); use pumpUntilFound instead.
  bool settle = true,
  Map<String, Object> prefsValues = const {'onboardingDone': true},
  // App storage (thumbnails, imported copies); a fresh temp folder if null.
  Directory? storage,
  // The updater is off unless a test passes a config (see enabledUpdater).
  UpdaterConfig? updater,
  UpdateSource? updateSource,
  AppInstaller? installer,
  // Photos → PDF; the real one needs Android's image decoder and PDFium.
  PhotoPdfMaker? photoPdfMaker,
  // The camera scanner; none unless a test passes one.
  ScannerService? scanner,
  // Text recognition; none unless a test passes one.
  OcrService? ocr,
  // Saved signatures; none unless a test passes some.
  SignatureStore? signatures,
  // What each folder holds, by path; [sampleEntries] for every folder if
  // null.
  Map<String, List<FolderEntry>>? folders,
  // Moves PDFs in [source]'s list and [folders]; a [FakePdfMover] over
  // them unless a test passes its own.
  PdfMover? mover,
  // Anything else a test needs to swap.
  List<Override> overrides = const [],
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = await SharedPreferences.getInstance();
  final documentSource = source ?? FakeDocumentSource();
  final pdfService = pdf ?? FakePdfService();
  final database = db ?? AppDatabase(NativeDatabase.memory());
  addTearDown(database.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsStoreProvider.overrideWithValue(SettingsStore(prefs)),
        loggerProvider.overrideWithValue(
          AppLogger(Directory.systemTemp.createTempSync('pagewick_test_log')),
        ),
        documentSourceProvider.overrideWithValue(documentSource),
        databaseProvider.overrideWithValue(database),
        appStorageDirProvider.overrideWithValue(
          storage ??
              Directory.systemTemp.createTempSync('pagewick_test_storage'),
        ),
        // drift's live queries don't advance on the test clock.
        recentDocumentsProvider.overrideWith(
          (ref) => recentStream ?? Stream.value(recent),
        ),
        libraryByPathProvider.overrideWith(
          (ref) => Stream.value(groupByPath(recent)),
        ),
        fileExistsProvider.overrideWithValue(
          (path) async => !missingPaths.contains(path),
        ),
        hashFileProvider.overrideWithValue(
          hashFile ?? (path) async => 'hash-of-$path',
        ),
        pdfMoverProvider.overrideWithValue(
          mover ?? FakePdfMover(documentSource, folders: folders),
        ),
        folderContentsProvider.overrideWith(
          (ref, path) async =>
              folders == null ? sampleEntries : folders[path] ?? const [],
        ),
        if (updater != null) updaterConfigProvider.overrideWithValue(updater),
        updateSourceProvider.overrideWithValue(
          updateSource ?? FakeUpdateSource(),
        ),
        appInstallerProvider.overrideWithValue(installer ?? FakeAppInstaller()),
        if (photoPdfMaker != null)
          photoPdfMakerProvider.overrideWithValue(photoPdfMaker),
        scannerServiceProvider.overrideWithValue(scanner ?? FakeScanner()),
        ocrServiceProvider.overrideWithValue(ocr ?? FakeOcr(available: false)),
        signatureStoreProvider.overrideWithValue(
          signatures ?? FakeSignatureStore(),
        ),
        // No PDFium in tests: PDFs and their pages are fakes.
        pdfServiceProvider.overrideWithValue(pdfService),
        pageThumbnailProvider.overrideWithValue(
          (document, page, rotation) => const ColoredBox(color: Colors.white),
        ),
        // A fake hash keeps the pipeline off background isolates in tests.
        openDocumentProvider.overrideWithValue(
          OpenDocumentUseCase(
            source: documentSource,
            pdf: pdfService,
            library: LibraryRepository(database),
            hashFile: (path) async => 'hash-of-$path',
          ),
        ),
        ...overrides,
      ],
      child: const PageWickApp(),
    ),
  );
  if (!settle) return prefs;
  await tester.pumpAndSettle();
  if (startOnFolders && find.byTooltip('Folders').evaluate().isNotEmpty) {
    await openFoldersTab(tester);
  }
  return prefs;
}

/// Moves PDFs in a [FakeDocumentSource]'s list, and in a test's folder map
/// if it has one, instead of on disk.
class FakePdfMover implements PdfMover {
  FakePdfMover(this.fakeSource, {this.folders});

  final FakeDocumentSource fakeSource;
  final Map<String, List<FolderEntry>>? folders;

  /// Each move asked for: the paths and the folder.
  final requests = <(List<String>, String)>[];

  /// Each Undo, with the moves it put back.
  final undone = <List<PdfMove>>[];

  /// Whether the files can be moved.
  bool allow = true;

  /// Holds a move back, as copying to an SD card does, until it completes.
  Completer<void>? gate;

  @override
  Future<List<PdfMove>> moveTo(
    List<String> paths,
    String folder, {
    void Function(int number)? onStart,
  }) async {
    requests.add((paths, folder));
    if (!allow) return const [];
    onStart?.call(1);
    await gate?.future;
    final moves = [
      for (final path in paths)
        (from: path, to: '$folder/${path.split('/').last}'),
    ];
    _apply(moves);
    return moves;
  }

  @override
  Future<List<PdfMove>> undo(List<PdfMove> moves) async {
    undone.add(moves);
    final back = [for (final move in moves) (from: move.to, to: move.from)];
    _apply(back);
    return back;
  }

  void _apply(List<PdfMove> moves) {
    String folderOf(String path) => path.substring(0, path.lastIndexOf('/'));
    for (final move in moves) {
      fakeSource.pdfsOnDevice = [
        for (final pdf in fakeSource.pdfsOnDevice)
          pdf.path == move.from
              ? PdfFileInfo(
                  path: move.to,
                  name: pdf.name,
                  sizeBytes: pdf.sizeBytes,
                  modified: pdf.modified,
                )
              : pdf,
      ];
      final map = folders;
      if (map == null) continue;
      final from = map[folderOf(move.from)] ?? const [];
      final entry = from.where((e) => e.path == move.from).firstOrNull;
      if (entry == null) continue;
      map[folderOf(move.from)] = [
        for (final e in from)
          if (e != entry) e,
      ];
      map[folderOf(move.to)] = [
        ...?map[folderOf(move.to)],
        FolderEntry(
          path: move.to,
          isDirectory: false,
          modified: entry.modified,
          sizeBytes: entry.sizeBytes,
        ),
      ];
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
