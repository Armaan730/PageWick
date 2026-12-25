import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/links.dart';
import '../../core/platform/app_installer.dart';
import '../../core/storage/settings_store.dart';
import '../../core/util/logger.dart';
import 'app_release.dart';
import 'update_source.dart';

/// The release build's app ID. Never changes (docs/decisions.md).
const releaseAppId = 'com.armaan730.pagewick';

/// What the updater needs to know about this install. Set in `main()`.
class UpdaterConfig {
  const UpdaterConfig({
    required this.enabled,
    required this.installedVersion,
    required this.downloadDir,
  });

  /// Off in tests and in builds that GitHub releases can't update (debug
  /// builds have a different app ID, so a release would install beside
  /// them instead of over them).
  static final disabled = UpdaterConfig(
    enabled: false,
    installedVersion: '0.0.0',
    downloadDir: Directory.systemTemp,
  );

  final bool enabled;

  /// "1.0.0", from the APK.
  final String installedVersion;

  /// Where APKs are downloaded to (the app's cache).
  final Directory downloadDir;
}

final updaterConfigProvider = Provider<UpdaterConfig>(
  (ref) => UpdaterConfig.disabled,
);

final updateSourceProvider = Provider<UpdateSource>(
  (ref) => GitHubUpdateSource(
    latestReleaseUrl: Links.latestRelease,
    appVersion: ref.watch(updaterConfigProvider).installedVersion,
  ),
);

/// The time, swappable in tests.
final updateClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Automatic checks: null until asked, then the user's answer.
class UpdateChecksNotifier extends Notifier<bool?> {
  @override
  bool? build() => ref.watch(settingsStoreProvider).updateChecks;

  Future<void> set(bool value) async {
    state = value;
    await ref.read(settingsStoreProvider).setUpdateChecks(value);
    if (value) await ref.read(updateControllerProvider.notifier).checkIfDue();
  }
}

final updateChecksProvider = NotifierProvider<UpdateChecksNotifier, bool?>(
  UpdateChecksNotifier.new,
);

enum UpdateStep {
  idle,
  checking,
  upToDate,
  available,
  downloading,

  /// Android needs the user to allow PageWick to install apps first.
  needsPermission,
  installing,
  failed,
}

enum UpdateFailure {
  /// GitHub couldn't be reached.
  check,

  /// The download broke off.
  download,

  /// The download wasn't the file GitHub published.
  corrupt,

  /// Signed with a different key than this install (or older).
  conflict,
  storage,
  install,
}

class UpdateState {
  const UpdateState(
    this.step, {
    this.release,
    this.progress = 0,
    this.failure,
    this.bannerDismissed = false,
  });

  final UpdateStep step;

  /// The newer release, once one has been found.
  final AppRelease? release;

  /// Download progress, 0 to 1.
  final double progress;
  final UpdateFailure? failure;

  /// The user closed the "Update available" bar for this version.
  final bool bannerDismissed;

  bool get busy => const {
    UpdateStep.checking,
    UpdateStep.downloading,
    UpdateStep.installing,
  }.contains(step);

  /// Whether the home screen shows the "Update available" bar.
  bool get showBanner =>
      release != null && !bannerDismissed && step != UpdateStep.checking;
}

/// Finds, downloads and installs updates (docs/decisions.md, 2026-12-03).
/// GitHub is contacted only by [check]: automatically at most once a day
/// when the user turned that on, or when they tap "Check for updates".
class UpdateController extends Notifier<UpdateState> {
  @override
  UpdateState build() => const UpdateState(UpdateStep.idle);

  UpdaterConfig get _config => ref.read(updaterConfigProvider);
  SettingsStore get _settings => ref.read(settingsStoreProvider);
  bool _started = false;

  /// Once per launch: restores a release found earlier, deletes downloads
  /// that are installed now, then checks if a day has passed.
  Future<void> start() async {
    if (!_config.enabled || _started) return;
    _started = true;
    final saved = _settings.availableUpdate;
    final release = _decode(saved);
    final stillNewer =
        release != null && isNewer(release.version, _config.installedVersion);
    if (stillNewer) {
      state = _found(release);
    } else if (saved != null) {
      await _settings.setAvailableUpdate(null);
    }
    await _deleteOldDownloads(keep: stillNewer ? release : null);
    await checkIfDue();
  }

  /// Checks GitHub if automatic checks are on and the last check was more
  /// than a day ago.
  Future<void> checkIfDue() async {
    if (!_config.enabled || _settings.updateChecks != true) return;
    final last = _settings.lastUpdateCheck;
    final now = ref.read(updateClockProvider)();
    // 23 hours, so a daily habit doesn't slip by an hour each day.
    if (last != null && now.difference(last) < const Duration(hours: 23)) {
      return;
    }
    await check(quiet: true);
  }

  /// Asks GitHub for the latest release. [quiet] (automatic checks) shows
  /// nothing when GitHub can't be reached.
  Future<void> check({bool quiet = false}) async {
    if (!_config.enabled || state.busy) return;
    final before = state;
    state = UpdateState(UpdateStep.checking, release: before.release);
    try {
      final latest = await ref.read(updateSourceProvider).latest();
      await _settings.setLastUpdateCheck(ref.read(updateClockProvider)());
      if (latest != null && isNewer(latest.version, _config.installedVersion)) {
        await _settings.setAvailableUpdate(jsonEncode(latest.toJson()));
        state = _found(latest);
      } else {
        await _settings.setAvailableUpdate(null);
        state = const UpdateState(UpdateStep.upToDate);
      }
    } on UpdateCheckException catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'update check');
      state = quiet
          ? before
          : UpdateState(
              UpdateStep.failed,
              release: before.release,
              failure: UpdateFailure.check,
            );
    }
  }

  /// Downloads the release (unless already downloaded) and installs it.
  Future<void> downloadAndInstall() async {
    final release = state.release;
    if (release == null || state.busy) return;
    final file = _apkFile(release);
    // Before anything is waited for, so a second tap does nothing.
    state = UpdateState(UpdateStep.downloading, release: release);
    if (await file.exists()) {
      // A copy from an earlier tap: "Checking the download…" while it's
      // checked.
      state = UpdateState(
        UpdateStep.downloading,
        release: release,
        progress: 1,
      );
    }
    if (!await _isIntact(file, release)) {
      state = UpdateState(UpdateStep.downloading, release: release);
      var shown = 0.0;
      try {
        await ref
            .read(updateSourceProvider)
            .download(
              release,
              file,
              onProgress: (fraction) {
                // Every percent is enough; more would rebuild for nothing.
                if (fraction - shown < 0.01 && fraction < 1) return;
                shown = fraction;
                state = UpdateState(
                  UpdateStep.downloading,
                  release: release,
                  progress: fraction,
                );
              },
            );
      } on UpdateDownloadException catch (e, stack) {
        ref.read(loggerProvider).error(e, stack, context: 'update download');
        state = UpdateState(
          UpdateStep.failed,
          release: release,
          failure: e.corrupt ? UpdateFailure.corrupt : UpdateFailure.download,
        );
        return;
      }
    }
    await _install(release, file);
  }

  /// Opens Android's setting; [onResume] carries on when the user returns.
  Future<void> allowInstalls() =>
      ref.read(appInstallerProvider).openInstallSettings();

  /// Back from the background: maybe from the install setting.
  Future<void> onResume() async {
    final release = state.release;
    if (state.step == UpdateStep.needsPermission && release != null) {
      if (await ref.read(appInstallerProvider).canInstall()) {
        final file = _apkFile(release);
        if (await _isIntact(file, release)) {
          await _install(release, file);
        } else {
          // Gone or damaged while the user was in Settings: Update again
          // downloads it afresh.
          state = _found(release);
        }
      }
      return;
    }
    await checkIfDue();
  }

  /// "Later" on the bar: hidden until a newer version comes out.
  Future<void> dismissBanner() async {
    final release = state.release;
    if (release == null) return;
    await _settings.setDismissedUpdate(release.version);
    state = UpdateState(
      state.step,
      release: release,
      progress: state.progress,
      failure: state.failure,
      bannerDismissed: true,
    );
  }

  Future<void> _install(AppRelease release, File file) async {
    final installer = ref.read(appInstallerProvider);
    if (!await installer.canInstall()) {
      state = UpdateState(UpdateStep.needsPermission, release: release);
      return;
    }
    state = UpdateState(UpdateStep.installing, release: release);
    final outcome = await installer.install(file.path);
    state = switch (outcome) {
      // Android normally replaces the app before this is reported.
      InstallOutcome.success => const UpdateState(UpdateStep.upToDate),
      // Kept downloaded: the next tap goes straight to Android's screen.
      InstallOutcome.cancelled => _found(release),
      InstallOutcome.conflict => _failed(release, UpdateFailure.conflict),
      InstallOutcome.storage => _failed(release, UpdateFailure.storage),
      InstallOutcome.failed => _failed(release, UpdateFailure.install),
    };
  }

  static AppRelease? _decode(String? saved) {
    if (saved == null) return null;
    try {
      return AppRelease.fromJson(jsonDecode(saved));
    } on FormatException {
      return null;
    }
  }

  UpdateState _found(AppRelease release) => UpdateState(
    UpdateStep.available,
    release: release,
    bannerDismissed: _settings.dismissedUpdate == release.version,
  );

  UpdateState _failed(AppRelease release, UpdateFailure failure) =>
      UpdateState(UpdateStep.failed, release: release, failure: failure);

  File _apkFile(AppRelease release) =>
      File(p.join(_config.downloadDir.path, 'PageWick-${release.version}.apk'));

  /// Whether [file] is this release's APK, whole and unchanged: the right
  /// size and, when GitHub gave one, the right SHA-256. A download is checked
  /// as it arrives, but a copy kept from an earlier attempt could have been
  /// cut short before its check, or damaged since, so it's checked again
  /// before it's used. One that fails is deleted. The hash is computed as the
  /// file streams in, so a 15 MB APK doesn't hold up the screen.
  Future<bool> _isIntact(File file, AppRelease release) async {
    try {
      if (!await file.exists()) return false;
      final expected = release.sha256;
      final intact =
          await file.length() == release.apkSize &&
          (expected == null ||
              (await sha256.bind(file.openRead()).first).toString() ==
                  expected);
      if (!intact) await file.delete();
      return intact;
    } on FileSystemException {
      // Deleted while being checked (Android clearing the cache, say):
      // it's downloaded again.
      return false;
    }
  }

  Future<void> _deleteOldDownloads({AppRelease? keep}) async {
    final dir = _config.downloadDir;
    if (!await dir.exists()) return;
    final keepName = keep == null ? null : p.basename(_apkFile(keep).path);
    await for (final entry in dir.list()) {
      final name = p.basename(entry.path);
      if (entry is File && name.endsWith('.apk') && name != keepName) {
        await entry.delete();
      }
    }
  }
}

final updateControllerProvider =
    NotifierProvider<UpdateController, UpdateState>(UpdateController.new);
