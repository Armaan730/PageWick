import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/pop.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/library/all_pdfs.dart';
import 'package:pagewick/features/library/pdf_row.dart';
import 'package:pagewick/l10n/app_localizations.dart';

void main() {
  Future<void> show(WidgetTester tester, bool on, {Object? of}) =>
      tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: Pop(
              key: ValueKey(of),
              on: on,
              child: Icon(on ? Icons.star : Icons.star_border),
            ),
          ),
        ),
      );
  double scale(WidgetTester tester) {
    final icon = find.byType(Icon);
    return tester.getRect(icon).width / tester.getSize(icon).width;
  }

  testWidgets('grows into place when it is turned on, not off', (tester) async {
    await show(tester, false);
    await show(tester, true);
    expect(scale(tester), closeTo(0.4, 0.01));
    var last = 0.4;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      expect(scale(tester), inInclusiveRange(last, 1), reason: 'no bounce');
      last = scale(tester);
    }
    await tester.pumpAndSettle();
    expect(scale(tester), 1);

    await show(tester, false);
    expect(scale(tester), 1);
    await show(tester, true);
    expect(scale(tester), closeTo(0.4, 0.01), reason: 'a second time');
    await tester.pumpAndSettle();
  });

  testWidgets('still when it is on from the start, or for another thing', (
    tester,
  ) async {
    await show(tester, true, of: 1);
    expect(scale(tester), 1);
    await show(tester, false, of: 2);
    await show(tester, true, of: 3);
    expect(scale(tester), 1);
  });

  testWidgets('still when the phone asks for less motion', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await show(tester, false);
    await show(tester, true);
    await tester.pump();
    expect(scale(tester), 1);
  });

  testWidgets("a PDF's star pops when it's given, not when the library has "
      'been read', (tester) async {
    const path = '/storage/emulated/0/Download/Atlas.pdf';
    final file = PdfFileInfo(
      path: path,
      name: 'Atlas.pdf',
      sizeBytes: 2048,
      modified: DateTime(2026, 11),
    );
    Document row({required bool favourite}) => Document(
      hash: 'atlas',
      path: path,
      sourceKind: SourceKind.path,
      displayName: 'Atlas.pdf',
      sizeBytes: 2048,
      mtime: DateTime(2026, 11),
      isEncrypted: false,
      lastPage: 1,
      isFavorite: favourite,
    );
    final library = StreamController<Map<String, List<Document>>>();
    addTearDown(library.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryByPathProvider.overrideWith((ref) => library.stream),
        ],
        child: MaterialApp(
          theme: buildTheme(AppStyle.expressive, Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => PdfRow(
                pdf: file,
                document: ref
                    .watch(libraryByPathProvider)
                    .value?[path]
                    ?.firstOrNull,
                metrics: PdfListMetrics.of(context),
                index: 0,
                count: 1,
              ),
            ),
          ),
        ),
      ),
    );
    final star = find.byIcon(Icons.star);
    double scale() => tester.getRect(star).width / tester.getSize(star).width;
    Future<void> read({required bool favourite}) async {
      library.add({
        path: [row(favourite: favourite)],
      });
      await tester.pump();
      await tester.pump();
    }

    expect(star, findsNothing);
    await read(favourite: true);
    expect(scale(), 1);
    await read(favourite: false);
    expect(star, findsNothing);
    await read(favourite: true);
    expect(scale(), lessThan(0.9));
    await tester.pumpAndSettle();
    expect(scale(), 1);
  });
}
