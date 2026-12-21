import 'package:material_ui/material_ui.dart';

/// Replacing or closing a screen from its own code, after waiting for
/// something.
///
/// `Navigator.pushReplacement` and `Navigator.pop` act on whatever screen is
/// on top, and by then that may not be this one: Back may have closed it (it
/// is still `mounted` while it slides away), or a PDF from another app may
/// have opened over it. Take the route before waiting, with
/// `ModalRoute.of(context)!`, then use these.
extension OwnScreen on Route<Object?> {
  /// Puts [next] where this screen is. Does nothing if it was closed.
  void replaceWith(Route<void> next) {
    if (!isActive) return;
    if (isCurrent) {
      navigator!.pushReplacement(next);
    } else {
      // Under another screen, which stays on top.
      navigator!.replace(oldRoute: this, newRoute: next);
    }
  }

  /// Closes this screen, and no other. Does nothing if it was closed.
  void close([Object? result]) {
    if (!isActive) return;
    if (isCurrent) {
      navigator!.pop(result);
    } else {
      navigator!.removeRoute(this, result);
    }
  }
}
