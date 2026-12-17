import 'package:material_ui/material_ui.dart';

/// How long a message with a button stays: longer than a plain one, so
/// there's time to read it and reach the button.
const actionMessageDuration = Duration(seconds: 6);

/// Shows [text] at the bottom with a button, such as "Moved 2 PDFs / Undo".
///
/// It closes by itself, since it covers the bar underneath. Flutter would
/// keep any message with a button until it's swiped away; that's kept only
/// for people using TalkBack, who need longer to get to the button.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showActionMessage(
  ScaffoldMessengerState messenger, {
  required String text,
  required String label,
  required VoidCallback onPressed,
}) => messenger.showSnackBar(
  SnackBar(
    content: Text(text),
    duration: actionMessageDuration,
    persist: MediaQuery.accessibleNavigationOf(messenger.context),
    action: SnackBarAction(label: label, onPressed: onPressed),
  ),
);
