part of 'compress_screen.dart';

/// Compress PDF on Windows: a piece of a page now and smaller, as large as
/// the window lets it be, and beside it how small to make the PDF.
extension _Windows on _CompressScreenState {
  Widget _buildWindows(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (child, side, bottom) = switch ((_saved, _problem, _shrinker)) {
      (final saved?, _, final shrinker?) => _windowsDone(l10n, shrinker, saved),
      (_, final problem?, _) => _windowsNothing(l10n, problem),
      (_, _, final shrinker?) => _windowsChoices(l10n, shrinker),
      _ => (
        Center(child: SingleChildScrollView(child: _checking(l10n))),
        const <Widget>[],
        const <Widget>[],
      ),
    };
    return PopScope(
      canPop: _progress == null,
      child: WindowsTool(
        title: l10n.compressMenu,
        subtitle: l10n.extractSubtitle(
          p.basenameWithoutExtension(widget.document.displayName),
          _pageCount,
        ),
        side: side,
        bottom: bottom,
        child: child,
      ),
    );
  }

  (Widget, List<Widget>, List<Widget>) _windowsChoices(
    AppLocalizations l10n,
    PdfShrinker shrinker,
  ) {
    WindowsRadio<CompressChoice> choice(
      CompressChoice choice,
      ShrinkLevel level,
      String name,
      String note,
    ) {
      final helps = shrinker.helps(level);
      return WindowsRadio(
        choice,
        name,
        note: helps ? note : l10n.compressHardlySmaller,
        end: helps ? sizeLabel(shrinker.sizeAt(level)) : null,
        enabled: helps,
      );
    }

    final limit = _limit;
    final level = _levels(shrinker).first;
    return (
      _WindowsCompare(
        shrinker: shrinker,
        level: level,
        after: l10n.compressAbout(sizeLabel(shrinker.sizeAt(level))),
      ),
      [
        ToolHeading(l10n.compressHowSmall),
        WindowsRadios(
          choices: [
            choice(
              CompressChoice.sharp,
              sharpLevel,
              l10n.compressSharp,
              l10n.compressSharpNote,
            ),
            choice(
              CompressChoice.balanced,
              balancedLevel,
              l10n.compressBalanced,
              l10n.compressBalancedNote,
            ),
            choice(
              CompressChoice.small,
              smallLevel,
              l10n.compressSmall,
              l10n.compressSmallNote,
            ),
            WindowsRadio(
              CompressChoice.limit,
              l10n.compressLimit,
              note: limit == null
                  ? l10n.compressLimitNote
                  : l10n.compressLimitUnder(sizeLabel(limit)),
            ),
          ],
          chosen: _choice,
          onChosen: _progress != null
              ? null
              : (CompressChoice choice) => choice == CompressChoice.limit
                    ? unawaited(_chooseLimit(shrinker))
                    : _choose(choice),
        ),
      ],
      switch (_progress) {
        (final done, final total) => [
          ToolProgress(
            total == 0
                ? l10n.compressSaving
                : l10n.compressProgress(done, total),
            value: total == 0 ? null : done / total,
            onCancel: _cancelled ? null : _cancel,
          ),
        ],
        null => [
          ToolNote(_keeps(l10n)),
          FilledButton(
            onPressed: () => _save(shrinker),
            child: Text(l10n.compressSave),
          ),
        ],
      },
    );
  }

  (Widget, List<Widget>, List<Widget>) _windowsDone(
    AppLocalizations l10n,
    PdfShrinker shrinker,
    ({String path, int bytes}) saved,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return (
      _WindowsCompare(
        shrinker: shrinker,
        level: _levels(shrinker).first,
        after: l10n.compressCopySize(sizeLabel(saved.bytes)),
      ),
      [
        Row(
          spacing: 12,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
              ),
              child: Icon(
                WindowsIcons.check,
                size: 16,
                color: scheme.onPrimary,
              ),
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  l10n.compressSavedTitle,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        WindowsCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 2,
            children: [
              Text(
                p.basename(saved.path),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              ToolNote(l10n.compressCopyWhere(sizeLabel(saved.bytes))),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(_savedSubtitle(l10n, saved.bytes)),
      ],
      [
        FilledButton(
          onPressed: () => _open(saved.path),
          child: Text(l10n.compressOpen),
        ),
        OutlinedButton(
          onPressed: () => _share(saved.path),
          child: Text(l10n.compressShare),
        ),
      ],
    );
  }

  (Widget, List<Widget>, List<Widget>) _windowsNothing(
    AppLocalizations l10n,
    _Problem problem,
  ) {
    final theme = Theme.of(context);
    final (title, text) = _problemText(l10n, problem);
    return (
      Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              children: [
                PagePicture(
                  document: widget.document.pdf.document,
                  pageNumber: 1,
                  size: const Size(112, 144),
                ),
                const SizedBox(height: 24),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(fontSize: 20),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
                if (_canExtract(problem)) ...[
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _extract,
                    child: Text(l10n.compressExtract),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      const [],
      const [],
    );
  }
}

/// A piece of a page now and at [level], with the size of each over it.
class _WindowsCompare extends StatelessWidget {
  const _WindowsCompare({
    required this.shrinker,
    required this.level,
    required this.after,
  });

  final PdfShrinker shrinker;
  final ShrinkLevel level;
  final String after;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    Widget label(String text, Color colour, Color onColour) => Flexible(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colour,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: onColour, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
    final sizes = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      spacing: 8,
      children: [
        label(
          l10n.compressNow(sizeLabel(shrinker.bytesBefore)),
          const Color(0xFF2C2C30),
          Colors.white,
        ),
        label(after, scheme.primary, scheme.onPrimary),
      ],
    );
    final sample = shrinker.sample;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: sample == null
          ? Align(alignment: Alignment.topCenter, child: sizes)
          : Stack(
              fit: StackFit.expand,
              children: [
                CompareBox(sample: sample, level: level),
                Positioned(left: 12, right: 12, top: 12, child: sizes),
              ],
            ),
    );
  }
}
