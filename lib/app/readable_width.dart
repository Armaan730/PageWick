import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme/tokens.dart';

/// Side padding that keeps a list's content at most [Tokens.readableWidth]
/// wide and centred, on tablets and in landscape. The list itself stays
/// full width, so a drag in the margins still scrolls it.
///
/// [base] is the padding the list wants anyway; the sides are added to it.
EdgeInsets readableInsets(
  BuildContext context, [
  EdgeInsets base = EdgeInsets.zero,
]) {
  final width = MediaQuery.sizeOf(context).width;
  final side = math.max(0.0, (width - Tokens.readableWidth) / 2);
  return base + EdgeInsets.symmetric(horizontal: side);
}

/// For content that isn't a list (a search row, onboarding): centred and at
/// most [maxWidth] wide.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({
    super.key,
    this.maxWidth = Tokens.readableWidth,
    required this.child,
  });

  final double maxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}
