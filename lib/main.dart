import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/licenses.dart';
import 'app/error_view.dart';
import 'app/settled_frame.dart';
import 'core/platform/windows_document_source.dart';
import 'core/platform/windows_look.dart';
import 'core/storage/app_storage.dart';
import 'core/storage/leftovers.dart';
import 'core/storage/settings_store.dart';
import 'core/util/logger.dart';
import 'features/settings/theme_mode_provider.dart';
import 'features/updates/update_controller.dart';

/// [args] is what Windows started PageWick with: the PDF to open, if any.
Future<void> main(List<String> args) async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) SettledFrame.install(binding);
  if (Platform.isWindows) WindowsDocumentSource.startFile = args.firstOrNull;

  final supportDir = await getApplicationSupportDirectory();
  final logger = AppLogger(Directory(p.join(supportDir.path, 'logs')));
  installErrorHandlers(logger);
  await pdfrxFlutterInitialize();
  registerBundledLicenses();

  final prefs = await SharedPreferences.getInstance();
  final updater = await _updaterConfig();

  runApp(
    ProviderScope(
      overrides: [
        loggerProvider.overrideWithValue(logger),
        appStorageDirProvider.overrideWithValue(supportDir),
        settingsStoreProvider.overrideWithValue(SettingsStore(prefs)),
        updaterConfigProvider.overrideWithValue(updater),
        if (Platform.isWindows) ...[
          systemAccentProvider.overrideWith((ref) => readWindowsAccent()),
          setWindowDarkProvider.overrideWithValue(setWindowDark),
        ],
      ],
      child: const PageWickApp(),
    ),
  );
  // Not awaited: it only frees space, so it mustn't hold up the start.
  unawaited(deleteLeftovers(supportDir, log: logger));
}

/// The updater runs only in the release app: GitHub's APK would install
/// beside a debug build (`.debug` ID) instead of updating it. A debug build
/// made with `--dart-define=PAGEWICK_UPDATE_URL=…` turns it on for testing.
Future<UpdaterConfig> _updaterConfig() async {
  final info = await PackageInfo.fromPlatform();
  final cache = await getTemporaryDirectory();
  return UpdaterConfig(
    enabled:
        Platform.isAndroid &&
        (info.packageName == releaseAppId ||
            const bool.hasEnvironment('PAGEWICK_UPDATE_URL')),
    installedVersion: info.version,
    downloadDir: Directory(p.join(cache.path, 'updates')),
  );
}

/// Routes every uncaught error to the log file instead of crashing,
/// and swaps Flutter's red error screen for [ErrorView].
void installErrorHandlers(AppLogger logger) {
  // Errors inside Flutter: build, layout, paint, gesture callbacks.
  FlutterError.onError = (details) {
    FlutterError.presentError(details); // still prints to the console
    logger.error(details.exception, details.stack, context: 'flutter');
  };

  // Everything else, such as a Future that fails with nobody awaiting it.
  PlatformDispatcher.instance.onError = (error, stack) {
    logger.error(error, stack, context: 'platform');
    return true; // handled: keep the app running
  };

  // Shown in place of a widget whose build() threw.
  ErrorWidget.builder = (details) => const ErrorView();
}
