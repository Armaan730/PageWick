import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How an update install ended.
enum InstallOutcome {
  /// Installed. Usually never reported: Android replaces the running app.
  success,

  /// The user said no on Android's confirmation screen.
  cancelled,

  /// The APK is signed with a different key than the installed app (for
  /// example a copy built by someone else), or is an older version.
  conflict,

  /// Not enough space to install.
  storage,

  /// Anything else: a broken APK, blocked by the device's policy…
  failed,
}

/// Installs a downloaded update. Android shows its own confirmation screen.
abstract class AppInstaller {
  /// Whether the user has allowed PageWick to install apps.
  Future<bool> canInstall();

  /// Opens Android's "Install unknown apps" setting for PageWick.
  Future<void> openInstallSettings();

  Future<InstallOutcome> install(String apkPath);
}

class AndroidAppInstaller implements AppInstaller {
  static const _channel = MethodChannel('pagewick/installer');

  @override
  Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstall') ?? false;

  @override
  Future<void> openInstallSettings() =>
      _channel.invokeMethod<void>('openInstallSettings');

  /// Never throws: an error from Android (another install still running,
  /// for example) is a failed install, so the update sheet can offer to try
  /// again instead of staying on "Installing…".
  @override
  Future<InstallOutcome> install(String apkPath) async {
    try {
      final status = await _channel.invokeMethod<String>('install', {
        'path': apkPath,
      });
      return InstallOutcome.values.asNameMap()[status] ?? InstallOutcome.failed;
    } on PlatformException {
      return InstallOutcome.failed;
    }
  }
}

final appInstallerProvider = Provider<AppInstaller>(
  (ref) => AndroidAppInstaller(),
);
