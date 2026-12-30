import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/windows_icons.dart';
import '../../core/pdf/pdf_service.dart';
import '../../core/platform/on_windows.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../settings/reading_defaults_provider.dart';
import '../sign/page_mark.dart';
import '../sign/stamps.dart';
import 'field_looks.dart';
import 'form_filling.dart';

/// The ink filled-in values are shown in: the dark grey the page's own
/// text usually is.
const fieldInk = Color(0xFF202124);

/// Fields smaller than this on screen are still this easy to tap.
const fieldTouch = 44.0;

/// The field a tap at [at] on [page] is for, with the box tapped: the one
/// under the finger, else the nearest within a fingertip ([fieldTouch]).
/// [at] is in points from the top left of the page as shown, and
/// [pixelsPerPoint] is how large a point is on screen.
///
/// The reader asks this for every tap while filling in. The boxes don't take
/// taps themselves: pdfrx has a tap area of its own over the whole page for
/// links, counts most form fields as links, and which area gets a tap
/// changes as the pages are drawn (docs/gotchas.md).
(FillableField, PdfFormWidget)? fieldAt(
  Offset at, {
  required PdfPage page,
  required List<FillableField> fields,
  required double pixelsPerPoint,
}) {
  final least = fieldTouch / pixelsPerPoint;
  (FillableField, PdfFormWidget)? best;
  var bestAway = double.infinity, bestArea = double.infinity;
  for (final field in fields) {
    for (final widget in field.widgets) {
      if (widget.page != page.pageNumber) continue;
      final rect = widget.rect.toRect(page: page);
      final reach = Rect.fromCenter(
        center: rect.center,
        width: math.max(rect.width, least),
        height: math.max(rect.height, least),
      );
      if (!reach.contains(at)) continue;
      final dx = math.max(0.0, math.max(rect.left - at.dx, at.dx - rect.right));
      final dy = math.max(0.0, math.max(rect.top - at.dy, at.dy - rect.bottom));
      final away = dx * dx + dy * dy;
      // One field inside another: the smaller.
      final area = rect.width * rect.height;
      if (away < bestAway || (away == bestAway && area < bestArea)) {
        best = (field, widget);
        bestAway = away;
        bestArea = area;
      }
    }
  }
  return best;
}

/// Boxes over the fields of [page] to fill in, shown at [pageRect], while a
/// form is being filled in. [onTap] is TalkBack's; other taps go through to
/// the page ([fieldAt]).
List<Widget> formFieldOverlays(
  PdfPage page,
  Rect pageRect, {
  required OpenedDocument document,
  required List<FillableField> fields,
  required void Function(FillableField field, PdfFormWidget widget) onTap,
}) => [
  for (final field in fields)
    for (final widget in field.widgets)
      if (widget.page == page.pageNumber)
        if (widget.rect.toRect(page: page, scaledPageSize: pageRect.size)
            case final rect)
          Positioned.fromRect(
            key: ValueKey(('field', widget.page, widget.index)),
            rect: rect,
            child: _FieldBox(
              document: document,
              field: field,
              widget: widget,
              size: rect.size,
              scale: pageRect.width / page.width,
              onTap: () => onTap(field, widget),
            ),
          ),
];

class _FieldBox extends ConsumerWidget {
  const _FieldBox({
    required this.document,
    required this.field,
    required this.widget,
    required this.size,
    required this.scale,
    required this.onTap,
  });

  final OpenedDocument document;
  final FillableField field;
  final PdfFormWidget widget;

  /// The field's size on screen.
  final Size size;

  /// Screen pixels per point.
  final double scale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = formFillingProvider(document);
    final values = ref.watch(provider.select((s) => s.values));
    final original = ref.watch(provider.select((s) => s.original));
    final typing = ref.watch(provider.select((s) => s.typing)) == field.name;
    final pageColour = ref.watch(pageColourProvider);
    final paper = pageColour.apply(Colors.white);
    final mark = pageMark(context, pageColour);
    final ink = pageColour.apply(fieldInk);
    final checkable =
        widget.kind == PdfFieldKind.checkBox ||
        widget.kind == PdfFieldKind.radio;
    final checked = checkable && values.checked(widget);
    // What the page shows under the box is the PDF's own value: covered
    // only where something else is to be seen.
    final Widget? shown;
    var cover = false;
    switch (field.kind) {
      case PdfFieldKind.text:
        final text = values.texts[field.name] ?? '';
        cover = typing || text != (original.texts[field.name] ?? '');
        shown = cover
            ? _value(field.first.secret ? '•' * text.length : text, ink)
            : null;
      case PdfFieldKind.comboBox || PdfFieldKind.listBox:
        final option = values.choices[field.name];
        cover = option != original.choices[field.name];
        shown = cover && option != null
            ? _value(field.first.options[option], ink)
            : null;
      case PdfFieldKind.checkBox || PdfFieldKind.radio:
        cover = checked != original.checked(widget);
        // The PDF's own box is covered too, so it's drawn again.
        shown = cover
            ? CustomPaint(
                size: size,
                painter: _MarkPainter(
                  round: widget.kind == PdfFieldKind.radio,
                  on: checked,
                  colour: ink,
                ),
              )
            : null;
      case PdfFieldKind.signature:
        final signature = values.signatures[field.name];
        cover = signature != null;
        shown = signature != null
            ? Padding(
                padding: EdgeInsets.all(size.shortestSide * 0.08),
                child: StampPicture(
                  SignatureStamp(signature),
                  pageColour: pageColour,
                ),
              )
            : _TapToSign(height: size.height, colour: mark);
      case PdfFieldKind.other:
        shown = null;
    }
    final box = Container(
      width: size.width,
      height: size.height,
      decoration: BoxDecoration(
        color: cover
            ? Color.alphaBlend(mark.withValues(alpha: 0.08), paper)
            : mark.withValues(alpha: typing ? 0.16 : 0.08),
        border: checkable ? null : Border(bottom: BorderSide(color: mark)),
      ),
      foregroundDecoration: typing
          ? BoxDecoration(border: Border.all(color: mark, width: 2))
          : null,
      clipBehavior: Clip.hardEdge,
      alignment: field.isText && field.first.multiline
          ? AlignmentDirectional.topStart
          : AlignmentDirectional.centerStart,
      child: shown,
    );
    return Semantics(
      container: true,
      button: !checkable,
      checked: checkable ? checked : null,
      inMutuallyExclusiveGroup: widget.kind == PdfFieldKind.radio,
      label: _label(l10n, values),
      value: _spokenValue(l10n, values),
      onTap: onTap,
      excludeSemantics: true,
      child: IgnorePointer(child: box),
    );
  }

  /// The value as text, at the size the field asks for (or, when it fits
  /// itself, one that fits its height).
  Widget _value(String text, Color ink) {
    final points = valuePoints(widget, multiline: field.first.multiline);
    return Padding(
      padding: valuePadding * scale,
      child: Text(
        text,
        maxLines: field.first.multiline ? null : 1,
        softWrap: field.first.multiline,
        overflow: TextOverflow.clip,
        textScaler: TextScaler.noScaling,
        style: valueStyle(points * scale, ink),
      ),
    );
  }

  String _label(AppLocalizations l10n, FormValues values) {
    final label = field.label;
    final what = switch (widget.kind) {
      PdfFieldKind.text => l10n.formFieldText(label),
      PdfFieldKind.comboBox ||
      PdfFieldKind.listBox => l10n.formFieldList(label),
      PdfFieldKind.checkBox => l10n.formFieldTick(label),
      PdfFieldKind.radio => l10n.formFieldRound(label, widget.exportValue),
      PdfFieldKind.signature => l10n.formFieldSignature(label),
      PdfFieldKind.other => label,
    };
    final answered = widget.kind == PdfFieldKind.checkBox
        ? field.widgets.any(values.checked)
        : values.filled(field);
    return widget.required && !answered
        ? '$what, ${l10n.formFieldRequired}'
        : what;
  }

  String? _spokenValue(AppLocalizations l10n, FormValues values) =>
      switch (widget.kind) {
        PdfFieldKind.text => switch (values.texts[field.name] ?? '') {
          '' => l10n.formFieldEmpty,
          // Never read a password out.
          _ when field.first.secret => null,
          final text => text,
        },
        PdfFieldKind.comboBox ||
        PdfFieldKind.listBox => switch (values.choices[field.name]) {
          final option? when field.first.options[option].trim().isNotEmpty =>
            field.first.options[option],
          _ => l10n.formFieldEmpty,
        },
        PdfFieldKind.signature =>
          values.signatures.containsKey(field.name)
              ? l10n.formFieldSigned
              : l10n.formFieldEmpty,
        _ => null,
      };
}

/// "Tap to sign" in an empty signature box, when there's room for it.
class _TapToSign extends StatelessWidget {
  const _TapToSign({required this.height, required this.colour});

  final double height;
  final Color colour;

  @override
  Widget build(BuildContext context) {
    if (height < 18) return const SizedBox.shrink();
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                onWindows ? WindowsIcons.sign : Icons.draw_outlined,
                size: 16,
                color: colour,
              ),
              const SizedBox(width: 4),
              Text(
                onWindows
                    ? AppLocalizations.of(context).readerFormSign
                    : AppLocalizations.of(context).formTapToSign,
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: 11, color: colour),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tick box or round button, with its tick or dot when it's [on].
class _MarkPainter extends CustomPainter {
  const _MarkPainter({
    required this.round,
    required this.on,
    required this.colour,
  });

  final bool round;
  final bool on;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final centre = size.center(Offset.zero);
    final frame = Paint()
      ..color = colour
      ..style = PaintingStyle.stroke;
    round
        ? canvas.drawCircle(centre, side / 2 - 0.5, frame)
        : canvas.drawRect((Offset.zero & size).deflate(0.5), frame);
    if (!on) return;
    if (round) {
      canvas.drawCircle(centre, side * 0.25, Paint()..color = colour);
      return;
    }
    final s = side * 0.8;
    final o = centre - Offset(s / 2, s / 2);
    canvas.drawPath(
      Path()
        ..moveTo(o.dx + s * 0.18, o.dy + s * 0.53)
        ..lineTo(o.dx + s * 0.4, o.dy + s * 0.75)
        ..lineTo(o.dx + s * 0.84, o.dy + s * 0.27),
      Paint()
        ..color = colour
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, side * 0.12)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.round != round || old.on != on || old.colour != colour;
}
