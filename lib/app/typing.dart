import 'package:flutter/widgets.dart';

/// Whether the keyboard is in a text box, whose keys (Delete, the arrows)
/// then aren't for anything round it.
bool get isTyping =>
    FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<EditableText>() !=
    null;
