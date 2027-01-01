import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/platform/document_source.dart';
import '../core/platform/on_windows.dart';
import '../features/library/all_pdfs.dart';
import '../features/library/folder_listing.dart';
import '../features/library/home_screen.dart';
import '../features/library/library_window.dart';
import '../features/library/library_repository.dart';
import '../features/library/recent_list.dart' show recentFileExistsProvider;
import '../features/library/storage_access.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/opening/open_document.dart';
import '../features/opening/open_document_screen.dart';
import '../features/settings/theme_mode_provider.dart';
import '../features/tabs/pdf_tabs.dart';
import '../features/tabs/tabs_window.dart';
import '../features/updates/update_controller.dart';
import '../l10n/app_localizations.dart';
import 'theme/app_theme.dart';
import 'theme/tokens.dart';
import 'theme/windows_theme.dart';

class PageWickApp extends ConsumerStatefulWidget {
  const PageWickApp({super.key});

  @override
  ConsumerState<PageWickApp> createState() => _PageWickAppState();
}

class _PageWickAppState extends ConsumerState<PageWickApp> {
  late final AppLifecycleListener _lifecycle;
  final _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<IncomingFile>? _incomingSub;

  /// Whether another app has handed PageWick a file since it started.
  bool _gotFile = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      // Back from the background: the user may have changed All files access
      // in system settings, or added PDFs with another app.
      onResume: () {
        ref.invalidate(storageAccessProvider);
        // A chosen folder may have come or gone (a USB stick).
        if (onWindows) {
          ref
            ..invalidate(storageRootsProvider)
            ..invalidate(systemAccentProvider);
        }
        ref.invalidate(folderContentsProvider);
        ref.invalidate(allPdfsProvider);
        ref.invalidate(recentFileExistsProvider);
        // Back from Android's "install apps" setting, or a day later.
        ref.read(updateControllerProvider.notifier).onResume();
      },
    );
    // After the first frame, so the navigator exists when a file arrives.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _listenForIncomingFiles(),
    );
  }

  /// Files from "Open with" and Share. Subscribe first, then take the
  /// start-up file, so nothing that arrives in between is missed.
  Future<void> _listenForIncomingFiles() async {
    final source = ref.read(documentSourceProvider);
    if (onWindows) return _listenOnWindows(source);
    _incomingSub = source.incomingFiles.listen(_showIncoming);
    final initial = await source.takeInitialFile();
    if (initial != null) {
      _showIncoming(initial);
    } else {
      await _reopenAfterKill();
    }
  }

  /// The other way round here: a PDF opened before the last time's tabs are
  /// back would be lost. Windows keeps those that come early.
  Future<void> _listenOnWindows(DocumentSource source) async {
    final tabs = ref.read(pdfTabsProvider.notifier);
    final initial = await source.takeInitialFile();
    tabs.restore(
      startWith: initial == null ? null : await source.resolvePath(initial),
    );
    _incomingSub = source.incomingFiles.listen((file) async {
      if (await source.resolvePath(file) case final path?) tabs.open(path);
    });
  }

  /// If Android killed the app while a document was open, open it again
  /// (PLAN.md, Phase 3). Leaving the reader normally clears the flag, so a
  /// plain launch after closing a book still starts at home.
  ///
  /// Not when a file has arrived: the one just chosen wins. Opening a PDF
  /// from another app after a kill starts PageWick without a start-up file,
  /// and sends that PDF to [DocumentSource.incomingFiles] instead.
  Future<void> _reopenAfterKill() async {
    final library = ref.read(libraryRepositoryProvider);
    final state = await library.appState();
    final hash = state.lastOpenDocHash;
    if (!state.wasReading || hash == null) return;
    // Cleared first: if the file is gone, the error shows once, not on
    // every start. Opening the reader sets it again.
    await library.clearReading();
    final document = await library.findByHash(hash);
    if (document == null || _gotFile) return;
    _navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => OpenDocumentScreen(request: OpenRecent(document)),
      ),
    );
  }

  void _showIncoming(IncomingFile file) {
    _gotFile = true;
    // Pushed on top of whatever is showing, including the onboarding screen:
    // shared files work without All files access (PLAN.md, rule 1).
    _navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => OpenDocumentScreen(request: OpenIncoming(file)),
      ),
    );
  }

  @override
  void dispose() {
    _incomingSub?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = ref.watch(appStyleProvider);
    final colour = ref.watch(materialColourProvider);
    final scheme = ref.watch(materialSchemeProvider);
    final expressive = ref.watch(expressiveColourProvider);
    final black = ref.watch(blackBackgroundsProvider);
    final accent = ref.watch(windowsAccentProvider);
    ThemeData theme(Brightness brightness) => onWindows
        ? buildWindowsTheme(brightness, accent)
        : buildTheme(
            style,
            brightness,
            colour: colour,
            scheme: scheme,
            expressive: expressive,
            black: black,
          );
    return MaterialApp(
      navigatorKey: _navigatorKey,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      // Switching style or light/dark cross-fades instead of jumping.
      themeAnimationDuration: Tokens.themeChange,
      themeAnimationCurve: Curves.easeInOut,
      // Flutter 3.50: Material's own translations now come from material_ui,
      // not from the generated AppLocalizations.localizationsDelegates.
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: onWindows
          ? TabsWindow(
              library: const _Library(),
              // Not during the welcome.
              showTabs:
                  ref.watch(onboardingDoneProvider) ||
                  (ref.watch(storageAccessProvider).value ?? false),
            )
          : const _Library(),
      builder: onWindows
          ? (context, child) {
              ref.read(setWindowDarkProvider)(
                Theme.of(context).brightness == Brightness.dark,
              );
              return child!;
            }
          : null,
    );
  }
}

/// The library, after the welcome the first time.
class _Library extends ConsumerWidget {
  const _Library();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = onWindows ? const LibraryWindow() : const HomeScreen();
    if (ref.watch(onboardingDoneProvider)) return library;
    return switch (ref.watch(storageAccessProvider).value) {
      null => const Scaffold(), // still checking; lasts a few milliseconds
      true => library, // already allowed, e.g. after a reinstall
      false => const OnboardingScreen(),
    };
  }
}
