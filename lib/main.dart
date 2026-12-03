import 'dart:io';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/licenses.dart';
import 'app/error_view.dart';
import 'core/storage/app_storage.dart';
import 'core/storage/settings_store.dart';
import 'core/util/logger.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final supportDir = await getApplicationSupportDirectory();
  final logger = AppLogger(Directory(p.join(supportDir.path, 'logs')));
  installErrorHandlers(logger);
  await pdfrxFlutterInitialize();
  registerBundledLicenses();

  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        loggerProvider.overrideWithValue(logger),
        appStorageDirProvider.overrideWithValue(supportDir),
        settingsStoreProvider.overrideWithValue(SettingsStore(prefs)),
      ],
      child: const PageWickApp(),
    ),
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
