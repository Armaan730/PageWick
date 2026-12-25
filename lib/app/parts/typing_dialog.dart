import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// A dialog with something to type in, like an [AlertDialog]. With the
/// keyboard up on a phone on its side there's hardly any height left; a
/// plain one then squashes the field or puts it behind the buttons. This one
/// scrolls, brings the line being typed on back into sight whenever its room
/// changes, and on a low, wide screen has its buttons beside the field.
class TypingDialog extends StatefulWidget {
  const TypingDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
  });

  final String title;
  final Widget content;
  final List<Widget> actions;

  @override
  State<TypingDialog> createState() => _TypingDialogState();
}

class _TypingDialogState extends State<TypingDialog> {
  /// Keeps the field, what's typed and the keyboard when the phone is turned
  /// and the dialog is laid out the other way.
  final _content = GlobalKey();

  /// The dialog shrinks a moment after the keyboard comes up, so the field's
  /// own attempt to stay in sight is too early.
  bool _onRoomChanged(ScrollMetricsNotification _) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      final field = FocusManager.instance.primaryFocus?.context
          ?.findAncestorStateOfType<EditableTextState>();
      if (field == null || !field.mounted) return;
      final caret = field.textEditingValue.selection;
      if (caret.isValid) field.bringIntoView(caret.extent);
    });
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final content = KeyedSubtree(key: _content, child: widget.content);
    // By the screen, not by the room the keyboard leaves: the layout
    // shouldn't change while it slides up.
    final low = screen.height < 480 && screen.width > screen.height;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _onRoomChanged,
      child: low ? _low(context, content) : _usual(content),
    );
  }

  Widget _usual(Widget content) => AlertDialog(
    scrollable: true,
    title: Text(widget.title),
    content: content,
    actions: widget.actions,
  );

  Widget _low(BuildContext context, Widget content) => Dialog(
    insetPadding: const EdgeInsets.symmetric(
      horizontal: 40,
      vertical: Tokens.space2,
    ),
    constraints: const BoxConstraints(maxWidth: 640),
    child: Padding(
      padding: const EdgeInsetsDirectional.only(
        start: Tokens.space6,
        end: Tokens.space4,
      ),
      child: Row(
        spacing: Tokens.space2,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: Tokens.space3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    namesRoute: true,
                    child: Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: Tokens.space1),
                  content,
                ],
              ),
            ),
          ),
          ...widget.actions,
        ],
      ),
    ),
  );
}
