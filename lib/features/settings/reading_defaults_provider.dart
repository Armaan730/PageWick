import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/page_colour.dart';
import '../../core/storage/settings_store.dart';
import '../../core/storage/tables.dart';

/// How documents open the first time: scrolling or one page at a time.
class DefaultModeNotifier extends Notifier<ScrollMode> {
  @override
  ScrollMode build() => ref.watch(settingsStoreProvider).defaultScrollMode;

  Future<void> set(ScrollMode mode) async {
    state = mode;
    await ref.read(settingsStoreProvider).setDefaultScrollMode(mode);
  }
}

final defaultModeProvider = NotifierProvider<DefaultModeNotifier, ScrollMode>(
  DefaultModeNotifier.new,
);

/// Whether documents open fitted to the width (true) or the whole page.
class DefaultFitWidthNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsStoreProvider).defaultFitWidth;

  Future<void> set(bool fitWidth) async {
    state = fitWidth;
    await ref.read(settingsStoreProvider).setDefaultFitWidth(fitWidth);
  }
}

final defaultFitWidthProvider = NotifierProvider<DefaultFitWidthNotifier, bool>(
  DefaultFitWidthNotifier.new,
);

/// Two pages side by side in landscape. Changed from the reader or Settings.
class TwoPagesNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsStoreProvider).twoPagesWhenWide;

  Future<void> set(bool value) async {
    state = value;
    await ref.read(settingsStoreProvider).setTwoPagesWhenWide(value);
  }
}

final twoPagesProvider = NotifierProvider<TwoPagesNotifier, bool>(
  TwoPagesNotifier.new,
);

/// Normal, sepia or night pages. Changed from the reader or from Settings.
class PageColourNotifier extends Notifier<PageColour> {
  @override
  PageColour build() => ref.watch(settingsStoreProvider).pageColour;

  Future<void> set(PageColour colour) async {
    state = colour;
    await ref.read(settingsStoreProvider).setPageColour(colour);
  }
}

final pageColourProvider = NotifierProvider<PageColourNotifier, PageColour>(
  PageColourNotifier.new,
);
