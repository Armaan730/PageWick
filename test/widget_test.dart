import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xpdf/app/app.dart';
import 'package:xpdf/core/storage/settings_store.dart';

Future<SharedPreferences> pumpApp(
  WidgetTester tester, {
  Map<String, Object> prefsValues = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsStoreProvider.overrideWithValue(SettingsStore(prefs)),
      ],
      child: const XPdfApp(),
    ),
  );
  await tester.pumpAndSettle();
  return prefs;
}

ThemeMode currentThemeMode(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;

void main() {
  testWidgets('launches to the empty home screen', (tester) async {
    await pumpApp(tester);

    expect(find.text('Pagewick'), findsOneWidget);
    expect(find.text('No PDFs yet'), findsOneWidget);
  });

  testWidgets('choosing Dark in settings applies and saves it', (tester) async {
    final prefs = await pumpApp(tester);
    expect(currentThemeMode(tester), ThemeMode.system);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(currentThemeMode(tester), ThemeMode.dark);
    expect(prefs.getString('themeMode'), 'dark');
  });

  testWidgets('a saved theme is used on the next launch', (tester) async {
    await pumpApp(tester, prefsValues: {'themeMode': 'light'});

    expect(currentThemeMode(tester), ThemeMode.light);
  });
}
