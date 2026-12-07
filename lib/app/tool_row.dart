import 'package:material_ui/material_ui.dart';

import 'theme/tokens.dart';

/// A selected item's name and its tools (48 dp icon buttons) in one row, as
/// in the New PDF and Organise pages screens. When the name and every tool
/// won't fit side by side (a narrow phone, large text), the name goes above
/// the tools.
class ToolRow extends StatelessWidget {
  const ToolRow({super.key, required this.label, required this.tools});

  final String label;
  final List<Widget> tools;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleSmall;
    final text = Text(label, style: style, overflow: TextOverflow.ellipsis);
    return LayoutBuilder(
      builder: (context, box) {
        final painter = TextPainter(
          text: TextSpan(text: label, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final labelWidth = painter.width;
        painter.dispose();
        if (labelWidth + Tokens.space2 + tools.length * 48 <= box.maxWidth) {
          return Row(
            children: [
              Expanded(child: text),
              ...tools,
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            text,
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: tools,
            ),
          ],
        );
      },
    );
  }
}
