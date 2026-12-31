part of 'crop_screen.dart';

/// Crop photo on Windows: the photo with its frame, and beside it how much
/// each edge cuts off, to type.
extension _Windows on _CropScreenState {
  Widget _buildWindows(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final ready = _image != null;
    return WindowsTool(
      title: l10n.cropTitle,
      subtitle: l10n.cropPhotoOf(widget.number, widget.total),
      side: [
        ToolHeading(l10n.cropCutOff),
        for (final edge in _Edge.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _EdgeBox(
              name: _CropScreenState._edgeName(l10n, edge),
              percent: (_CropScreenState._cut(edge, _crop) * 100).round(),
              onChanged: !ready
                  ? null
                  : (percent) => _set(
                      _cutBy(
                        edge,
                        percent / 100 - _CropScreenState._cut(edge, _crop),
                      ),
                    ),
            ),
          ),
        ToolNote(l10n.cropHintWindows),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton(
            onPressed: _crop == PhotoPage.fullCrop
                ? null
                : () => _set(PhotoPage.fullCrop),
            child: Text(l10n.cropReset),
          ),
        ),
      ],
      bottom: [
        FilledButton(
          onPressed: ready ? _done : null,
          child: Text(l10n.selectionDone),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Material(
          color: scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(6),
          clipBehavior: Clip.antiAlias,
          child: _photoArea(l10n),
        ),
      ),
    );
  }
}

/// How much one edge cuts off, in percent.
class _EdgeBox extends StatefulWidget {
  const _EdgeBox({
    required this.name,
    required this.percent,
    required this.onChanged,
  });

  final String name;
  final int percent;

  /// Null until the photo is there.
  final ValueChanged<int>? onChanged;

  @override
  State<_EdgeBox> createState() => _EdgeBoxState();
}

class _EdgeBoxState extends State<_EdgeBox> {
  late final _text = TextEditingController(text: '${widget.percent}');

  @override
  void didUpdateWidget(_EdgeBox old) {
    super.didUpdateWidget(old);
    _follow();
  }

  /// Shows what the frame has become, unless that's what is typed.
  void _follow() {
    if (int.tryParse(_text.text) != widget.percent) {
      _text.text = '${widget.percent}';
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onChanged = widget.onChanged;
    final percent = widget.percent;
    return Row(
      spacing: 12,
      children: [
        // The box says it too.
        Expanded(child: ExcludeSemantics(child: Text(widget.name))),
        SizedBox(
          width: 132,
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            // Emptied and left: what it was.
            onFocusChange: (on) => on ? null : _follow(),
            child: ToolNumberBox(
              label: widget.name,
              controller: _text,
              unit: '%',
              onChanged: (typed) {
                if (int.tryParse(typed) case final typed?) {
                  onChanged?.call(typed);
                }
              },
              onLess: onChanged == null || percent == 0
                  ? null
                  : () => onChanged(percent - 1),
              onMore: onChanged == null ? null : () => onChanged(percent + 1),
            ),
          ),
        ),
      ],
    );
  }
}
