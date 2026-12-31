import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/reader/reader_screen.dart';
import 'package:pagewick/features/tabs/pdf_tabs.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

/// Which PDFs have a tab, which is in front, and what's kept of it. The
/// tabs on screen are in windows_tabs_test.dart.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  PdfTabs tabs() => container.read(pdfTabsProvider.notifier);
  OpenTabs state() => container.read(pdfTabsProvider);
  List<String> paths() => [for (final tab in state().pdfs) tab.path];
  String front() => switch (state().front) {
    PdfTab(:final path) => path,
    _ => 'library',
  };
  SettingsStore settings() => container.read(settingsStoreProvider);

  Future<void> start([Map<String, Object> prefs = const {}]) async {
    SharedPreferences.setMockInitialValues(prefs);
    final store = SettingsStore(await SharedPreferences.getInstance());
    container = ProviderContainer(
      overrides: [settingsStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
  }

  OpenedDocument opened(String path) => OpenedDocument(
    hash: path,
    path: path,
    displayName: path.split('/').last,
    pdf: OpenedPdf(
      FakePdfDocument(pageCount: 3),
      pageCount: 3,
      isEncrypted: false,
      hasTextLayer: true,
    ),
  );

  /// As the reader does once the PDF is open.
  List<ReaderStart> giveReader(String path) {
    final asked = <ReaderStart>[];
    state().pdfs.singleWhere((tab) => tab.path == path).reader = TabReader(
      document: opened(path),
      start: asked.add,
      isUnsaved: () => false,
      mayLeave: () async => true,
    );
    return asked;
  }

  test('a PDF opens in a tab of its own, in front', () async {
    await start();
    expect(front(), 'library');
    tabs()
      ..open('/a.pdf')
      ..open('/b.pdf');
    expect(paths(), ['/a.pdf', '/b.pdf']);
    expect(front(), '/b.pdf');
    expect(settings().openTabs, ['/a.pdf', '/b.pdf']);
    expect(settings().frontTab, 1);
  });

  test("a PDF that's open already goes to its tab", () async {
    await start();
    tabs()
      ..open('/a.pdf')
      ..open('/b.pdf');
    final tab = state().pdfs.first;
    tabs().open('/x/../a.pdf');
    expect(paths(), ['/a.pdf', '/b.pdf']);
    expect(state().front, tab);
  });

  test('one that failed to open is tried again', () async {
    await start();
    tabs().open('/a.pdf');
    final tab = state().pdfs.single..failed = true;
    tabs().open('/a.pdf');
    expect(state().pdfs.single, isNot(tab));
    expect(state().front, state().pdfs.single);
    expect(state().shown, isNot(contains(tab)));
  });

  test('closing goes back to what was in front before', () async {
    await start();
    tabs()
      ..open('/a.pdf')
      ..open('/b.pdf')
      ..open('/c.pdf')
      ..show(state().pdfs.first);
    await tabs().close(state().pdfs.first);
    expect(front(), '/c.pdf');
    // One behind goes without a change in front.
    await tabs().close(state().pdfs.first);
    expect(paths(), ['/c.pdf']);
    expect(front(), '/c.pdf');
    await tabs().close(state().pdfs.single);
    expect(front(), 'library');
    expect(settings().openTabs, isEmpty);
    expect(settings().frontTab, -1);
  });

  test('stepping goes round, the library included', () async {
    await start();
    tabs()
      ..open('/a.pdf')
      ..open('/b.pdf');
    final seen = <String>[];
    for (var i = 0; i < 3; i++) {
      tabs().step(forward: true);
      seen.add(front());
    }
    expect(seen, ['library', '/a.pdf', '/b.pdf']);
    tabs().step(forward: false);
    expect(front(), '/a.pdf');
  });

  group('the next start', () {
    const kept = {
      'openTabs': ['/a.pdf', '/b.pdf', '/c.pdf'],
      'frontTab': 1,
    };

    test('has the same tabs, and reads the one in front', () async {
      await start(kept);
      tabs().restore();
      expect(paths(), ['/a.pdf', '/b.pdf', '/c.pdf']);
      expect(front(), '/b.pdf');
      expect(state().shown, [state().library, state().pdfs[1]]);
      tabs().show(state().pdfs.first);
      expect(state().shown, hasLength(3));
    });

    test('with a PDF has that one in front, and no other read', () async {
      await start(kept);
      tabs().restore(startWith: '/new.pdf');
      expect(paths(), ['/a.pdf', '/b.pdf', '/c.pdf', '/new.pdf']);
      expect(front(), '/new.pdf');
      expect(state().shown, [state().library, state().pdfs.last]);
    });

    test("with a PDF that's among them goes to its tab", () async {
      await start(kept);
      tabs().restore(startWith: '/c.pdf');
      expect(paths(), hasLength(3));
      expect(front(), '/c.pdf');
      expect(state().shown, [state().library, state().pdfs.last]);
    });
  });

  test('a tool is opened in the tab that has the PDF', () async {
    await start();
    tabs().open('/a.pdf', startWith: ReaderStart.sign);
    expect(state().pdfs.single.startWith, ReaderStart.sign);
  });

  test('a tab follows its PDF to another folder', () async {
    await start();
    tabs()
      ..open('/a/one.pdf')
      ..open('/b/two.pdf');
    giveReader('/a/one.pdf');
    final reader = state().pdfs.first.reader!;
    // Each to where the other was.
    tabs().follow([
      (from: '/a/one.pdf', to: '/b/two.pdf'),
      (from: '/b/two.pdf', to: '/a/one.pdf'),
      (from: '/c/other.pdf', to: '/a/other.pdf'),
    ]);
    expect(paths(), ['/b/two.pdf', '/a/one.pdf']);
    expect(reader.document.path, '/b/two.pdf');
    expect(reader.document.displayName, 'two.pdf');
    expect(settings().openTabs, paths());
  });

  test('a deleted PDF takes its tab with it', () async {
    await start();
    tabs()
      ..open('/a.pdf')
      ..open('/b.pdf')
      ..show(state().library)
      ..gone('/a.pdf')
      ..gone('/elsewhere.pdf');
    expect(paths(), ['/b.pdf']);
    expect(front(), 'library');
  });

  test('another version is read afresh, once its tab is in front', () async {
    await start();
    tabs()
      ..open('/a.pdf')
      ..open('/b.pdf')
      ..replaced('/a.pdf');
    expect(paths(), ['/a.pdf', '/b.pdf']);
    expect(front(), '/b.pdf');
    expect(state().shown, [state().library, state().pdfs.last]);
    final tab = state().pdfs.last;
    tabs().replaced('/b.pdf');
    expect(state().front, isNot(tab));
    expect(front(), '/b.pdf');
  });
}
