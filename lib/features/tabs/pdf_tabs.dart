import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/settings_store.dart';
import '../library/pdf_mover.dart' show PdfMove;
import '../opening/open_document.dart';
import '../reader/reader_screen.dart' show ReaderStart;

/// A tab of the Windows app: the library's, or a [PdfTab]. Each has its own
/// navigator, so what's opened from it (Organise pages, Combine PDFs) covers
/// that tab alone.
class WindowTab {
  final navigator = GlobalKey<NavigatorState>();

  /// Where the keyboard was in it, for when it's in front again.
  final focus = FocusScopeNode(debugLabel: 'tab');

  /// The screen on top in it; null until the tab has been in front.
  Route<Object?>? get _top => _topOf(navigator.currentState);

  /// Whether closing it would lose something, or stop something being saved.
  bool get _unsaved => _top?.popDisposition == RoutePopDisposition.doNotPop;

  /// Closes the screen over the first one, which may ask before it goes.
  /// False if there's none, or a menu or sheet that closes in its own way.
  bool back() {
    final top = _top;
    if (top == null || top.isFirst || top is! PageRoute) return false;
    unawaited(navigator.currentState!.maybePop());
    return true;
  }
}

Route<Object?>? _topOf(NavigatorState? navigator) {
  Route<Object?>? top;
  navigator?.popUntil((route) {
    top = route;
    return true;
  });
  return top;
}

/// A PDF open in a tab. It's only read once the tab has been in front.
class PdfTab extends WindowTab {
  PdfTab(this._path, {this.password, this.startWith = ReaderStart.read});

  String _path;

  /// Tried before asking, for a copy of a PDF that has one.
  final String? password;

  /// A tool to open with the PDF.
  final ReaderStart startWith;

  /// The reader, once the PDF is open.
  TabReader? reader;

  /// Whether the PDF couldn't be opened.
  bool failed = false;

  String get path => reader?.document.path ?? _path;

  @override
  bool get _unsaved => super._unsaved || (reader?.isUnsaved() ?? false);
}

/// What a reader does for its tab.
class TabReader {
  const TabReader({
    required this.document,
    required this.start,
    required this.isUnsaved,
    required this.mayLeave,
  });

  final OpenedDocument document;

  /// Opens a tool, unless a form or signatures are in the way.
  final ValueChanged<ReaderStart> start;

  /// Whether a form or signatures haven't been saved.
  final ValueGetter<bool> isUnsaved;

  /// Asks about them. False to stay.
  final Future<bool> Function() mayLeave;
}

/// The tabs, from the left, after the library's.
@immutable
class OpenTabs {
  const OpenTabs({
    required this.library,
    required this.pdfs,
    required this.front,
    required this.shown,
  });

  final WindowTab library;
  final List<PdfTab> pdfs;
  final WindowTab front;

  /// Those that have been in front, the latest last. The others haven't
  /// been read yet.
  final List<WindowTab> shown;

  List<WindowTab> get all => [library, ...pdfs];
}

/// The PDFs open in tabs on Windows, kept for the next start. On Android
/// there are none.
class PdfTabs extends Notifier<OpenTabs> {
  /// A question about something unsaved is on screen.
  bool _asking = false;

  @override
  OpenTabs build() {
    final library = WindowTab();
    return OpenTabs(
      library: library,
      pdfs: const [],
      front: library,
      shown: [library],
    );
  }

  SettingsStore get _settings => ref.read(settingsStoreProvider);

  /// Brings back the tabs of the last time. If PageWick was started with a
  /// PDF, that one is in front.
  void restore({String? startWith}) {
    final pdfs = [for (final path in _settings.openTabs) PdfTab(path)];
    final last = _settings.frontTab;
    final front = startWith == null && last >= 0 && last < pdfs.length
        ? pdfs[last]
        : state.front;
    _set(pdfs: pdfs, front: front);
    if (startWith != null) open(startWith);
  }

  /// Shows the PDF at [path]: in its tab if it has one, or in a new one.
  void open(
    String path, {
    String? password,
    ReaderStart startWith = ReaderStart.read,
  }) {
    final tab = _tabOf(path);
    if (tab == null) {
      final added = PdfTab(path, password: password, startWith: startWith);
      _set(pdfs: [...state.pdfs, added], front: added);
    } else if (tab.reader == null && (tab.failed || !_isShown(tab))) {
      _set(
        pdfs: _with(
          tab,
          PdfTab(path, password: password, startWith: startWith),
        ),
        front: tab,
      );
    } else {
      show(tab);
      // Not over a screen that's open in it.
      final free = !(tab.navigator.currentState?.canPop() ?? true);
      if (startWith != ReaderStart.read && free) tab.reader?.start(startWith);
    }
  }

  void show(WindowTab tab) {
    if (tab != state.front) _set(front: tab);
  }

  /// The tab beside the one in front, going round at the ends.
  void step({required bool forward}) {
    final all = state.all;
    final next = all.indexOf(state.front) + (forward ? 1 : -1);
    show(all[next % all.length]);
  }

  /// Closes [tab], asking first if something in it isn't saved.
  Future<void> close(PdfTab tab) async {
    if (await _mayLeave(tab)) remove(tab);
  }

  /// Closes all but [tab], asking first as [close] does. If one stays, they
  /// all do.
  Future<void> closeOthers(PdfTab tab) async {
    final others = [
      for (final pdf in state.pdfs)
        if (pdf != tab) pdf,
    ];
    if (!await _askAbout(others)) return;
    others.forEach(remove);
    show(tab);
  }

  /// Takes [tab] away as it is.
  void remove(PdfTab tab) {
    if (!state.pdfs.contains(tab)) return;
    _set(
      pdfs: [
        for (final pdf in state.pdfs)
          if (pdf != tab) pdf,
      ],
    );
  }

  /// Whether the window can close: asks about each tab that has something
  /// that isn't saved.
  Future<bool> mayQuit() => _askAbout(state.all);

  /// Whether the PDFs at [paths] can be deleted or replaced: asks as
  /// [mayQuit] does, for their tabs.
  Future<bool> mayChange(Iterable<String> paths) =>
      _askAbout([for (final path in paths) ?_tabOf(path)]);

  /// The PDFs [moves] tells of are somewhere else now.
  void follow(List<PdfMove> moves) {
    // All looked up first: a PDF can go where another one was.
    final moved = [
      for (final move in moves)
        if (_tabOf(move.from) case final tab?) (tab, move.to),
    ];
    if (moved.isEmpty) return;
    for (final (tab, to) in moved) {
      tab._path = to;
      tab.reader?.document.movedTo(to);
    }
    _set();
  }

  /// The PDF at [path] is gone.
  void gone(String path) {
    if (_tabOf(path) case final tab?) remove(tab);
  }

  /// Another version is at [path] now: opened afresh, at once if its tab is
  /// in front and otherwise once it is.
  void replaced(String path) {
    final tab = _tabOf(path);
    if (tab == null) return;
    final password = tab.reader?.document.password ?? tab.password;
    _set(pdfs: _with(tab, PdfTab(path, password: password)));
  }

  PdfTab? _tabOf(String path) {
    for (final tab in state.pdfs) {
      if (p.equals(tab.path, path)) return tab;
    }
    return null;
  }

  bool _isShown(WindowTab tab) => state.shown.contains(tab);

  /// The PDFs with [fresh] in the place of [tab].
  List<PdfTab> _with(PdfTab tab, PdfTab fresh) => [
    for (final pdf in state.pdfs) pdf == tab ? fresh : pdf,
  ];

  void _set({List<PdfTab>? pdfs, WindowTab? front}) {
    final before = state;
    final now = pdfs ?? before.pdfs;
    bool open(WindowTab tab) => tab == before.library || now.contains(tab);
    final shown = before.shown.where(open).toList();
    final WindowTab next;
    final wanted = front ?? before.front;
    if (open(wanted)) {
      next = wanted;
    } else {
      final place = before.pdfs.indexOf(wanted as PdfTab);
      next = now.length == before.pdfs.length
          ? now[place] // opened afresh
          : shown.last; // closed: what was in front before it
    }
    state = OpenTabs(
      library: before.library,
      pdfs: now,
      front: next,
      shown: [...shown.where((tab) => tab != next), next],
    );
    _settings.setOpenTabs([
      for (final pdf in now) pdf.path,
    ], front: next is PdfTab ? now.indexOf(next) : -1);
  }

  Future<bool> _askAbout(List<WindowTab> tabs) async {
    final front = state.front;
    for (final tab in tabs) {
      if (!tab._unsaved) continue;
      show(tab);
      if (!await _mayLeave(tab)) return false;
    }
    if (state.all.contains(front)) show(front);
    return true;
  }

  /// Closes the screens over the reader in [tab], then what's being done in
  /// the reader, each asking if something would be lost. False if one stays.
  Future<bool> _mayLeave(WindowTab tab) async {
    if (_asking) return false;
    final navigator = tab.navigator.currentState;
    if (navigator == null) return true; // never in front
    _asking = true;
    try {
      final window = Navigator.of(navigator.context, rootNavigator: true);
      while (true) {
        final top = tab._top;
        if (top == null || top.isFirst) break;
        await navigator.maybePop();
        if (!top.isActive) continue;
        // It asks in a dialog over the whole window, or is busy saving.
        final question = _topOf(window);
        if (question == null || question.isFirst) return false;
        await question.popped;
        // The screen closes itself after the answer.
        await Future<void>.delayed(Duration.zero);
        if (top.isActive) return false;
      }
      if (tab is! PdfTab) return true;
      return await tab.reader?.mayLeave() ?? true;
    } finally {
      _asking = false;
    }
  }
}

final pdfTabsProvider = NotifierProvider<PdfTabs, OpenTabs>(PdfTabs.new);
