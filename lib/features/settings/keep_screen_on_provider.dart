import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/settings_store.dart';

/// Whether the reader keeps the screen awake. Saved like the theme.
class KeepScreenOnNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsStoreProvider).keepScreenOn;

  Future<void> set(bool value) async {
    state = value;
    await ref.read(settingsStoreProvider).setKeepScreenOn(value);
  }
}

final keepScreenOnProvider = NotifierProvider<KeepScreenOnNotifier, bool>(
  KeepScreenOnNotifier.new,
);
