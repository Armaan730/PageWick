import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/features/opening/open_document_screen.dart';

import '../helpers.dart';

/// As wide as the app's first window, and tall enough for every row.
void _window(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1120, 1200);
  addTearDown(tester.view.reset);
}

/// What the library shows in the Windows app. The folders have Android's
/// kind of path, so that this runs anywhere.
void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  PdfFileInfo pdf(String path) => PdfFileInfo(
    path: path,
    name: path.split('/').last,
    sizeBytes: 2048,
    modified: DateTime(2026, 1, 2),
  );

  Future<FakeDocumentSource> open(
    WidgetTester tester, {
    List<StorageRoot> roots = const [
      StorageRoot('/pc/Books', StorageKind.folder),
      StorageRoot('/pc/Downloads', StorageKind.folder),
    ],
    bool onboarded = true,
  }) async {
    _window(tester);
    final source = FakeDocumentSource(access: roots.isNotEmpty)
      ..roots = roots
      ..pdfsOnDevice = [
        pdf('/pc/Books/Novels/a.pdf'),
        pdf('/pc/Books/loose.pdf'),
        pdf('/pc/Downloads/b.pdf'),
      ];
    await pumpApp(
      tester,
      source: source,
      startOnFolders: false,
      prefsValues: {
        'onboardingDone': onboarded,
        'libraryFolders': [for (final root in roots) root.path],
      },
    );
    await tester.pumpAndSettle();
    return source;
  }

  testWidgets('first asks for a folder', (tester) async {
    final source = await open(tester, roots: const [], onboarded: false);
    expect(find.textContaining('All files access'), findsNothing);
    source.roots = const [StorageRoot('/pc/Books', StorageKind.folder)];
    await tester.tap(find.text('Choose a folder'));
    await tester.pumpAndSettle();
    expect(source.requests, 1);
    await tester.tap(find.byTooltip('Folders'));
    await tester.pumpAndSettle();
    expect(find.text('Novels'), findsOneWidget);
  }, variant: windows);

  testWidgets('without folders, says so and offers to choose one', (
    tester,
  ) async {
    await open(tester, roots: const []);
    await tester.tap(find.byTooltip('All PDFs'));
    await tester.pumpAndSettle();
    expect(find.text('No folders yet'), findsWidgets);
    expect(find.text('Choose a folder'), findsWidgets);
  }, variant: windows);

  testWidgets('Folders lists every chosen folder, and takes one off', (
    tester,
  ) async {
    final source = await open(tester);
    await tester.tap(find.byTooltip('Folders'));
    await tester.pumpAndSettle();
    // The folders in them, themselves, and what lies loose in them.
    for (final text in ['Novels', 'Books', 'Downloads', 'Add a folder']) {
      expect(find.text(text), findsWidgets);
    }
    expect(find.text('b.pdf'), findsOneWidget);
    expect(find.text('loose.pdf'), findsOneWidget);

    source.roots = [source.roots.last];
    await tester.tap(find.byTooltip('Take Books off the list'));
    await tester.pumpAndSettle();
    expect(find.text('Novels'), findsNothing);
    expect(find.textContaining('Books is off the list'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
  }, variant: windows);

  testWidgets('Add a folder asks Windows for one', (tester) async {
    final source = await open(tester);
    await tester.tap(find.byTooltip('Folders'));
    await tester.pumpAndSettle();
    source.roots = [
      ...source.roots,
      const StorageRoot('/pc/Work', StorageKind.folder),
    ];
    await tester.tap(find.text('Add a folder'));
    await tester.pumpAndSettle();
    expect(source.requests, 1);
    expect(find.text('Work'), findsOneWidget);
  }, variant: windows);

  testWidgets('Home opens a PDF from anywhere and hides Recognise text', (
    tester,
  ) async {
    final source = await open(tester)
      ..chosenPdf = '/elsewhere/c.pdf';
    expect(find.text('Sign'), findsOneWidget);
    expect(find.text('Recognise text'), findsNothing);
    await tester.tap(find.byTooltip('Open a PDF'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(OpenDocumentScreen), findsOneWidget);
    expect(source.chosenPdf, '/elsewhere/c.pdf');
  }, variant: windows);

  testWidgets('Android has none of it', (tester) async {
    _window(tester);
    final source = FakeDocumentSource();
    await pumpApp(
      tester,
      source: source,
      startOnFolders: false,
      prefsValues: {'onboardingDone': true},
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Open a PDF'), findsNothing);
    expect(find.text('Recognise text'), findsOneWidget);
    await tester.tap(find.byTooltip('Folders'));
    await tester.pumpAndSettle();
    expect(find.text('Add a folder'), findsNothing);
    expect(find.byIcon(Icons.close), findsNothing);
  });
}
