import 'package:material_ui/material_ui.dart';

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
  const DrawSignatureScreen({super.key});

  @override
  State<DrawSignatureScreen> createState() => _DrawSignatureScreenState();
}

class _DrawSignatureScreenState extends State<DrawSignatureScreen> {
  var _kind = SignatureKind.signature;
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
    return PopScope(
      canPop: _blank,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: CloseButton(
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: Text(signing ? l10n.signDrawSignature : l10n.signDrawInitials),
          actions: [
            if (sideways)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: Tokens.space4),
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
        bottomNavigationBar: ToolBar(
          leading: sideways ? _tools(l10n, onBar: true) : null,
          leadingWidth: _toolsWidth,
          title: _blank
              ? l10n.signNothingDrawn
              : signing
              ? l10n.signSignatureReady
              : l10n.signInitialsReady,
          // Sideways there's no room for the switch, so say how it's set.
          detail: sideways && _keep ? l10n.signKept : l10n.signNext,
          actions: [
            ToolBarButton(label: l10n.signUse, onPressed: _blank ? null : _use),
          ],
        ),
      ),
    );
  }

  Widget _upright(AppLocalizations l10n, Widget pad) {
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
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
          const Divider(height: 1),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.signKeep),
            subtitle: Text(l10n.signKeepDetail),
            value: _keep,
            onChanged: (keep) => setState(() => _keep = keep),
          ),
          const SizedBox(height: Tokens.space2),
        ],
      ),
    );
  }

  Widget _kinds(AppLocalizations l10n) => SegmentedButton<SignatureKind>(
    showSelectedIcon: false,
    segments: [
      ButtonSegment(
        value: SignatureKind.signature,
        label: Text(l10n.signSignature),
      ),
      ButtonSegment(
        value: SignatureKind.initials,
        label: Text(l10n.signInitials),
      ),
    ],
    selected: {_kind},
    onSelectionChanged: (kind) => setState(() => _kind = kind.single),
  );

  /// Seven buttons and the gap between the inks and the pens.
  static const _toolsWidth = 7 * 48.0 + Tokens.space2;

  /// Ink, pen width, Undo and Clear.
  Widget _tools(AppLocalizations l10n, {required bool onBar}) {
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
    Widget button(
      IconData icon,
      String name,
      List<List<Offset>> Function() to,
    ) => IconButton(
      icon: Icon(icon),
      tooltip: name,
      style: IconButton.styleFrom(
        foregroundColor: onBar ? plain : scheme.primary,
        disabledForegroundColor: plain.withValues(alpha: 0.38),
      ),
      onPressed: _blank ? null : () => setState(() => _strokes = to()),
    );
    return Row(
      children: [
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
                borderRadius: BorderRadius.circular(Tokens.space2),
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
        if (!onBar) const Spacer(),
        button(
          Icons.undo,
          l10n.undo,
          () => _strokes.sublist(0, _strokes.length - 1),
        ),
        button(Icons.delete_outline, l10n.signClear, () => []),
      ],
    );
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
