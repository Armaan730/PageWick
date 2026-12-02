import 'package:flutter_riverpod/flutter_riverpod.dart';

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
