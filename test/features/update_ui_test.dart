import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pagewick/core/platform/app_installer.dart';
import 'package:pagewick/features/updates/app_release.dart';
import 'package:pagewick/features/updates/update_source.dart';

import '../helpers.dart';

void main() {
  late FakeUpdateSource source;
  late FakeAppInstaller installer;

  setUp(() {
    source = FakeUpdateSource(release: testRelease());
    installer = FakeAppInstaller();
  });

  Future<void> start(
    WidgetTester tester, {
    Map<String, Object> prefs = const {
      'onboardingDone': true,
      'updateChecks': true,
    },
    bool updater = true,
  }) async {
    await pumpApp(
      tester,
      startOnFolders: false,
      prefsValues: prefs,
      updater: updater ? enabledUpdater() : null,
      updateSource: source,
      installer: installer,
    );
  }

  final banner = find.text('PageWick 1.2.0 is available.');

  /// Waits for the bar, then for it to finish sliding in.
  Future<void> showsBanner(WidgetTester tester) async {
    await pumpUntilFound(tester, banner);
    await tester.pumpAndSettle();
  }

  /// Scrolls Settings to [finder] and taps it.
  Future<void> tapInList(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
  }

  group('the first-launch question', () {
    const firstLaunch = {'onboardingDone': true};

    testWidgets('"Turn on" checks and shows the update', (tester) async {
      await start(tester, prefs: firstLaunch);
      expect(find.text('Check for updates?'), findsOneWidget);
      expect(source.checks, 0, reason: 'nothing sent before the answer');

      await tester.tap(find.text('Turn on'));
      await showsBanner(tester);
      expect(source.checks, 1);
      expect(banner, findsOneWidget);
    });

    testWidgets('"No thanks" sends nothing and is not asked again', (
      tester,
    ) async {
      final prefs = await pumpApp(
        tester,
        startOnFolders: false,
        prefsValues: firstLaunch,
        updater: enabledUpdater(),
        updateSource: source,
        installer: installer,
      );
      await tester.tap(find.text('No thanks'));
      await tester.pumpAndSettle();
      expect(source.checks, 0);
      expect(prefs.getBool('updateChecks'), isFalse);
      expect(banner, findsNothing);
    });

    testWidgets('not asked in builds without the updater', (tester) async {
      await start(tester, prefs: firstLaunch, updater: false);
      expect(find.text('Check for updates?'), findsNothing);
      expect(source.checks, 0);
    });
  });

  group('the update bar and sheet', () {
    testWidgets('"Later" hides the bar', (tester) async {
      await start(tester);
      await showsBanner(tester);
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
    });

    testWidgets('the sheet shows the release and installs it', (tester) async {
      await start(tester);
      await showsBanner(tester);
      await tester.tap(find.text('See update'));
      await tester.pumpAndSettle();
      expect(find.text('PageWick 1.2.0'), findsOneWidget);
      expect(find.text('Download size: 4 B'), findsOneWidget);
      expect(find.text('Bookmarks and a two-page view.'), findsOneWidget);
      // Headings and bullet points, without their Markdown marks.
      expect(find.text('Reading'), findsOneWidget);
      expect(
        find.text('Two pages side by side when the phone is on its side.'),
        findsOneWidget,
      );
      expect(find.textContaining('*'), findsNothing);
      expect(find.textContaining('###'), findsNothing);

      await tester.tap(find.text('Download and install'));
      await pumpUntil(tester, () => installer.installed.isNotEmpty);
      expect(installer.installed.single, endsWith('PageWick-1.2.0.apk'));
    });

    testWidgets('at 100% it says the download is being checked', (
      tester,
    ) async {
      final held = _HeldSource(testRelease());
      source = held;
      await start(tester);
      await showsBanner(tester);
      await tester.tap(find.text('See update'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Download and install'));
      await pumpUntilFound(tester, find.text('Downloading… 50%'));

      held.progress(1);
      await tester.pump();
      expect(find.text('Checking the download…'), findsOneWidget);
      expect(find.textContaining('100%'), findsNothing);

      held.finish();
      await pumpUntil(tester, () => installer.installed.isNotEmpty);
    });

    testWidgets('asks for permission to install first', (tester) async {
      installer.allowed = false;
      await start(tester);
      await showsBanner(tester);
      await tester.tap(find.text('See update'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Download and install'));
      await pumpUntilFound(tester, find.text('Allow'));
      expect(find.textContaining('permission for PageWick'), findsOneWidget);

      await tester.tap(find.text('Allow'));
      await tester.pump();
      expect(installer.settingsOpened, 1);
    });

    testWidgets('a copy signed by someone else is told where to go', (
      tester,
    ) async {
      installer.outcome = InstallOutcome.conflict;
      await start(tester);
      await showsBanner(tester);
      await tester.tap(find.text('See update'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Download and install'));
      final message = find.textContaining("wasn't installed from the official");
      await pumpUntilFound(tester, message);
      expect(find.text('Download and install'), findsNothing);
      expect(find.text('Open the release page'), findsOneWidget);
    });
  });

  group('Settings', () {
    Future<void> openSettings(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Check for updates'), 200);
    }

    testWidgets('no update rows in builds without the updater', (tester) async {
      await start(tester, updater: false);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('About PageWick'), 200);
      expect(find.text('Check for updates'), findsNothing);
    });

    testWidgets('the switch turns daily checks off', (tester) async {
      source.release = null;
      final prefs = await pumpApp(
        tester,
        startOnFolders: false,
        prefsValues: {'onboardingDone': true, 'updateChecks': true},
        updater: enabledUpdater(),
        updateSource: source,
        installer: installer,
      );
      await openSettings(tester);
      await tapInList(tester, find.text('Check automatically'));
      await tester.pumpAndSettle();
      expect(prefs.getBool('updateChecks'), isFalse);
    });

    testWidgets('"Check for updates" when up to date', (tester) async {
      source.release = testRelease('1.0.0');
      await start(
        tester,
        prefs: {'onboardingDone': true, 'updateChecks': false},
      );
      await openSettings(tester);
      expect(find.text('You have version 1.0.0'), findsOneWidget);

      await tapInList(tester, find.text('Check for updates'));
      await pumpUntilFound(tester, find.text('Version 1.0.0 is the latest'));
      expect(source.checks, 1);
    });

    testWidgets('"Check for updates" opens a newer release', (tester) async {
      await start(
        tester,
        prefs: {'onboardingDone': true, 'updateChecks': false},
      );
      await openSettings(tester);
      await tapInList(tester, find.text('Check for updates'));
      await pumpUntilFound(tester, find.text('Download and install'));
      expect(find.text('PageWick 1.2.0'), findsOneWidget);
    });

    testWidgets('says when it last checked', (tester) async {
      source.release = testRelease('1.0.0');
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      await start(
        tester,
        prefs: {
          'onboardingDone': true,
          'updateChecks': false,
          'lastUpdateCheck': yesterday.millisecondsSinceEpoch,
        },
      );
      await openSettings(tester);
      // On its own: the version is only said when nothing else is.
      expect(find.textContaining('Last checked yesterday at '), findsOneWidget);
      expect(find.textContaining('You have version'), findsNothing);

      await tapInList(tester, find.text('Check for updates'));
      await pumpUntilFound(tester, find.textContaining('is the latest'));
      expect(find.textContaining('Last checked today at '), findsOneWidget);
    });

    testWidgets('an older check gives its date', (tester) async {
      await start(
        tester,
        prefs: {
          'onboardingDone': true,
          'updateChecks': false,
          'lastUpdateCheck': DateTime(2026, 12, 1, 9).millisecondsSinceEpoch,
        },
      );
      await openSettings(tester);
      expect(
        find.textContaining('Last checked on Dec 1, 2026'),
        findsOneWidget,
      );
    });

    group("What's new", () {
      setUp(
        () => PackageInfo.setMockInitialValues(
          appName: 'PageWick',
          packageName: 'com.armaan730.pagewick',
          version: '1.4.0',
          buildNumber: '1',
          buildSignature: '',
        ),
      );

      testWidgets('shows the installed version\'s notes', (tester) async {
        await start(
          tester,
          prefs: {'onboardingDone': true, 'updateChecks': false},
        );
        await tester.tap(find.byTooltip('Settings'));
        await tester.pumpAndSettle();
        final row = find.text('1.4.0');
        // The changelog is read from a real file.
        await pumpUntilFound(tester, find.text('1.4.0', skipOffstage: false));
        await tester.scrollUntilVisible(row, 200);
        await tapInList(tester, row);
        await tester.pumpAndSettle();
        expect(find.text("What's new in 1.4.0"), findsOneWidget);
        expect(find.text('Reading the text of scanned PDFs'), findsOneWidget);
      });

      testWidgets('is there in builds without the updater', (tester) async {
        await start(tester, updater: false);
        await tester.tap(find.byTooltip('Settings'));
        await tester.pumpAndSettle();
        await pumpUntilFound(tester, find.text('1.4.0', skipOffstage: false));
        await tester.scrollUntilVisible(find.text('1.4.0'), 200);
        expect(find.text('Check for updates'), findsNothing);
      });
    });

    testWidgets('"Check for updates" offline says so', (tester) async {
      source.checkError = const UpdateCheckException('offline');
      await start(
        tester,
        prefs: {'onboardingDone': true, 'updateChecks': false},
      );
      await openSettings(tester);
      await tapInList(tester, find.text('Check for updates'));
      await pumpUntilFound(
        tester,
        find.textContaining("Couldn't reach GitHub"),
      );
    });
  });
}

/// A download the test moves along by hand.
class _HeldSource extends FakeUpdateSource {
  _HeldSource(AppRelease release) : super(release: release);

  final _done = Completer<void>();
  void Function(double)? _onProgress;

  void progress(double fraction) => _onProgress?.call(fraction);
  void finish() => _done.complete();

  @override
  Future<void> download(
    AppRelease release,
    File target, {
    void Function(double fraction)? onProgress,
  }) async {
    _onProgress = onProgress;
    await target.parent.create(recursive: true);
    await target.writeAsBytes(List.filled(release.apkSize, 7));
    onProgress?.call(0.5);
    await _done.future;
  }
}
