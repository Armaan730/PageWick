import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pagewick/core/platform/app_installer.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/updates/app_release.dart';
import 'package:pagewick/features/updates/update_controller.dart';
import 'package:pagewick/features/updates/update_source.dart';

import '../helpers.dart';

void main() {
  late FakeUpdateSource source;
  late FakeAppInstaller installer;
  late UpdaterConfig config;
  late SettingsStore settings;
  late DateTime now;

  Future<ProviderContainer> container({
    Map<String, Object> prefs = const {'updateChecks': true},
    bool enabled = true,
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    settings = SettingsStore(await SharedPreferences.getInstance());
    final c = ProviderContainer(
      overrides: [
        settingsStoreProvider.overrideWithValue(settings),
        loggerProvider.overrideWithValue(
          AppLogger(Directory.systemTemp.createTempSync('pagewick_log')),
        ),
        updaterConfigProvider.overrideWithValue(
          enabled ? config : UpdaterConfig.disabled,
        ),
        updateSourceProvider.overrideWithValue(source),
        appInstallerProvider.overrideWithValue(installer),
        updateClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    source = FakeUpdateSource(release: testRelease());
    installer = FakeAppInstaller();
    config = enabledUpdater();
    now = DateTime(2027, 1, 10, 9);
  });

  UpdateController controller(ProviderContainer c) =>
      c.read(updateControllerProvider.notifier);

  group('when it checks', () {
    test('never when the user said no, or was not asked yet', () async {
      for (final prefs in [
        <String, Object>{},
        {'updateChecks': false},
      ]) {
        final c = await container(prefs: prefs);
        await controller(c).start();
        expect(source.checks, 0);
      }
    });

    test('never in builds without the updater, even when asked to', () async {
      final c = await container(enabled: false);
      await controller(c).start();
      await controller(c).check();
      expect(source.checks, 0);
    });

    test('once a day when turned on', () async {
      final c = await container();
      await controller(c).start();
      expect(source.checks, 1);
      expect(settings.lastUpdateCheck, now);

      now = now.add(const Duration(hours: 12));
      await controller(c).onResume();
      expect(source.checks, 1, reason: 'not again the same day');

      now = now.add(const Duration(hours: 12));
      await controller(c).onResume();
      expect(source.checks, 2);
    });

    test('"Check for updates" always asks', () async {
      final c = await container(prefs: {'updateChecks': false});
      await controller(c).check();
      await controller(c).check();
      expect(source.checks, 2);
    });

    test('turning checks on checks at once', () async {
      final c = await container(prefs: {'updateChecks': false});
      await c.read(updateChecksProvider.notifier).set(true);
      expect(settings.updateChecks, isTrue);
      expect(source.checks, 1);
    });
  });

  group('what it finds', () {
    test('a newer release is available and remembered', () async {
      final c = await container();
      await controller(c).check();
      final state = c.read(updateControllerProvider);
      expect(state.step, UpdateStep.available);
      expect(state.release!.version, '1.2.0');
      expect(state.showBanner, isTrue);
      expect(jsonDecode(settings.availableUpdate!)['version'], '1.2.0');
    });

    test('the same or an older version means up to date', () async {
      for (final version in ['1.0.0', '0.9.0']) {
        source.release = testRelease(version);
        final c = await container(prefs: {'availableUpdate': 'stale'});
        await controller(c).check();
        expect(c.read(updateControllerProvider).step, UpdateStep.upToDate);
        expect(settings.availableUpdate, isNull);
      }
    });

    test('no release published yet means up to date', () async {
      source.release = null;
      final c = await container();
      await controller(c).check();
      expect(c.read(updateControllerProvider).step, UpdateStep.upToDate);
    });

    test('an automatic check that fails shows nothing', () async {
      source.checkError = const UpdateCheckException('offline');
      final c = await container();
      await controller(c).start();
      expect(c.read(updateControllerProvider).step, UpdateStep.idle);
      expect(settings.lastUpdateCheck, isNull, reason: 'try again next time');
    });

    test('a check the user asked for says it failed', () async {
      source.checkError = const UpdateCheckException('offline');
      final c = await container();
      await controller(c).check();
      final state = c.read(updateControllerProvider);
      expect(state.step, UpdateStep.failed);
      expect(state.failure, UpdateFailure.check);
    });

    test('a release found yesterday is shown again without asking', () async {
      final c = await container(
        prefs: {
          'updateChecks': true,
          'lastUpdateCheck': now.millisecondsSinceEpoch,
          'availableUpdate': jsonEncode(testRelease().toJson()),
        },
      );
      await controller(c).start();
      expect(source.checks, 0);
      expect(c.read(updateControllerProvider).release!.version, '1.2.0');
    });

    test('a remembered release that is now installed is forgotten', () async {
      config = enabledUpdater(installed: '1.2.0');
      final c = await container(
        prefs: {
          'updateChecks': true,
          'lastUpdateCheck': now.millisecondsSinceEpoch,
          'availableUpdate': jsonEncode(testRelease().toJson()),
        },
      );
      File('${config.downloadDir.path}/PageWick-1.2.0.apk')
          .writeAsStringSync('old');
      await controller(c).start();
      expect(c.read(updateControllerProvider).release, isNull);
      expect(settings.availableUpdate, isNull);
      expect(config.downloadDir.listSync(), isEmpty, reason: 'old APK deleted');
    });

    test('"Later" hides the bar for this version only', () async {
      final c = await container();
      await controller(c).check();
      await controller(c).dismissBanner();
      expect(c.read(updateControllerProvider).showBanner, isFalse);
      expect(settings.dismissedUpdate, '1.2.0');

      // Still hidden after a restart...
      final again = await container(
        prefs: {
          'updateChecks': true,
          'dismissedUpdate': '1.2.0',
          'lastUpdateCheck': now.millisecondsSinceEpoch,
          'availableUpdate': jsonEncode(testRelease().toJson()),
        },
      );
      await controller(again).start();
      expect(again.read(updateControllerProvider).showBanner, isFalse);

      // ...but shown for the next version.
      source.release = testRelease('1.3.0');
      await controller(again).check();
      expect(again.read(updateControllerProvider).showBanner, isTrue);
    });
  });

  group('download and install', () {
    Future<ProviderContainer> found() async {
      final c = await container();
      await controller(c).check();
      return c;
    }

    test('downloads, then hands the APK to Android', () async {
      final c = await found();
      await controller(c).downloadAndInstall();
      expect(source.downloads, 1);
      expect(installer.installed.single, endsWith('PageWick-1.2.0.apk'));
      expect(File(installer.installed.single).lengthSync(), 4);
    });

    test('two taps at once download and install once', () async {
      final c = await found();
      await Future.wait([
        controller(c).downloadAndInstall(),
        controller(c).downloadAndInstall(),
      ]);
      expect(source.downloads, 1);
      expect(installer.installed, hasLength(1));
    });

    test('without permission it asks, then installs on return', () async {
      installer.allowed = false;
      final c = await found();
      await controller(c).downloadAndInstall();
      expect(c.read(updateControllerProvider).step, UpdateStep.needsPermission);
      expect(installer.installed, isEmpty);

      await controller(c).allowInstalls();
      expect(installer.settingsOpened, 1);

      // Came back without allowing it: still waiting.
      await controller(c).onResume();
      expect(installer.installed, isEmpty);

      installer.allowed = true;
      await controller(c).onResume();
      expect(installer.installed, hasLength(1));
    });

    test('saying no on Android\'s screen keeps the download', () async {
      installer.outcome = InstallOutcome.cancelled;
      final c = await found();
      await controller(c).downloadAndInstall();
      expect(c.read(updateControllerProvider).step, UpdateStep.available);

      await controller(c).downloadAndInstall();
      expect(source.downloads, 1, reason: 'not downloaded twice');
      expect(installer.installed, hasLength(2));
    });

    test('each install failure is reported', () async {
      for (final (outcome, failure) in [
        (InstallOutcome.conflict, UpdateFailure.conflict),
        (InstallOutcome.storage, UpdateFailure.storage),
        (InstallOutcome.failed, UpdateFailure.install),
      ]) {
        installer.outcome = outcome;
        final c = await found();
        await controller(c).downloadAndInstall();
        final state = c.read(updateControllerProvider);
        expect(state.step, UpdateStep.failed);
        expect(state.failure, failure);
      }
    });

    group('a copy kept from an earlier attempt', () {
      // What the fake download writes, and the release that vouches for it.
      final good = List.filled(4, 7);
      final release = AppRelease(
        version: '1.2.0',
        apkUrl: Uri.parse('https://example.invalid/PageWick-1.2.0.apk'),
        apkSize: 4,
        sha256: sha256.convert(good).toString(),
        pageUrl: Uri.parse('https://example.invalid/releases/v1.2.0'),
        notes: '',
      );
      File kept() => File('${config.downloadDir.path}/PageWick-1.2.0.apk');

      setUp(() => source.release = release);

      test('is used when its checksum matches', () async {
        kept()
          ..createSync(recursive: true)
          ..writeAsBytesSync(good);
        final c = await found();
        await controller(c).downloadAndInstall();
        expect(source.downloads, 0);
        expect(installer.installed, hasLength(1));
      });

      test(
        'of the right size but different bytes is downloaded again',
        () async {
          kept()
            ..createSync(recursive: true)
            ..writeAsBytesSync([1, 2, 3, 4]);
          final c = await found();
          await controller(c).downloadAndInstall();
          expect(source.downloads, 1);
          expect(File(installer.installed.single).readAsBytesSync(), good);
        },
      );

      test(
        'damaged while the user was allowing installs is not installed',
        () async {
          installer.allowed = false;
          final c = await found();
          await controller(c).downloadAndInstall();
          expect(
            c.read(updateControllerProvider).step,
            UpdateStep.needsPermission,
          );

          kept().writeAsBytesSync([1, 2, 3, 4]);
          installer.allowed = true;
          await controller(c).onResume();
          expect(installer.installed, isEmpty);
          expect(kept().existsSync(), isFalse);
          expect(c.read(updateControllerProvider).step, UpdateStep.available);
        },
      );
    });

    test('a broken or tampered download is never installed', () async {
      for (final (error, failure) in [
        (const UpdateDownloadException('offline'), UpdateFailure.download),
        (
          const UpdateDownloadException('checksum', corrupt: true),
          UpdateFailure.corrupt,
        ),
      ]) {
        source.downloadError = error;
        final c = await found();
        await controller(c).downloadAndInstall();
        expect(c.read(updateControllerProvider).failure, failure);
      }
      expect(installer.installed, isEmpty);
    });
  });
}
