import 'dart:async';

import 'package:flutter/scheduler.dart';

/// Draws a few more frames, the same as the last, shortly after the screen
/// stops changing.
///
/// Some graphics drivers hold back the last frames an app draws until it
/// draws others: seen with Mesa, the open-source driver some custom Android
/// builds use (docs/gotchas.md). Flutter draws only when something changes, so
/// the screen stayed black after unlocking or reopening PageWick, and a tool
/// that arrived late on Home didn't show. The extra frames push the last real
/// one out.
class SettledFrame {
  SettledFrame(this._ask);

  /// Starts doing this for the whole app, for as long as it runs.
  static void install(SchedulerBinding binding) {
    final settled = SettledFrame(() {
      // In the background no frame would come, and one already on its way
      // holds a real change: neither is an extra frame.
      if (!binding.framesEnabled || binding.hasScheduledFrame) return false;
      binding.scheduleFrame();
      return true;
    });
    binding.addPersistentFrameCallback((_) => settled.onFrame());
  }

  /// How long without a new frame counts as settled: a few frames, so
  /// scrolling and animations never get extra ones.
  static const wait = Duration(milliseconds: 50);

  /// The phone this was measured on holds back two frames; one more to spare.
  static const count = 3;

  /// Asks for an extra frame, and says whether one will come.
  final bool Function() _ask;
  Timer? _timer;

  /// How many extra frames the last real one still needs.
  int _left = 0;

  /// The frame about to come is an extra one.
  bool _extra = false;

  /// A frame is being drawn.
  void onFrame() {
    _timer?.cancel();
    _timer = null;
    _left = _extra ? _left - 1 : count;
    _extra = false;
    if (_left == 0) return;
    _timer = Timer(wait, () {
      _timer = null;
      _extra = _ask();
    });
  }
}
