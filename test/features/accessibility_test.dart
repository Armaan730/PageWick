import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pagewick/app/parts/floating_dock.dart';
import 'package:pagewick/features/annotations/annotation_history.dart';
import 'package:pagewick/features/annotations/annotations_repository.dart';
import 'package:pagewick/features/combine/combine_screen.dart';
import 'package:pagewick/features/compress/compress_screen.dart';
import 'package:pagewick/features/compress/compress_sizes.dart';
import 'package:pagewick/features/library/all_pdfs.dart';
import 'package:pagewick/features/forms/form_bars.dart';
import 'package:pagewick/features/forms/form_filling.dart';
import 'package:pagewick/features/forms/type_on_page_bar.dart';
import 'package:pagewick/features/library/folder_browser.dart';
import 'package:pagewick/features/library/folder_listing.dart';
import 'package:pagewick/features/library/folders_tab.dart';
import 'package:pagewick/features/new_pdf/crop_screen.dart';
import 'package:pagewick/features/new_pdf/page_setup.dart';
import 'package:pagewick/features/new_pdf/photos_to_pdf_screen.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/ocr/ocr_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/opening/password_dialog.dart';
import 'package:pagewick/features/organise/organise_pages_screen.dart';
import 'package:pagewick/features/reader/document_info_sheet.dart';
import 'package:pagewick/features/reader/floating_bars.dart';
import 'package:pagewick/features/reader/go_to_page_dialog.dart';
import 'package:pagewick/features/reader/page_colour_sheet.dart';
import 'package:pagewick/features/reader/reader_menu.dart';
import 'package:pagewick/features/split/extract_pages_screen.dart';
import 'package:pagewick/features/sign/draw_signature_screen.dart';
import 'package:pagewick/features/sign/pick_stamp_sheet.dart';
import 'package:pagewick/features/sign/signature.dart';
import 'package:pagewick/features/sign/signature_pad.dart';
import 'package:pagewick/features/sign/signed_sheet.dart';
import 'package:pagewick/features/sign/signing.dart';
import 'package:pagewick/features/sign/signing_bars.dart';
import 'package:pagewick/features/sign/stamps.dart';
import 'package:pagewick/features/updates/update_ui.dart';
import 'package:path/path.dart' as p;

import '../helpers.dart';
import 'form_filling_test.dart' show formOf, widget;
import 'sign_test.dart' show testSignature;

/// A screen size, as Android reports it (logical pixels).
class Screen {
  const Screen(this.name, this.width, this.height);
  final String name;
  final double width;
  final double height;
}

const phone = Screen('phone', 411, 914);
const phoneLandscape = Screen('phone landscape', 914, 411);
const tablet = Screen('tablet', 800, 1280);
const tabletLandscape = Screen('tablet landscape', 1280, 800);

Document _doc(String name, {int lastPage = 3, bool favourite = false}) =>
    Document(
      hash: name,
      path: '/storage/emulated/0/Download/$name',
      sourceKind: SourceKind.path,
      displayName: name,
      sizeBytes: 1,
      mtime: DateTime(2026),
      pageCount: 120,
      isEncrypted: false,
      lastOpenedAt: DateTime(2026, 12, 1),
      lastPage: lastPage,
      isFavorite: favourite,
    );

final _recent = [
  // A favourite, so the section headings and stars are checked too.
  _doc('Cookbook.pdf', lastPage: 12, favourite: true),
  _doc('A field guide to the birds of the eastern seaboard.pdf', lastPage: 67),
  _doc('Invoice 2026-11.pdf', lastPage: 1),
];

PdfFileInfo _file(String name) => PdfFileInfo(
  path: '/storage/emulated/0/Download/$name',
  name: name,
  sizeBytes: 2048,
  modified: DateTime(2026, 11, 20),
);

const _storage = '/storage/emulated/0';
const _download = '$_storage/Download';
const _bills = '$_download/Bills';
const _longFolder = '$_download/Scans from the office printer, December';
const _sdCard = '/storage/1234-ABCD';

/// A PDF in a subfolder, so Download has a folder row with pages and a pin.
final _inBills = PdfFileInfo(
  path: '$_bills/Electricity bill, November 2026 (paid).pdf',
  name: 'Electricity bill, November 2026 (paid).pdf',
  sizeBytes: 2048,
  modified: DateTime(2026, 11, 21),
);

/// The phone's folders: Download with a subfolder, an empty folder with a
/// long name, and the two PDFs All PDFs lists.
Map<String, List<FolderEntry>> _folders() {
  FolderEntry folder(String path) =>
      FolderEntry(path: path, isDirectory: true, modified: DateTime(2026));
  FolderEntry file(PdfFileInfo pdf) => FolderEntry(
    path: pdf.path,
    isDirectory: false,
    modified: pdf.modified,
    sizeBytes: pdf.sizeBytes,
  );
  return {
    _storage: [folder(_download), folder('$_storage/Documents')],
    _download: [
      folder(_bills),
      folder(_longFolder),
      file(_file('Quarterly report, final version (signed).pdf')),
      file(_file('menu.pdf')),
    ],
    _bills: [file(_inBills)],
  };
}

/// The document the reader's tools work on.
final _opened = OpenedDocument(
  hash: 'Cookbook.pdf',
  path: '/storage/emulated/0/Download/Cookbook.pdf',
  displayName: 'Cookbook.pdf',
  pdf: OpenedPdf(
    FakePdfDocument(pageCount: 12),
    pageCount: 12,
    isEncrypted: false,
    hasTextLayer: true,
  ),
);

final _highlight = Annotation(
  id: 1,
  hash: 'Cookbook.pdf',
  page: 1,
  kind: AnnotationKind.highlight,
  color: 0xFFFFD54F,
  geometry: '[]',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

/// A database nothing is written to, closed after the test.
AppDatabase _unusedDatabase() {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  return db;
}

/// App storage with one earlier version of a PDF kept, as after a save.
Directory _storageWithAVersion() {
  final storage = Directory.systemTemp.createTempSync('pagewick_a11y');
  final folder = Directory(
    p.join(storage.path, 'backups', '20261207-113000-000000'),
  )..createSync(recursive: true);
  File(p.join(folder.path, 'Cookbook.pdf')).writeAsStringSync('%PDF v1');
  File(p.join(folder.path, 'backup.json')).writeAsStringSync(
    jsonEncode({
      'originalPath': '/storage/emulated/0/Download/Cookbook.pdf',
      'name': 'Cookbook.pdf',
      'savedAt': '2026-12-07T11:30:00.000',
      'hash': 'Cookbook.pdf',
      'library': {'document': null, 'bookmarks': [], 'annotations': []},
    }),
  );
  return storage;
}

void _push(WidgetTester tester, Widget screen) =>
    Navigator.of(_context(tester))
        .push(MaterialPageRoute<void>(builder: (_) => screen));

/// Settings, then one of its rows.
/// Taps a library tab. Where bars float, only the one that's on shows its
/// name.
Future<void> _tapTab(WidgetTester tester, String name) => tester.tap(
  find.text(name).evaluate().isEmpty ? find.byTooltip(name) : find.text(name),
);

Future<void> _openSetting(WidgetTester tester, String name) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
  final row = find.text(name);
  await tester.scrollUntilVisible(row, 200);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Future<void> _openEarlierVersions(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
  final versions = find.text('Earlier versions of PDFs');
  await tester.scrollUntilVisible(versions, 200);
  await tester.ensureVisible(versions);
  await tester.pumpAndSettle();
  await tester.tap(versions);
  await pumpUntilFound(tester, find.text('Cookbook.pdf'));
  await tester.pumpAndSettle();
}

/// How to reach each screen from a fresh start.
final Map<String, Future<void> Function(WidgetTester)> screens = {
  'Home': (tester) async {},
  'Recent, See all': (tester) async {
    await tester.tap(find.bySemanticsLabel('See all recent PDFs'));
    await tester.pumpAndSettle();
  },
  'All PDFs': (tester) async {
    await _tapTab(tester, 'All PDFs');
    await tester.pumpAndSettle();
  },
  // The selection bar in the tabs' place, a selected row.
  'All PDFs, selecting': (tester) async {
    await _tapTab(tester, 'All PDFs');
    await tester.pumpAndSettle();
    final first = find.textContaining('Quarterly report');
    await _reveal(tester, first);
    await tester.longPress(first);
    await tester.pumpAndSettle();
  },
  // Move's folders: a tree with arrows, one greyed.
  'Move to': (tester) async {
    await _tapTab(tester, 'All PDFs');
    await tester.pumpAndSettle();
    final first = find.textContaining('Quarterly report');
    await _reveal(tester, first);
    await tester.longPress(first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move'));
    await tester.pumpAndSettle();
  },
  'All PDFs, as a grid': (tester) async {
    await _tapTab(tester, 'All PDFs');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show as grid'));
    await tester.pumpAndSettle();
  },
  // With a heading per letter and the letter rail.
  'All PDFs, by name': (tester) async {
    await _tapTab(tester, 'All PDFs');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sort'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Name'));
    await tester.pumpAndSettle();
  },
  'Folders': (tester) async {
    await _tapTab(tester, 'Folders');
    await tester.pumpAndSettle();
  },
  // Pinned, then All folders.
  'Folders, one pinned': (tester) async {
    await _tapTab(tester, 'Folders');
    await tester.pumpAndSettle();
    final pin = find.byTooltip('Pin Download');
    if (pin.evaluate().isNotEmpty) {
      await tester.tap(pin);
    } else {
      // Where bars float, the pin is inside the folder.
      await _reveal(tester, find.text('Download'));
      await tester.tap(find.text('Download'));
      await tester.pumpAndSettle();
      await tester.tap(pin);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
    }
    await tester.pumpAndSettle();
  },
  // The phone's storage, with every folder.
  'Storage': (tester) async {
    await _tapTab(tester, 'Folders');
    await tester.pumpAndSettle();
    final storage = find.text('Storage');
    await tester.ensureVisible(storage);
    await tester.pumpAndSettle();
    await tester.tap(storage);
    await tester.pumpAndSettle();
  },
  'a folder': (tester) async {
    await _tapTab(tester, 'Folders');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
  },
  // Show as grid inside a folder (shared with All PDFs).
  'a folder, as a grid': (tester) async {
    await _openDownload(tester);
    await tester.tap(find.byTooltip('Show as grid'));
    await tester.pumpAndSettle();
  },
  // The selection bar on the folder's own screen.
  'a folder, selecting': (tester) async {
    await _openDownload(tester);
    final first = find.textContaining('Quarterly report');
    await _reveal(tester, first);
    await tester.longPress(first);
    await tester.pumpAndSettle();
  },
  // A path of three parts, the first a menu of storages.
  'a subfolder': (tester) async {
    await _openDownload(tester);
    await tester.tap(find.text('Bills'));
    await tester.pumpAndSettle();
  },
  'an empty folder': (tester) async {
    await _openDownload(tester);
    final empty = find.textContaining('Scans from the office');
    await _reveal(tester, empty);
    await tester.tap(empty);
    await tester.pumpAndSettle();
  },
  'the storage menu': (tester) async {
    await _openDownload(tester);
    await tester.tap(find.byTooltip('Choose storage'));
    await tester.pumpAndSettle();
  },
  // A folder opened in Move's tree, its subfolders stepped in.
  'Move to, a folder opened': (tester) async {
    await _openDownload(tester);
    final first = find.textContaining('Quarterly report');
    await _reveal(tester, first);
    await tester.longPress(first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show folders in Download'));
    await tester.pumpAndSettle();
  },
  'All PDFs, no favourites': (tester) async {
    await _tapTab(tester, 'All PDFs');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Favourites'));
    await tester.pumpAndSettle();
  },
  'Settings': (tester) async {
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
  },
  'About': (tester) async {
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final about = find.text('About PageWick');
    await tester.scrollUntilVisible(about, 200);
    await tester.ensureVisible(about);
    await tester.pumpAndSettle();
    await tester.tap(about);
    await tester.pumpAndSettle();
  },
  'New PDF': (tester) async {
    // Straight in: the photo picker is Android's own screen. Enough photos
    // for the page grid to scroll.
    Navigator.of(_context(tester)).push(
      MaterialPageRoute<void>(
        builder: (_) => PhotosToPdfScreen(
          photos: [for (var i = 1; i <= 9; i++) '/cache/photos/$i.jpg'],
        ),
      ),
    );
    await tester.pumpAndSettle();
  },
  'New PDF, a page selected': (tester) async {
    await screens['New PDF']!(tester);
    // At 200% text in landscape the pages start below the fold.
    final page = find.bySemanticsLabel(RegExp('^Page 2 of'));
    await tester.scrollUntilVisible(
      page,
      100,
      scrollable: find.byType(Scrollable).last,
    );
    // In landscape the page is taller than the space left for it.
    await tester.ensureVisible(page);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getTopLeft(page) + const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.pumpAndSettle();
  },
  'Crop photo': (tester) async {
    // A real photo: the frame and its edges only show once it's read.
    final photo = File('${Directory.systemTemp.path}/pagewick_a11y_crop.png')
      ..writeAsBytesSync(img.encodePng(img.Image(width: 400, height: 300)));
    Navigator.of(_context(tester)).push(
      MaterialPageRoute<void>(
        builder: (_) => CropScreen(page: PhotoPage(photo.path)),
      ),
    );
    await tester.pumpAndSettle();
    await pumpUntilFound(tester, find.bySemanticsLabel('Top edge'));
    await tester.pumpAndSettle();
  },
  'Organise pages': (tester) async {
    _push(tester, OrganisePagesScreen(document: _opened));
    await pumpUntilFound(tester, find.bySemanticsLabel(RegExp('^Page 1')));
    await tester.pumpAndSettle();
  },
  'Organise pages, a page selected': (tester) async {
    await screens['Organise pages']!(tester);
    final page = find.bySemanticsLabel(RegExp('^Page 1')).first;
    // In landscape the page is taller than the space left for it.
    await tester.ensureVisible(page);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getTopLeft(page) + const Offset(20, 20));
    await tester.pumpAndSettle();
  },
  'Extract pages': (tester) async {
    _push(tester, ExtractPagesScreen(document: _opened));
    await tester.pumpAndSettle();
    // At 200% text in landscape the field starts below the fold.
    await tester.scrollUntilVisible(
      find.byType(TextField),
      100,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.enterText(find.byType(TextField), '1-3, 99');
    await tester.pumpAndSettle();
  },
  'Split': (tester) async {
    _push(tester, ExtractPagesScreen(document: _opened));
    await tester.pumpAndSettle();
    // Where bars float, the ways to split are beside Extract pages.
    final split = find.text('Split');
    await tester.tap(
      split.evaluate().isEmpty ? find.text('Every few pages') : split,
    );
    await tester.pumpAndSettle();
  },
  'Combine PDFs': (tester) async {
    _push(tester, CombineScreen(first: _opened));
    await tester.pumpAndSettle();
  },
  'Combine PDFs, with nothing yet': (tester) async {
    _push(tester, const CombineScreen());
    await tester.pumpAndSettle();
  },
  'Compress PDF': _openCompress,
  'Compress PDF, a size limit': (tester) async {
    await _openCompress(tester);
    await _openTool(tester, 'Fit a size limit');
    await tester.tap(find.widgetWithText(ChoiceChip, '2 MB'));
    await tester.pumpAndSettle();
  },
  'Compress PDF, another limit': (tester) async {
    await screens['Compress PDF, a size limit']!(tester);
    await tester.tap(find.text('Other…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '0.1');
    await tester.pumpAndSettle();
  },
  'Compress PDF, saving': (tester) async {
    await _openCompress(tester);
    _pdf(tester).shrinker.gate = Completer();
    await tester.tap(find.text('Save smaller copy'));
    await pumpUntil(
      tester,
      () => find.text('Image 1 of 4').evaluate().isNotEmpty,
    );
  },
  'Compress PDF, saved': (tester) async {
    await _openCompress(tester);
    await tester.tap(find.text('Save smaller copy'));
    await pumpUntil(
      tester,
      () => find.text('Share copy').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
  },
  'Compress PDF, already small': (tester) async {
    _pdf(tester).shrinker.hasImages = false;
    await _openCompress(tester);
  },
  'Earlier versions': _openEarlierVersions,
  'Draw your signature': (tester) async {
    _push(tester, const DrawSignatureScreen());
    await tester.pumpAndSettle();
  },
  'Draw your signature, drawn': (tester) async {
    await screens['Draw your signature']!(tester);
    final pad = find.byType(SignaturePad);
    await tester.ensureVisible(pad);
    await tester.pumpAndSettle();
    // Near its top: at 200% text in landscape the rest is below the fold.
    await tester.dragFrom(
      tester.getTopLeft(pad) + const Offset(60, 30),
      const Offset(80, 20),
    );
    await tester.pumpAndSettle();
  },
  // The reader's bars while signing (the reader itself needs PDFium).
  'signing, one to place': (tester) async {
    _pushSigning(tester).hold(SignatureStamp(testSignature()));
    await tester.pumpAndSettle();
  },
  'signing, one selected': (tester) async {
    _pushSigning(tester)
      ..hold(SignatureStamp(testSignature()))
      ..place(1, const Size(612, 792), const Offset(300, 400));
    await tester.pumpAndSettle();
  },
  'signing, two placed': (tester) async {
    _pushSigning(tester)
      ..hold(SignatureStamp(testSignature()))
      ..place(1, const Size(612, 792), const Offset(300, 400))
      ..hold(DateStamp('20 December 2026'))
      ..place(1, const Size(612, 792), const Offset(300, 600))
      ..select(null);
    await tester.pumpAndSettle();
  },
  'typing on the page, text selected': (tester) async {
    _pushTyping(tester)
      ..startTyping()
      ..put(1, const Size(612, 792), const Offset(300, 400), TextStamp('Ada'));
    await tester.pumpAndSettle();
  },
  'typing on the page, ticks': (tester) async {
    _pushTyping(tester)
      ..startTyping()
      ..setTool(TypeTool.tick);
    await tester.pumpAndSettle();
  },
  // The reader's bars while filling in a form.
  'filling in, the card': (tester) async {
    _pushForm(tester);
    await tester.pumpAndSettle();
  },
  'filling in, the bar': (tester) async {
    _pushForm(tester)
      ..start()
      ..choose('moving', 1);
    await tester.pumpAndSettle();
  },
  'filling in, a list': (tester) async {
    _pushForm(tester)
      ..start()
      ..type('moving');
    await tester.pumpAndSettle();
  },
  'filling in, typing': (tester) async {
    _pushForm(tester)
      ..start()
      ..type('applicant.name');
    await tester.pumpAndSettle();
  },
};

/// The form the form-filling screens show.
final _form = formOf([
  widget('applicant.name', PdfFieldKind.text, label: 'Full name'),
  widget('applicant.phone', PdfFieldKind.text, index: 1, top: 650),
  widget(
    'moving',
    PdfFieldKind.comboBox,
    index: 2,
    top: 600,
    options: [' ', 'January 2027', 'February 2027'],
  ),
]);

/// A screen with filling in's bars and card.
FormFillingController _pushForm(WidgetTester tester) {
  _push(
    tester,
    Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(FloatingTopBar.height),
        child: FormTopBar(document: _opened, onClose: () {}),
      ),
      body: Align(
        alignment: Alignment.bottomCenter,
        child: FormCard(document: _opened, onFill: () {}),
      ),
      bottomNavigationBar: FormBottomBar(
        document: _opened,
        onSave: () {},
        onPanelSize: (_) {},
      ),
    ),
  );
  final container = ProviderScope.containerOf(_context(tester));
  final kept = container.listen(formFillingProvider(_opened), (_, _) {});
  addTearDown(kept.close);
  return container.read(formFillingProvider(_opened).notifier)..setForm(_form);
}

/// A screen with the bars for typing on a form without fields.
SigningController _pushTyping(WidgetTester tester) {
  _push(
    tester,
    Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(FloatingTopBar.height),
        child: SigningTopBar(
          document: _opened,
          title: 'Fill in form',
          closeTooltip: 'Stop filling in',
          onClose: () {},
        ),
      ),
      bottomNavigationBar: TypeOnPageBar(
        document: _opened,
        onSave: () {},
        onPanelSize: (_) {},
      ),
    ),
  );
  final container = ProviderScope.containerOf(_context(tester));
  final kept = container.listen(signingProvider(_opened), (_, _) {});
  addTearDown(kept.close);
  return container.read(signingProvider(_opened).notifier);
}

/// A screen with signing's bars, and what they follow.
SigningController _pushSigning(WidgetTester tester) {
  _push(
    tester,
    Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(FloatingTopBar.height),
        child: SigningTopBar(
          document: _opened,
          title: 'Sign',
          closeTooltip: 'Stop signing',
          onClose: () {},
        ),
      ),
      bottomNavigationBar: SigningBottomBar(
        document: _opened,
        onPick: () {},
        onAdd: (_) {},
        onDate: () {},
        onSave: () {},
      ),
    ),
  );
  final container = ProviderScope.containerOf(_context(tester));
  final kept = container.listen(signingProvider(_opened), (_, _) {});
  addTearDown(kept.close);
  return container.read(signingProvider(_opened).notifier);
}

/// Dialogs and sheets, opened over the home screen. The reader's own ones
/// are opened directly (the reader needs PDFium).
final overlays = <String, Future<void> Function(WidgetTester)>{
  for (final row in ['Style', 'Theme', 'PDFs open with', 'Page colour'])
    "Settings' $row sheet": (tester) => _openSetting(tester, row),
  "Material's colours and schemes": (tester) async {
    await _openSetting(tester, 'Style');
    await tester.ensureVisible(find.text('Material').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Material').last);
    await tester.pumpAndSettle();
  },
  "an earlier version's actions": (tester) async {
    await _openEarlierVersions(tester);
    await tester.tap(find.text('Cookbook.pdf'));
    await tester.pumpAndSettle();
  },
  'Add PDFs to combine': (tester) async {
    _push(tester, const CombineScreen());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add PDFs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add PDFs'));
    await tester.pumpAndSettle();
  },
  "a new PDF's pages": (tester) async {
    await screens['New PDF']!(tester);
    await tester.tap(find.byIcon(Icons.tune));
    await tester.pumpAndSettle();
  },
  "a new PDF's name": (tester) async {
    await screens['New PDF']!(tester);
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
  },
  'where to move pages': (tester) async {
    await screens['Organise pages, a page selected']!(tester);
    await tester.tap(find.text('Move'));
    await tester.pumpAndSettle();
  },
  'the New PDF menu': (tester) async {
    await _tapTab(tester, 'All PDFs');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('New PDF'));
    await tester.pumpAndSettle();
  },
  'the missing-file sheet': (tester) async {
    final missing = find.bySemanticsLabel(RegExp('^Invoice 2026-11.pdf'));
    await tester.ensureVisible(missing);
    await tester.pumpAndSettle();
    await tester.tap(missing);
    await tester.pumpAndSettle();
  },
  "a card's menu": (tester) async {
    await tester.longPress(
      find.bySemanticsLabel(RegExp('^(Continue reading )?Cookbook.pdf')).first,
    );
    await tester.pumpAndSettle();
  },
  'the PDF picker': (tester) async {
    await _openTool(tester, 'Compress PDF');
  },
  'the scanned PDF picker, empty': (tester) async {
    await _openTool(tester, 'Recognise text');
  },
  'the question before deleting PDFs': (tester) async {
    await _tapTab(tester, 'All PDFs');
    await tester.pumpAndSettle();
    final first = find.textContaining('Quarterly report');
    await _reveal(tester, first);
    await tester.longPress(first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
  },
  'the sort menu': (tester) async {
    await _tapTab(tester, 'All PDFs');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sort'));
    await tester.pumpAndSettle();
  },
  'Go to page': (tester) async {
    showGoToPageDialog(_context(tester), pageCount: 120);
    await tester.pumpAndSettle();
  },
  'the password dialog': (tester) async {
    showPasswordDialog(
      _context(tester),
      fileName: 'Statement 2026-11.pdf',
      wrongPassword: true,
    );
    await tester.pumpAndSettle();
  },
  "the reader's menu": (tester) async {
    showReaderMenu(
      _context(tester),
      document: _opened,
      history: AnnotationHistory(AnnotationsRepository(_unusedDatabase())),
      actions: ReaderMenuActions(
        onUndo: () {},
        onRedo: () {},
        onShowInfo: () {},
        onRecogniseText: () {},
        onFillIn: () {},
        onSign: () {},
        onOrganise: () {},
        onExtract: () {},
        onCombine: () {},
        onEarlierVersions: () {},
        onShare: () {},
        onCompress: () {},
        onPrint: () {},
        onSavePageImage: () {},
        onSaveAnnotated: () {},
        onSaveSearchable: () {},
      ),
    );
    await tester.pumpAndSettle();
  },
  'what to sign with': (tester) async {
    showPickStampSheet(_context(tester), document: _opened);
    await tester.pumpAndSettle();
  },
  'the signed copy, saved': (tester) async {
    showSignedSheet(
      _context(tester),
      document: _opened,
      name: 'A field guide to the birds of the seaboard (signed).pdf',
      placed: [
        PlacedStamp(
          page: 1,
          stamp: SignatureStamp(testSignature()),
          rect: const Rect.fromLTWH(100, 100, 200, 60),
        ),
      ],
      onShare: () {},
    );
    await tester.pumpAndSettle();
  },
  'the page colour sheet': (tester) async {
    showPageColourSheet(_context(tester));
    await tester.pumpAndSettle();
  },
  'the update question': (tester) async {
    showUpdateQuestion(_context(tester));
    await tester.pumpAndSettle();
  },
  'the update sheet': (tester) async {
    await _checkForUpdates(tester);
  },
  "what's new in this version": (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'PageWick',
      packageName: 'com.armaan730.pagewick',
      version: '1.4.0',
      buildNumber: '1',
      buildSignature: '',
    );
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final row = find.text("What's new");
    // The changelog is read from a real file.
    await pumpUntilFound(tester, find.text("What's new", skipOffstage: false));
    await tester.scrollUntilVisible(row, 200);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
  },
  'the update bar': (tester) async {
    await _checkForUpdates(tester);
    Navigator.of(_context(tester)).pop(); // the sheet
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
  },
  'the document info sheet': (tester) async {
    showDocumentInfoSheet(
      _context(tester),
      DocumentInfo(
        name: 'Statement 2026-11.pdf',
        pageCount: 5,
        path: '/data/imported/Statement 2026-11.pdf',
        sourceKind: SourceKind.imported,
        isEncrypted: true,
        hasTextLayer: true,
        sizeBytes: 8350,
        modified: DateTime(2026, 12, 1, 9, 30),
      ),
    );
    await tester.pumpAndSettle();
  },
};

/// Scrolls the list on screen (All PDFs or a folder) until [target] is
/// built and in view: at 200% text in landscape it can start well below.
Future<void> _reveal(WidgetTester tester, Finder target) async {
  final list = find
      .descendant(
        of: find.byWidgetPredicate(
          (w) => w is AllPdfsTab || w is FoldersTab || w is FolderBrowserScreen,
        ),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      )
      .last;
  await tester.scrollUntilVisible(target, 100, scrollable: list);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

/// Folders → Download.
Future<void> _openDownload(WidgetTester tester) async {
  await _tapTab(tester, 'Folders');
  await tester.pumpAndSettle();
  final download = find.text('Download');
  await tester.ensureVisible(download.first);
  await tester.pumpAndSettle();
  await tester.tap(download.first);
  await tester.pumpAndSettle();
}

/// Taps a tool on Home, below the fold at 200% text.
FakePdfService _pdf(WidgetTester tester) =>
    ProviderScope.containerOf(_context(tester)).read(pdfServiceProvider)
        as FakePdfService;

Future<void> _openCompress(WidgetTester tester) async {
  final picture = img.encodeJpg(img.Image(width: 38, height: 20));
  _pdf(tester).shrinker.sample = ShrinkSample(
    before: picture,
    after: {for (final level in compressLevels) level: picture},
    piece: const Rect.fromLTRB(0, 0, 1, 1),
    quarterTurns: 0,
  );
  _push(tester, CompressScreen(document: _opened));
  await pumpUntilFound(tester, find.byType(CompressScreen));
  // The working folder is made for real.
  await pumpUntilGone(tester, find.byType(CircularProgressIndicator));
  await tester.pumpAndSettle();
}

Future<void> _openTool(WidgetTester tester, String name) async {
  final tool = find.text(name);
  await tester.scrollUntilVisible(
    tool,
    200,
    scrollable: find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tap(tool);
  await tester.pumpAndSettle();
}

/// Settings → Check for updates, which finds 1.2.0 and opens its sheet.
Future<void> _checkForUpdates(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
  final check = find.text('Check for updates');
  await tester.scrollUntilVisible(check, 200);
  await tester.ensureVisible(check);
  await tester.pumpAndSettle();
  await tester.tap(check);
  await tester.pumpAndSettle();
}

BuildContext _context(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).first);

Future<void> _start(
  WidgetTester tester, {
  required Screen screen,
  required double textScale,
  String style = 'expressive',
  String theme = 'light',
  bool onboarding = false,
}) async {
  tester.view.devicePixelRatio = 2.625;
  tester.view.physicalSize = Size(screen.width, screen.height) * 2.625;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpApp(
    tester,
    source: FakeDocumentSource(access: !onboarding)
      ..pdfsOnDevice = [
        _file('Quarterly report, final version (signed).pdf'),
        _file('menu.pdf'),
        _inBills,
      ]
      // An SD card too, so its row and the storage menu are checked.
      ..roots = [
        const StorageRoot(_storage, StorageKind.internal),
        const StorageRoot(_sdCard, StorageKind.sdCard),
      ],
    folders: _folders(),
    startOnFolders: false,
    recent: _recent,
    missingPaths: {_recent.last.path},
    // The updater on, as in the release app, but not checking by itself.
    updater: enabledUpdater(),
    updateSource: FakeUpdateSource(release: testRelease()),
    // A phone with Google Play services: New PDF is a menu, and the New PDF
    // screen has Scan more pages.
    scanner: FakeScanner(available: true),
    // The reader's menu follows the document's annotations and recognised
    // pages, and drift's live queries never close on the test clock. One of
    // each, so their rows are checked.
    overrides: [
      annotationsProvider.overrideWith(
        (ref, hash) => Stream.value([_highlight]),
      ),
      recognisedPageCountProvider.overrideWith((ref, hash) => Stream.value(1)),
      recognisedTextCountProvider.overrideWith((ref, hash) => Stream.value(1)),
    ],
    storage: _storageWithAVersion(),
    signatures: FakeSignatureStore([
      testSignature(),
      testSignature('b', SignatureKind.initials),
    ]),
    // As many pages as the document the reader's tools are given.
    pdf: FakePdfService(pageCount: 12),
    prefsValues: {
      'updateChecks': false,
      'onboardingDone': !onboarding,
      'appStyle': style,
      // "black" is dark with black backgrounds.
      'themeMode': theme == 'black' ? 'dark' : theme,
      'blackBackgrounds': theme == 'black',
    },
  );
}

/// Scrolls the screen's main list to the end, a viewport at a time, and
/// runs [check] at each stop, so lazily built rows are checked too.
Future<void> _throughList(
  WidgetTester tester,
  Future<void> Function() check,
) async {
  // The screen's own list, not a row that slides sideways.
  final lists = find.byWidgetPredicate(
    (w) =>
        w is Scrollable &&
        axisDirectionToAxis(w.axisDirection) == Axis.vertical,
  );
  if (lists.evaluate().isEmpty) return check();
  final list = lists.last;
  await _clearEdges(tester, list);
  await check();
  for (var i = 0; i < 10; i++) {
    final position = tester.state<ScrollableState>(list).position;
    if (position.pixels >= position.maxScrollExtent) break;
    await tester.drag(list, Offset(0, -position.viewportDimension * 0.8));
    await tester.pumpAndSettle();
    // Clearing the edges may step back from the end, so note it first.
    final atEnd = position.pixels >= position.maxScrollExtent;
    await _clearEdges(tester, list);
    await check();
    if (atEnd) break;
  }
}

/// Scrolls [list] the least it can so that no text crosses its top or
/// bottom edge, or failing that its top edge.
///
/// Flutter's contrast check reads the screen 4 px around each text and
/// ignores the list's clipping, so a line half under the top bar is weighed
/// against the bar's colour, and passes or fails by a pixel or two of
/// scrolling. On a real screen the hidden half isn't there to read. A dock
/// floating over the list ends it, in the same way.
Future<void> _clearEdges(WidgetTester tester, Finder list) async {
  final position = tester.state<ScrollableState>(list).position;
  final whole = tester.getRect(list);
  final docks = find.byType(FloatingDock);
  final edges = docks.evaluate().isEmpty
      ? whole
      : Rect.fromLTRB(
          whole.left,
          whole.top,
          whole.right,
          math.min(whole.bottom, tester.getRect(docks.last).top),
        );
  // For each text, the scroll distances at which it would cross an edge.
  final top = <(double, double)>[];
  final bottom = <(double, double)>[];
  final texts = find.descendant(of: list, matching: find.byType(RichText));
  for (final text in texts.evaluate()) {
    final box = text.renderObject! as RenderBox;
    if (!box.hasSize) continue;
    final r = MatrixUtils.transformRect(
      box.getTransformTo(null),
      box.paintBounds.inflate(4),
    );
    top.add((r.top - edges.top, r.bottom - edges.top));
    bottom.add((r.top - edges.bottom, r.bottom - edges.bottom));
  }
  bool clear(double d, List<(double, double)> cuts) =>
      cuts.every((c) => d <= c.$1 || d >= c.$2);
  // Rows a short way off screen are built too, so stay near.
  final candidates =
      [
          0.0,
          for (final (a, b) in [...top, ...bottom]) ...[a - 1, b + 1],
        ].where((d) {
          final to = position.pixels + d;
          return d.abs() <= 200 &&
              to >= position.minScrollExtent &&
              to <= position.maxScrollExtent;
        }).toList()
        ..sort((a, b) => a.abs().compareTo(b.abs()));
  final best =
      candidates.where((d) => clear(d, top) && clear(d, bottom)).firstOrNull ??
      candidates.where((d) => clear(d, top)).firstOrNull;
  if (best == null || best == 0) return;
  position.jumpTo(position.pixels + best);
  await tester.pumpAndSettle();
}

void main() {
  final all = {
    for (final e in screens.entries) e.key: (open: e.value, scrolls: true),
    for (final e in overlays.entries) e.key: (open: e.value, scrolls: false),
  };
  for (final MapEntry(key: name, value: (:open, :scrolls)) in all.entries) {
    Future<void> check(WidgetTester tester, Future<void> Function() body) =>
        scrolls ? _throughList(tester, body) : body();

    group(name, () {
      for (final style in ['expressive', 'material']) {
        for (final theme in ['light', 'dark', 'black']) {
          testWidgets('$style $theme: labels, 48 dp targets, contrast', (
            tester,
          ) async {
            final semantics = tester.ensureSemantics();
            await _start(
              tester,
              screen: phone,
              textScale: 1,
              style: style,
              theme: theme,
            );
            await open(tester);
            await check(tester, () async {
              await expectLater(
                tester,
                meetsGuideline(androidTapTargetGuideline),
              );
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );
              await expectLater(tester, meetsGuideline(textContrastGuideline));
            });
            semantics.dispose();
          });
        }
      }

      // Both styles have the same layout.
      for (final screen in [phone, phoneLandscape, tablet, tabletLandscape]) {
        testWidgets('fits at 200% text on a ${screen.name}', (tester) async {
          await _start(tester, screen: screen, textScale: 2);
          await open(tester);
          await check(tester, () async {
            expect(tester.takeException(), isNull);
          });
        });
      }
    });
  }

  for (final screen in [phone, phoneLandscape, tabletLandscape]) {
    testWidgets('onboarding fits at 200% text on a ${screen.name}', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _start(tester, screen: screen, textScale: 2, onboarding: true);
      expect(find.text('Allow access'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });
  }
}
