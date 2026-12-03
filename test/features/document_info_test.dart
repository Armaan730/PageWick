import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/reader/document_info_sheet.dart';
import 'package:pagewick/l10n/app_localizations.dart';

void main() {
  Future<void> pumpSheet(WidgetTester tester, DocumentInfo info) =>
      tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(body: DocumentInfoSheet(info: info)),
        ),
      );

  testWidgets('shows the facts about an imported, locked document', (
    tester,
  ) async {
    await pumpSheet(
      tester,
      DocumentInfo(
        name: 'Statement.pdf',
        pageCount: 5,
        path: '/data/imported/Statement.pdf',
        sourceKind: SourceKind.imported,
        isEncrypted: true,
        hasTextLayer: true,
        sizeBytes: 8350,
        modified: DateTime(2026, 12, 1, 9, 30),
      ),
    );

    expect(find.text('Statement.pdf'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('8.2 KB'), findsOneWidget);
    expect(find.text('As a copy inside PageWick'), findsOneWidget);
    expect(find.text('/data/imported/Statement.pdf'), findsOneWidget);
    expect(find.text('Yes'), findsNWidgets(2)); // password, searchable text
  });

  testWidgets('says when a PDF looks scanned', (tester) async {
    await pumpSheet(
      tester,
      const DocumentInfo(
        name: 'scan.pdf',
        pageCount: 1,
        path: '/sdcard/scan.pdf',
        sourceKind: SourceKind.path,
        isEncrypted: false,
        hasTextLayer: false,
      ),
    );

    expect(find.text('No. This looks like a scanned PDF.'), findsOneWidget);
    expect(find.text('In place, from its folder'), findsOneWidget);
    expect(find.text('File size'), findsNothing); // unknown, so not shown
  });
}
