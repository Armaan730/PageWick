import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../app/parts/windows_parts.dart';
import '../../app/windows_icons.dart';
import '../../core/platform/document_source.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../library/pdf_table.dart' show pdfTitle;
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import '../settings/keep_screen_on_provider.dart';
import 'pdf_tabs.dart';
import 'title_bar.dart';

/// The Windows app's window: the library in the first tab and each open PDF
/// in one of its own.
class TabsWindow extends ConsumerStatefulWidget {
  const TabsWindow({super.key, required this.library, this.showTabs = true});

  final Widget library;

  /// Not during the welcome, until a PDF is open.
  final bool showTabs;

  @override
  ConsumerState<TabsWindow> createState() => _TabsWindowState();
}

class _TabsWindowState extends ConsumerState<TabsWindow> {
  late final AppWindow _window;

  bool _awake = false;

  PdfTabs get _tabs => ref.read(pdfTabsProvider.notifier);

  @override
  void initState() {
    super.initState();
    _window = AppWindow(mayClose: () => _tabs.mayQuit());
    ref.listenManual(pdfTabsProvider.select((tabs) => tabs.front), (_, front) {
      _keepAwake();
      // Once it's on screen: until then it can't have the keyboard.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ref.read(pdfTabsProvider).front == front) {
          front.focus.requestFocus();
        }
      });
    }, fireImmediately: true);
    ref.listenManual(keepScreenOnProvider, (_, _) => _keepAwake());
  }

  @override
  void dispose() {
    _window.dispose();
    super.dispose();
  }

  /// The screen stays on while a PDF is in front, if that's wanted.
  void _keepAwake() {
    final awake =
        ref.read(pdfTabsProvider).front is PdfTab &&
        ref.read(keepScreenOnProvider);
    if (awake == _awake) return;
    _awake = awake;
    final logger = ref.read(loggerProvider);
    unawaited(
      WakelockPlus.toggle(enable: awake).catchError(
        (Object e, StackTrace stack) =>
            logger.error(e, stack, context: 'keep the screen on'),
      ),
    );
  }

  /// Opens a PDF from anywhere, in a chosen folder or not.
  Future<void> _choose() async {
    final path = await ref.read(documentSourceProvider).choosePdf();
    if (path != null && mounted) _tabs.open(path);
  }

  void _closeFront() {
    if (ref.read(pdfTabsProvider).front case final PdfTab tab) {
      _tabs.close(tab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabs = ref.watch(pdfTabsProvider);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(
          LogicalKeyboardKey.keyO,
          control: true,
          includeRepeats: false,
        ): _choose,
        const SingleActivator(
          LogicalKeyboardKey.keyW,
          control: true,
          includeRepeats: false,
        ): _closeFront,
        const SingleActivator(LogicalKeyboardKey.tab, control: true): () =>
            _tabs.step(forward: true),
        const SingleActivator(
          LogicalKeyboardKey.tab,
          control: true,
          shift: true,
        ): () =>
            _tabs.step(forward: false),
      },
      child: FocusScope(
        child: Column(
          children: [
            TitleBar(
              window: _window,
              child: widget.showTabs || tabs.pdfs.isNotEmpty
                  ? TabStrip(tabs: tabs, onOpen: _choose)
                  : const _AppName(),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => MediaQuery(
                  // What's in a tab has the window without the tabs.
                  data: MediaQuery.of(context)
                      .copyWith(size: constraints.biggest),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Those that haven't been in front aren't read yet.
                      for (final tab in tabs.all)
                        if (tabs.shown.contains(tab))
                          _TabBody(
                            key: ObjectKey(tab),
                            tab: tab,
                            front: tab == tabs.front,
                            child: tab is PdfTab
                                ? OpenDocumentScreen(
                                    request: OpenPath(tab.path),
                                    password: tab.password,
                                    startWith: tab.startWith,
                                  )
                                : widget.library,
                          ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// In the title bar while there are no tabs.
class _AppName extends StatelessWidget {
  const _AppName();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 8, bottom: 4),
    child: Center(
      widthFactor: 1,
      child: Text(
        AppLocalizations.of(context).appTitle,
        style: const TextStyle(fontSize: 13, height: 18 / 13),
      ),
    ),
  );
}

/// What a tab holds. Behind another one it's kept as it is, but not drawn,
/// and out of the keyboard's reach.
class _TabBody extends StatefulWidget {
  const _TabBody({
    super.key,
    required this.tab,
    required this.front,
    required this.child,
  });

  final WindowTab tab;
  final bool front;

  /// Its first screen.
  final Widget child;

  @override
  State<_TabBody> createState() => _TabBodyState();
}

class _TabBodyState extends State<_TabBody> {
  @override
  void dispose() {
    widget.tab.focus.dispose();
    super.dispose();
  }

  /// Escape and Alt+Left, if nothing on the screen itself took them.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) =>
      event is KeyDownEvent &&
          (event.logicalKey == LogicalKeyboardKey.escape ||
              event.logicalKey == LogicalKeyboardKey.arrowLeft &&
                  HardwareKeyboard.instance.isAltPressed) &&
          widget.tab.back()
      ? KeyEventResult.handled
      : KeyEventResult.ignored;

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: !widget.front,
    child: TickerMode(
      enabled: widget.front,
      child: ExcludeFocus(
        excluding: !widget.front,
        child: FocusScope(
          node: widget.tab.focus,
          onKeyEvent: _onKey,
          child: Listener(
            // The mouse's own Back button.
            onPointerDown: (event) {
              if (event.buttons == kBackMouseButton) widget.tab.back();
            },
            child: _InTab(
              tab: widget.tab,
              child: Navigator(
                key: widget.tab.navigator,
                onGenerateRoute: (_) =>
                    MaterialPageRoute<void>(builder: (_) => widget.child),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _InTab extends InheritedWidget {
  const _InTab({required this.tab, required super.child});

  final WindowTab tab;

  @override
  bool updateShouldNotify(_InTab old) => false; // always the same one
}

/// The PDF's tab that [context] is in; null in the library, and on Android.
PdfTab? pdfTabOf(BuildContext context) =>
    switch (context.getInheritedWidgetOfExactType<_InTab>()?.tab) {
      final PdfTab tab => tab,
      _ => null,
    };

/// The tabs along the top: the library, the PDFs, and + to open another.
/// They get narrower as there are more, and then they scroll.
class TabStrip extends ConsumerStatefulWidget {
  const TabStrip({super.key, required this.tabs, required this.onOpen});

  final OpenTabs tabs;
  final VoidCallback onOpen;

  /// A PDF's tab.
  static const widest = 236.0;
  static const narrowest = 112.0;

  @override
  ConsumerState<TabStrip> createState() => _TabStripState();
}

class _TabStripState extends ConsumerState<TabStrip> {
  final _scroll = ScrollController();

  /// The tab brought into sight last, and the room there was.
  (WindowTab, double)? _inSight;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _bringIntoSight(int index, double width) {
    if (!_scroll.hasClients || index < 0) return;
    final position = _scroll.position;
    final start = index * width;
    final least = start + width - position.viewportDimension;
    final double to = position.pixels.clamp(math.min(least, start), start);
    if (to != position.pixels) position.jumpTo(to);
  }

  /// The wheel scrolls them sideways.
  void _onWheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_scroll.hasClients) return;
    final position = _scroll.position;
    final by = event.scrollDelta.dy + event.scrollDelta.dx;
    position.jumpTo(
      (position.pixels + by).clamp(0, position.maxScrollExtent).toDouble(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tabs = widget.tabs;
    final controller = ref.read(pdfTabsProvider.notifier);
    final scale = titleBarScale(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final named = constraints.maxWidth >= 480 * scale;
        final library = (named ? 104.0 : 44.0) * scale;
        final add = 40 * scale;
        final width =
            ((constraints.maxWidth - library - add) /
                    math.max(1, tabs.pdfs.length))
                .clamp(TabStrip.narrowest * scale, TabStrip.widest * scale);
        final inSight = (tabs.front, constraints.maxWidth);
        if (_inSight != inSight) {
          _inSight = inSight;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _bringIntoSight(
              widget.tabs.pdfs.indexWhere((tab) => tab == inSight.$1),
              width,
            );
          });
        }
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Tab(
              icon: WindowsIcons.home,
              name: l10n.libraryTabsLabel,
              named: named,
              width: library,
              front: tabs.front == tabs.library,
              onTap: () => controller.show(tabs.library),
            ),
            Flexible(
              child: Listener(
                onPointerSignal: _onWheel,
                child: SingleChildScrollView(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final tab in tabs.pdfs)
                        RightClickMenu(
                          key: ObjectKey(tab),
                          choices: () => [
                            MenuChoice(
                              WindowsIcons.clear,
                              l10n.tabsCloseThis,
                              () => controller.close(tab),
                              keys: tab == tabs.front
                                  ? const SingleActivator(
                                      LogicalKeyboardKey.keyW,
                                      control: true,
                                    )
                                  : null,
                            ),
                            if (tabs.pdfs.length > 1)
                              MenuChoice(
                                WindowsIcons.remove,
                                l10n.tabsCloseOthers,
                                () => controller.closeOthers(tab),
                              ),
                          ],
                          child: _Tab(
                            icon: WindowsIcons.pdf,
                            name: pdfTitle(p.basename(tab.path)),
                            tooltip: tab.path,
                            width: width,
                            front: tab == tabs.front,
                            onTap: () => controller.show(tab),
                            onClose: () => controller.close(tab),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 4),
              child: Center(
                child: IconButton(
                  icon: const Icon(WindowsIcons.add, size: 16),
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(32),
                  ),
                  tooltip: l10n.tabsOpen,
                  onPressed: widget.onOpen,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.icon,
    required this.name,
    this.named = true,
    this.tooltip,
    required this.width,
    required this.front,
    required this.onTap,
    this.onClose,
  });

  final IconData icon;
  final String name;

  /// Whether there's room for the name.
  final bool named;

  /// Where the PDF is.
  final String? tooltip;
  final double width;
  final bool front;
  final VoidCallback onTap;

  /// Null for the library, which stays.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final ink = front ? scheme.onSurface : scheme.onSurfaceVariant;
    final tab = Semantics(
      container: true,
      selected: front,
      button: true,
      label: name,
      child: Material(
        // The one in front is part of what's under it.
        color: front ? scheme.surface : Colors.transparent,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // Afresh in front: a shade that's there already isn't taken away.
          key: ValueKey(front),
          onTap: onTap,
          // Darker, the one in front would look like the others.
          hoverColor: front ? Colors.transparent : null,
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              start: 12,
              end: onClose == null ? 12 : 6,
            ),
            child: Row(
              spacing: 8,
              children: [
                Icon(icon, size: 16, color: ink),
                if (named)
                  Expanded(
                    child: ExcludeSemantics(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 18 / 13,
                          color: ink,
                        ),
                      ),
                    ),
                  ),
                if (onClose != null)
                  IconButton(
                    icon: Icon(WindowsIcons.clear, size: 12, color: ink),
                    style: IconButton.styleFrom(
                      minimumSize: const Size.square(26),
                      padding: EdgeInsets.zero,
                    ),
                    tooltip: l10n.tabsClose,
                    onPressed: onClose,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return SizedBox(
      width: width,
      child: GestureDetector(
        // The middle button closes it, as in a browser.
        onTertiaryTapUp: onClose == null ? null : (_) => onClose!(),
        excludeFromSemantics: true,
        child: switch (tooltip ?? (named ? null : name)) {
          final text? => Tooltip(
            message: text,
            excludeFromSemantics: true,
            waitDuration: const Duration(milliseconds: 600),
            child: tab,
          ),
          null => tab,
        },
      ),
    );
  }
}
