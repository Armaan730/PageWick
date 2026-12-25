import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/parts/grouped_row.dart';
import '../../app/parts/joined_buttons.dart';
import '../../app/parts/large_app_bar.dart';
import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../tools/tool_bar.dart';
import 'signature.dart';
import 'signature_pad.dart';

/// A signature just drawn, and whether to keep it for next time.
@immutable
class DrawnSignature {
  const DrawnSignature(this.signature, {required this.keep});

  final Signature signature;
  final bool keep;
}

/// Black, and the blue of a pen, which shows that a printed page was signed
/// rather than copied.
const signatureInks = [Color(0xFF202124), Color(0xFF1B4FA8)];

/// The pen's widths on the pad, in logical pixels.
const signaturePens = [2.6, 4.0, 6.4];

/// Draw a signature or initials with a finger. Closes with a
/// [DrawnSignature], or null. On a phone held sideways the pad fills the
/// screen and the pen's tools move into the bar.
class DrawSignatureScreen extends StatefulWidget {
  const DrawSignatureScreen({super.key, this.kind = SignatureKind.signature});

  /// What it starts with; it can be changed there.
  final SignatureKind kind;

  @override
  State<DrawSignatureScreen> createState() => _DrawSignatureScreenState();
}

class _DrawSignatureScreenState extends State<DrawSignatureScreen> {
  late var _kind = widget.kind;
  var _strokes = <List<Offset>>[];
  int _ink = 0;
  int _pen = 1;
  bool _keep = true;

  bool get _blank => _strokes.isEmpty;

  void _use() => Navigator.of(context).pop(
    DrawnSignature(
      Signature(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        kind: _kind,
        color: signatureInks[_ink],
        width: signaturePens[_pen],
        strokes: _strokes,
      ),
      keep: _keep,
    ),
  );

  /// Back with something drawn asks first: a stroke that starts at the
  /// screen's edge can be taken for Android's Back gesture.
  Future<void> _leave() async {
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.signDiscardDrawing),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.newPdfDiscard),
          ),
        ],
      ),
    );
    if (discard == true && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final size = MediaQuery.sizeOf(context);
    // A phone on its side: too low for everything under the pad.
    final sideways = size.width > size.height && size.height < 560;
    final signing = _kind == SignatureKind.signature;
    final pad = SignaturePad(
      strokes: _strokes,
      color: signatureInks[_ink],
      penWidth: signaturePens[_pen],
      label: l10n.signPad,
      hint: signing ? l10n.signPadSignature : l10n.signPadInitials,
      onStroke: (stroke) => setState(() => _strokes = [..._strokes, stroke]),
    );
    final floating = PageWickDecor.of(context).floatingBars;
    final close = CloseButton(
      onPressed: () => Navigator.of(context).maybePop(),
    );
    final title = Text(
      signing ? l10n.signDrawSignature : l10n.signDrawInitials,
    );
    return PopScope(
      canPop: _blank,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: floating
            ? largeAppBar(
                context,
                leading: close,
                title: FittedBox(fit: BoxFit.scaleDown, child: title),
                actions: [
                  if (sideways) SizedBox(width: 240, child: _kinds(l10n)),
                ],
              )
            : AppBar(
                leading: close,
                title: title,
                actions: [
                  if (sideways)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: Tokens.space4,
                      ),
                      child: _kinds(l10n),
                    ),
                ],
              ),
        body: SafeArea(
          bottom: false,
          child: sideways
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Tokens.space4,
                    Tokens.space2,
                    Tokens.space4,
                    Tokens.space3,
                  ),
                  child: pad,
                )
              : _upright(l10n, pad),
        ),
        bottomNavigationBar: floating
            ? _dock(l10n, sideways: sideways)
            : ToolBar(
                leading: sideways ? _tools(l10n, onBar: true) : null,
                leadingWidth: _toolsWidth,
                title: _blank
                    ? l10n.signNothingDrawn
                    : signing
                    ? l10n.signSignatureReady
                    : l10n.signInitialsReady,
                // Sideways there's no room for the switch, so say how it's
                // set.
                detail: sideways && _keep ? l10n.signKept : l10n.signNext,
                actions: [
                  ToolBarButton(
                    label: l10n.signUse,
                    onPressed: _blank ? null : _use,
                  ),
                ],
              ),
      ),
    );
  }

  /// Undo and Clear with *Use it* beside them, where bars float. Sideways
  /// the pen's choices and the switch are on it too.
  Widget _dock(AppLocalizations l10n, {required bool sideways}) => FloatingDock(
    label: l10n.drawToolsLabel,
    tools: [
      if (sideways) ...[
        ..._inksAndPens(l10n, onBar: true),
        DockTool(
          icon: Icon(_keep ? Icons.push_pin : Icons.push_pin_outlined),
          label: l10n.signKeepShort,
          chosen: _keep,
          onPressed: () => setState(() => _keep = !_keep),
        ),
      ],
      DockTool(
        icon: const Icon(Icons.undo),
        label: l10n.undo,
        onPressed: _blank ? null : _undo,
      ),
      DockTool(
        icon: const Icon(Icons.delete_outline),
        label: l10n.signClear,
        onPressed: _blank ? null : _clear,
      ),
    ],
    button: MainButton(
      icon: Icons.check,
      label: l10n.signUse,
      name: MainButtonName.under,
      round: true,
      onPressed: _blank ? null : _use,
    ),
  );

  void _undo() =>
      setState(() => _strokes = _strokes.sublist(0, _strokes.length - 1));

  void _clear() => setState(() => _strokes = []);

  Widget _upright(AppLocalizations l10n, Widget pad) {
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
    final floating = PageWickDecor.of(context).floatingBars;
    return SingleChildScrollView(
      padding: readableInsets(
        context,
        const EdgeInsets.symmetric(horizontal: Tokens.space4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: Tokens.space3),
          _kinds(l10n),
          const SizedBox(height: Tokens.space4),
          LayoutBuilder(
            builder: (context, box) => SizedBox(
              height: (box.maxWidth * 0.74).clamp(180, 360),
              child: pad,
            ),
          ),
          const SizedBox(height: Tokens.space2),
          if (floating)
            Center(
              child: Material(
                color: theme.colorScheme.surfaceContainer,
                shape: const StadiumBorder(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: _inksAndPens(l10n, onBar: false),
                  ),
                ),
              ),
            )
          else
            _tools(l10n, onBar: false),
          const SizedBox(height: Tokens.space2),
          Row(
            children: [
              Icon(Icons.screen_rotation, size: 22, color: quiet),
              const SizedBox(width: Tokens.space3),
              Expanded(
                child: Text(
                  l10n.signTurnPhone,
                  style: theme.textTheme.bodyMedium?.copyWith(color: quiet),
                ),
              ),
            ],
          ),
          const SizedBox(height: Tokens.space4),
          if (floating)
            GroupedRow(
              index: 0,
              count: 1,
              child: _keepSwitch(l10n, Tokens.space4),
            )
          else ...[
            const Divider(height: 1),
            _keepSwitch(l10n, 0),
          ],
          const SizedBox(height: Tokens.space2),
        ],
      ),
    );
  }

  Widget _keepSwitch(AppLocalizations l10n, double side) => SwitchListTile(
    contentPadding: EdgeInsets.symmetric(horizontal: side),
    title: Text(l10n.signKeep),
    subtitle: Text(l10n.signKeepDetail),
    value: _keep,
    onChanged: (keep) => setState(() => _keep = keep),
  );

  Widget _kinds(AppLocalizations l10n) {
    void choose(SignatureKind kind) => setState(() => _kind = kind);
    final kinds = [
      (SignatureKind.signature, l10n.signSignature),
      (SignatureKind.initials, l10n.signInitials),
    ];
    if (PageWickDecor.of(context).floatingBars) {
      return JoinedButtons(
        fill: true,
        choices: kinds,
        chosen: _kind,
        onChosen: choose,
      );
    }
    return SegmentedButton<SignatureKind>(
      showSelectedIcon: false,
      segments: [
        for (final (kind, name) in kinds)
          ButtonSegment(value: kind, label: Text(name)),
      ],
      selected: {_kind},
      onSelectionChanged: (kind) => choose(kind.single),
    );
  }

  /// Seven buttons and the gap between the inks and the pens.
  static const _toolsWidth = 7 * 48.0 + Tokens.space2;

  /// Ink, pen width, Undo and Clear.
  Widget _tools(AppLocalizations l10n, {required bool onBar}) {
    final scheme = Theme.of(context).colorScheme;
    final plain = onBar ? PageWickDecor.of(context).onBar : scheme.onSurface;
    Widget button(IconData icon, String name, VoidCallback onPressed) =>
        IconButton(
          icon: Icon(icon),
          tooltip: name,
          style: IconButton.styleFrom(
            foregroundColor: onBar ? plain : scheme.primary,
            disabledForegroundColor: plain.withValues(alpha: 0.38),
          ),
          onPressed: _blank ? null : onPressed,
        );
    return Row(
      children: [
        ..._inksAndPens(l10n, onBar: onBar),
        if (!onBar) const Spacer(),
        button(Icons.undo, l10n.undo, _undo),
        button(Icons.delete_outline, l10n.signClear, _clear),
      ],
    );
  }

  List<Widget> _inksAndPens(AppLocalizations l10n, {required bool onBar}) {
    final scheme = Theme.of(context).colorScheme;
    final decor = PageWickDecor.of(context);
    final plain = onBar ? decor.onBar : scheme.onSurface;
    // What's chosen, on the bar, is in the bar's metal like its main button.
    final (chosen, onChosen) = onBar
        ? (decor.barMark, decor.onBarMark)
        : (scheme.secondaryContainer, scheme.onSecondaryContainer);
    final ring = onBar ? decor.barMark : scheme.primary;
    final inks = [l10n.signInkBlack, l10n.signInkBlue];
    final pens = [l10n.signPenFine, l10n.signPenMedium, l10n.signPenBold];
    return [
      for (final (i, colour) in signatureInks.indexed)
        _Pick(
          label: inks[i],
          on: i == _ink,
          onTap: () => setState(() => _ink = i),
          child: Container(
            width: 34,
            height: 34,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: i == _ink ? ring : Colors.transparent,
                width: 2,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colour,
                shape: BoxShape.circle,
                border: Border.all(color: onBar ? plain : scheme.outline),
              ),
            ),
          ),
        ),
      const SizedBox(width: Tokens.space2),
      for (final (i, height) in const [2.0, 3.0, 5.0].indexed)
        _Pick(
          label: pens[i],
          on: i == _pen,
          onTap: () => setState(() => _pen = i),
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: i == _pen ? chosen : null,
              borderRadius: BorderRadius.circular(
                decor.floatingBars ? 18 : Tokens.space2,
              ),
            ),
            child: Container(
              width: 20,
              height: height,
              decoration: BoxDecoration(
                color: i == _pen ? onChosen : plain,
                borderRadius: BorderRadius.circular(Tokens.space1),
              ),
            ),
          ),
        ),
    ];
  }
}

/// One of a few small choices, 48 dp to touch.
class _Pick extends StatelessWidget {
  const _Pick({
    required this.label,
    required this.on,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool on;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      label: label,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: SizedBox.square(dimension: 48, child: Center(child: child)),
      ),
    ),
  );
}
