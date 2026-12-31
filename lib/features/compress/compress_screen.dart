import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/own_screen.dart';
import '../../app/parts/floating_dock.dart';
import '../../app/parts/grouped_row.dart';
import '../../app/parts/pop.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/parts/windows_parts.dart';
import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../app/windows_icons.dart';
import '../../core/pdf/pdf_service.dart';
import '../../core/platform/on_windows.dart';
import '../../core/saving/document_saver.dart';
import '../../core/saving/page_map.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../outline/page_picture.dart';
import '../reader/page_export.dart' show sharePdf;
import '../tools/floating_tool.dart';
import '../tools/windows_tool.dart';
import 'compare_box.dart';
import 'compress_sizes.dart';
import 'limit_sheet.dart';

part 'compress_windows.dart';

/// What to do after [CompressScreen] closes.
sealed class CompressResult {
  const CompressResult();
}

/// Open the smaller copy.
class CompressOpenCopy extends CompressResult {
  const CompressOpenCopy(this.path);

  final String path;
}

/// Take out some pages instead.
class CompressExtractPages extends CompressResult {
  const CompressExtractPages();
}

/// Every image was made as small as it may be, and the PDF is still over
/// the limit.
class _StillTooLarge implements Exception {
  const _StillTooLarge();
}

/// Saves a smaller copy of [document], by making the images in it smaller.
class CompressScreen extends ConsumerStatefulWidget {
  const CompressScreen({super.key, required this.document});

  final OpenedDocument document;

  @override
  ConsumerState<CompressScreen> createState() => _CompressScreenState();
}

class _CompressScreenState extends ConsumerState<CompressScreen> {
  /// Null until the sizes are known, and if it can't be read ([_problem]).
  PdfShrinker? _shrinker;
  _Problem? _problem;

  CompressChoice _choice = CompressChoice.balanced;

  /// For [CompressChoice.limit], in bytes.
  int? _limit;

  /// While saving: how many images are done, of how many.
  (int, int)? _progress;
  bool _cancelled = false;

  /// The copy, once saved, and how large it is.
  ({String path, int bytes})? _saved;

  int get _pageCount => widget.document.pdf.pageCount;

  @override
  void initState() {
    super.initState();
    _measure();
  }

  @override
  void dispose() {
    if (_shrinker case final shrinker?) unawaited(shrinker.dispose());
    super.dispose();
  }

  Future<void> _measure() async {
    final logger = ref.read(loggerProvider);
    final folder = ref.read(documentSaverProvider).workDir;
    final pdf = ref.read(pdfServiceProvider);
    PdfShrinker? shrinker;
    _Problem? problem;
    try {
      await folder.create(recursive: true);
      shrinker = await pdf.openShrinker(
        widget.document.path,
        workPath: p.join(
          folder.path,
          'compress-${DateTime.now().microsecondsSinceEpoch}',
        ),
        password: widget.document.password,
      );
      if (mounted) await shrinker.measure(compressLevels);
      if (!shrinker.helps(smallLevel)) problem = _Problem.alreadySmall;
    } on ChangingNotAllowed {
      problem = _Problem.forbidden;
    } catch (e, stack) {
      logger.error(e, stack, context: 'compress');
      problem = _Problem.failed;
    }
    if (!mounted || problem != null) {
      await shrinker?.dispose();
      shrinker = null;
    }
    if (!mounted) return;
    setState(() {
      _shrinker = shrinker;
      _problem = problem;
      if (shrinker != null && !shrinker.helps(balancedLevel)) {
        _choice = CompressChoice.small;
      }
    });
  }

  /// What to try, one after the other until it's small enough.
  List<ShrinkLevel> _levels(PdfShrinker shrinker) => switch (_choice) {
    CompressChoice.sharp => const [sharpLevel],
    CompressChoice.balanced => const [balancedLevel],
    CompressChoice.small => const [smallLevel],
    CompressChoice.limit => shrinker.levelsUnder(_limit!),
  };

  void _choose(CompressChoice choice) => setState(() => _choice = choice);

  Future<void> _chooseLimit(PdfShrinker shrinker) async {
    final limit = await showLimitSheet(
      context,
      shrinker: shrinker,
      chosen: _limit,
    );
    if (limit == null || !mounted) return;
    setState(() {
      _choice = CompressChoice.limit;
      _limit = limit;
    });
  }

  Future<void> _save(PdfShrinker shrinker) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final saver = ref.read(documentSaverProvider);
    final logger = ref.read(loggerProvider);
    final document = widget.document;
    final levels = _levels(shrinker);
    final limit = _choice == CompressChoice.limit ? _limit : null;
    setState(() {
      _progress = (0, 0);
      _cancelled = false;
    });
    var bytes = 0;
    String? failure;
    try {
      final saved = await saver.saveCopy(
        name: smallerCopyName(document.displayName),
        oldHash: document.hash,
        pages: PageMap.identity(_pageCount),
        // The copy has no password, so none is needed to check it.
        write: (path) async {
          for (final level in levels) {
            if (_cancelled) throw const ShrinkCancelled();
            bytes = await shrinker.write(
              path,
              level,
              onProgress: (done, total) {
                if (mounted) setState(() => _progress = (done, total));
              },
            );
            if (limit == null || bytes <= limit) return;
          }
          throw const _StillTooLarge();
        },
      );
      if (mounted) setState(() => _saved = (path: saved.path, bytes: bytes));
    } catch (e, stack) {
      // The saver wraps what the writer throws.
      switch (e is SaveFailed ? e.detail : e) {
        case ShrinkCancelled():
          break;
        case _StillTooLarge():
          failure = l10n.compressStillTooLarge(sizeLabel(limit!));
        default:
          logger.error(e, stack, context: 'compress: save');
          failure = e is SaveFailed && e.failure == SaveFailure.noSpace
              ? l10n.saveFailedNoSpace
              : l10n.compressFailed;
      }
    }
    if (failure != null) {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
    }
    if (mounted) setState(() => _progress = null);
  }

  void _cancel() {
    setState(() => _cancelled = true);
    _shrinker?.cancel();
  }

  Future<void> _share(String path) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final logger = ref.read(loggerProvider);
    try {
      await sharePdf(path: path, displayName: p.basename(path));
    } on Object catch (e, stack) {
      logger.error(e, stack, context: 'compress: share');
      messenger.showSnackBar(SnackBar(content: Text(l10n.shareFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (onWindows) return _buildWindows(context);
    final l10n = AppLocalizations.of(context);
    final saved = _saved;
    final title = saved == null ? l10n.compressMenu : l10n.compressSavedTitle;
    final (body, buttons) = switch ((saved, _problem, _shrinker)) {
      (final saved?, _, _) => _done(l10n, saved),
      (_, final problem?, _) => _nothing(l10n, problem),
      (_, _, final shrinker?) => _choices(l10n, shrinker),
      _ => ([_checking(l10n)], const <Widget>[]),
    };
    return PopScope(
      canPop: _progress == null,
      child: Scaffold(
        extendBody: true,
        appBar: floatingToolTop(context, title: title),
        body: AbsorbPointer(
          absorbing: _progress != null,
          child: CustomScrollView(
            // Starts at the top again once it's saved.
            key: ValueKey(saved == null),
            slivers: [
              SliverPadding(
                padding: readableInsets(
                  context,
                  const EdgeInsets.fromLTRB(
                    Tokens.space4,
                    Tokens.space2,
                    Tokens.space4,
                    Tokens.space4,
                  ),
                ),
                sliver: SliverList.list(
                  children: [
                    ToolHeader(
                      title: title,
                      subtitle: saved == null
                          ? l10n.extractSubtitle(
                              widget.document.displayName,
                              _pageCount,
                            )
                          : _savedSubtitle(l10n, saved.bytes),
                    ),
                    const SizedBox(height: Tokens.space4),
                    ...body,
                  ],
                ),
              ),
              const SliverDockSpace(),
            ],
          ),
        ),
        bottomNavigationBar: switch (_progress) {
          (final done, final total) => DockProgress(
            total == 0
                ? l10n.compressSaving
                : l10n.compressProgress(done, total),
            value: total == 0 ? null : done / total,
            canCancel: true,
            onCancel: _cancelled ? null : _cancel,
          ),
          null when buttons.isEmpty => null,
          null => SafeArea(
            top: false,
            minimum: readableInsets(
              context,
              const EdgeInsets.all(Tokens.space4),
            ),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: Tokens.space2,
              runSpacing: Tokens.space2,
              children: buttons,
            ),
          ),
        },
      ),
    );
  }

  String _savedSubtitle(AppLocalizations l10n, int bytes) {
    final before = _shrinker!.bytesBefore;
    return l10n.compressSavedSubtitle(
      sizeLabel(before),
      ((before - bytes) * 100 / before).floor(),
    );
  }

  Widget _checking(AppLocalizations l10n) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 64),
    child: Column(
      spacing: Tokens.space4,
      children: [
        const CircularProgressIndicator(),
        Text(l10n.compressChecking, textAlign: TextAlign.center),
      ],
    ),
  );

  (List<Widget>, List<Widget>) _choices(
    AppLocalizations l10n,
    PdfShrinker shrinker,
  ) {
    final level = _levels(shrinker).first;
    final limit = _limit;
    _ChoiceRow row(
      CompressChoice choice,
      ShrinkLevel level,
      String name,
      String note,
    ) {
      final helps = shrinker.helps(level);
      return _ChoiceRow(
        index: choice.index,
        name: name,
        note: helps ? note : l10n.compressHardlySmaller,
        size: helps ? sizeLabel(shrinker.sizeAt(level)) : null,
        chosen: _choice == choice,
        onTap: helps ? () => _choose(choice) : null,
      );
    }

    return (
      [
        _Compare(shrinker: shrinker, level: level),
        const SizedBox(height: Tokens.space4),
        row(
          CompressChoice.sharp,
          sharpLevel,
          l10n.compressSharp,
          l10n.compressSharpNote,
        ),
        row(
          CompressChoice.balanced,
          balancedLevel,
          l10n.compressBalanced,
          l10n.compressBalancedNote,
        ),
        row(
          CompressChoice.small,
          smallLevel,
          l10n.compressSmall,
          l10n.compressSmallNote,
        ),
        _ChoiceRow(
          index: CompressChoice.limit.index,
          name: l10n.compressLimit,
          note: limit == null
              ? l10n.compressLimitNote
              : l10n.compressLimitUnder(sizeLabel(limit)),
          chosen: _choice == CompressChoice.limit,
          opensMore: true,
          onTap: () => _chooseLimit(shrinker),
        ),
        const SizedBox(height: Tokens.space3),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            _keeps(l10n),
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
      [
        MainButton(
          icon: Icons.compress,
          label: l10n.compressSave,
          name: MainButtonName.beside,
          onPressed: () => _save(shrinker),
        ),
      ],
    );
  }

  String _keeps(AppLocalizations l10n) => widget.document.pdf.isEncrypted
      ? '${l10n.compressKeeps} ${l10n.compressNoPassword}'
      : l10n.compressKeeps;

  /// Fewer pages is the other way to a smaller PDF.
  bool _canExtract(_Problem problem) =>
      problem == _Problem.alreadySmall && _pageCount > 1;

  void _extract() =>
      ModalRoute.of(context)!.close(const CompressExtractPages());

  void _open(String path) =>
      ModalRoute.of(context)!.close(CompressOpenCopy(path));

  /// What [problem] is, and what to do about it.
  (String, String) _problemText(AppLocalizations l10n, _Problem problem) =>
      switch (problem) {
        _Problem.alreadySmall => (
          l10n.compressNoneTitle,
          _canExtract(problem)
              ? '${l10n.compressNoneBody} ${l10n.compressNoneExtract}'
              : l10n.compressNoneBody,
        ),
        _Problem.forbidden => (
          l10n.compressForbiddenTitle,
          l10n.compressForbiddenBody,
        ),
        _Problem.failed => (l10n.compressFailedTitle, l10n.compressFailedBody),
      };

  (List<Widget>, List<Widget>) _nothing(
    AppLocalizations l10n,
    _Problem problem,
  ) {
    final theme = Theme.of(context);
    final (title, text) = _problemText(l10n, problem);
    return (
      [
        const SizedBox(height: Tokens.space6),
        Center(
          child: Container(
            width: 216,
            height: 216,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: theme.colorScheme.primaryContainer,
              shape: MaterialShapeBorder(shape: MaterialShapes.clover4Leaf),
            ),
            child: Transform.rotate(
              angle: -0.07,
              child: PagePicture(
                document: widget.document.pdf.document,
                pageNumber: 1,
                size: const Size(112, 144),
              ),
            ),
          ),
        ),
        const SizedBox(height: Tokens.space6),
        Semantics(
          liveRegion: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: Tokens.space2),
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
      [
        if (_canExtract(problem))
          MainButton(
            icon: Icons.call_split,
            label: l10n.compressExtract,
            name: MainButtonName.beside,
            onPressed: _extract,
          ),
      ],
    );
  }

  (List<Widget>, List<Widget>) _done(
    AppLocalizations l10n,
    ({String path, int bytes}) saved,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final decor = PageWickDecor.of(context);
    return (
      [
        Container(
          height: 280,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(44),
          ),
          child: Center(
            child: SizedBox(
              width: 300,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Transform.rotate(
                    angle: -0.09,
                    child: PagePicture(
                      document: widget.document.pdf.document,
                      pageNumber: 1,
                      size: const Size(176, 230),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    child: Container(
                      width: 148,
                      height: 148,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(Tokens.space4),
                      decoration: ShapeDecoration(
                        color: decor.barMark,
                        shape: cookieShape(),
                      ),
                      child: FittedBox(
                        child: Text(
                          sizeLabel(saved.bytes),
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                            color: decor.onBarMark,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: Tokens.space3),
        GroupedRow(
          index: 0,
          count: 1,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            title: Text(
              p.basename(saved.path),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(l10n.splitWhere),
          ),
        ),
      ],
      [
        MainButton(
          icon: Icons.menu_book_outlined,
          label: l10n.compressOpen,
          name: MainButtonName.beside,
          round: true,
          quiet: true,
          onPressed: () => _open(saved.path),
        ),
        MainButton(
          icon: Icons.share_outlined,
          label: l10n.compressShare,
          name: MainButtonName.beside,
          onPressed: () => _share(saved.path),
        ),
      ],
    );
  }
}

/// Why there's nothing to choose from.
enum _Problem { alreadySmall, forbidden, failed }

/// The sizes now and at [level], over a piece of a page to compare them on.
class _Compare extends StatelessWidget {
  const _Compare({required this.shrinker, required this.level});

  final PdfShrinker shrinker;
  final ShrinkLevel level;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    Widget pill(String text, Color colour, Color onColour) => Flexible(
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: colour,
          shape: const StadiumBorder(),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              text,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: onColour,
              ),
            ),
          ),
        ),
      ),
    );
    final sizes = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      spacing: Tokens.space2,
      children: [
        pill(
          l10n.compressNow(sizeLabel(shrinker.bytesBefore)),
          decor.barBackground,
          decor.onBar,
        ),
        pill(
          l10n.compressAbout(sizeLabel(shrinker.sizeAt(level))),
          decor.barMark,
          decor.onBarMark,
        ),
      ],
    );
    final sample = shrinker.sample;
    if (sample == null) return sizes;
    return SizedBox(
      height: 190,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CompareBox(sample: sample, level: level),
          Positioned(left: 10, right: 10, top: 10, child: sizes),
        ],
      ),
    );
  }
}

/// One way to make it smaller; the chosen one stands out from the group.
class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.index,
    required this.name,
    required this.note,
    required this.chosen,
    required this.onTap,
    this.size,
    this.opensMore = false,
  });

  final int index;
  final String name;
  final String note;

  /// About how large the PDF will be.
  final String? size;
  final bool chosen;

  /// Whether a tap asks for more first.
  final bool opensMore;

  /// Null when it isn't worth choosing.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onTap != null;
    final colour = chosen
        ? scheme.onPrimaryContainer
        : scheme.onSurface.withValues(alpha: enabled ? 1 : 0.6);
    return GroupedRow(
      index: index,
      count: CompressChoice.values.length,
      colour: chosen ? scheme.primaryContainer : null,
      child: MergeSemantics(
        child: Semantics(
          inMutuallyExclusiveGroup: true,
          checked: chosen,
          child: ListTile(
            enabled: enabled,
            minTileHeight: 70,
            contentPadding: const EdgeInsetsDirectional.only(
              start: 14,
              end: 18,
            ),
            leading: Pop(
              on: chosen,
              child: chosen
                  ? const ShapeBadge(
                      icon: Icons.check,
                      shape: BadgeShape.bright,
                      size: 40,
                    )
                  : SizedBox.square(
                      dimension: 40,
                      child: Icon(
                        opensMore ? Icons.tune : Icons.circle_outlined,
                      ),
                    ),
            ),
            title: Text(
              name,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: colour,
              ),
            ),
            subtitle: Text(
              note,
              style: chosen ? TextStyle(color: colour) : null,
            ),
            trailing: switch (size) {
              final size? => Text(
                size,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: colour,
                ),
              ),
              null when opensMore => Icon(Icons.chevron_right, color: colour),
              null => null,
            },
            onTap: onTap,
          ),
        ),
      ),
    );
  }
}
