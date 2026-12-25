import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../library/library_tab_bar.dart';

/// A tool's name with a line under it (the PDF it works on, how many pages),
/// for an [AppBar] that is [height] tall.
class ToolTitle extends StatelessWidget {
  const ToolTitle({super.key, required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  /// Both lines, however large the text. An app bar never shows its title
  /// larger than 1.34 times, so the bar needn't grow past that.
  static double height(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.34);
    return (scaler.scale(28) + scaler.scale(16) + 16).clamp(
      64.0,
      double.infinity,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// The bar along the bottom of a tool, the frame of the desk blotter like
/// Home's tabs and the reader's bars.
class _BarFrame extends StatelessWidget {
  const _BarFrame({required this.child, this.aboveKeyboard = false});

  /// Every tool's bar is at least this tall, so it doesn't jump when the
  /// selection bar takes its place.
  static const minHeight = 72.0;

  final Widget child;
  final bool aboveKeyboard;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    // Padding, not ReadableWidth: its Center would fill the whole height.
    final bar = Material(
      color: decor.barBackground,
      shape: Border(top: decor.barEdge),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: minHeight),
          child: Padding(
            padding: readableInsets(
              context,
              const EdgeInsets.symmetric(
                horizontal: Tokens.space4,
                vertical: Tokens.space3,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
    if (!aboveKeyboard) return bar;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: bar,
    );
  }
}

/// A button in [ToolBar]. The main one is filled with the style's metal.
class ToolBarButton extends StatelessWidget {
  const ToolBarButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.main = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool main;

  static const _padding = 16.0;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    const size = Size(64, 48);
    const padding = EdgeInsets.symmetric(horizontal: _padding);
    final text = Text(label, textAlign: TextAlign.center);
    return main
        ? FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: size,
              padding: padding,
              backgroundColor: decor.barMark,
              foregroundColor: decor.onBarMark,
              disabledBackgroundColor: decor.barMark.withValues(alpha: 0.45),
              disabledForegroundColor: decor.onBarMark.withValues(alpha: 0.6),
            ),
            onPressed: onPressed,
            child: text,
          )
        : OutlinedButton(
            style:
                OutlinedButton.styleFrom(
                  minimumSize: size,
                  padding: padding,
                  foregroundColor: decor.onBar,
                  disabledForegroundColor: decor.onBar.withValues(alpha: 0.5),
                ).copyWith(
                  side: WidgetStateProperty.resolveWith(
                    (states) => BorderSide(
                      color: states.contains(WidgetState.disabled)
                          ? decor.onBar.withValues(alpha: 0.4)
                          : decor.onBar,
                    ),
                  ),
                ),
            onPressed: onPressed,
            child: text,
          );
  }

  /// How wide it is on one line.
  double widthIn(BuildContext context) {
    final width =
        _widthOf(context, label, Theme.of(context).textTheme.labelLarge) +
        2 * _padding;
    return width < 64 ? 64 : width;
  }
}

/// What a tool will do ([title], and [detail] under it) beside the buttons
/// that do it. With [onEditTitle] the title is a name to tap and change.
/// The buttons go underneath when the words wouldn't have room beside them
/// (a narrow phone, large text).
class ToolBar extends StatelessWidget {
  const ToolBar({
    super.key,
    required this.title,
    required this.detail,
    required this.actions,
    this.leading,
    this.leadingWidth = 0,
    this.onEditTitle,
    this.aboveKeyboard = false,
  });

  final String title;
  final String detail;

  /// Before the words: a small picture, or a few buttons of the tool's own.
  /// It's [leadingWidth] wide.
  final Widget? leading;
  final double leadingWidth;
  final List<ToolBarButton> actions;
  final VoidCallback? onEditTitle;

  /// Stay above the keyboard while typing in the screen itself.
  final bool aboveKeyboard;

  /// The least room the words need beside the buttons, at the usual text size.
  static const _wordsWidth = 128.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final decor = PageWickDecor.of(context);
    final titleText = Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleSmall?.copyWith(
        fontSize: 15,
        color: decor.onBar,
      ),
    );
    Widget words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (onEditTitle == null)
          titleText
        else
          Row(
            children: [
              Flexible(child: titleText),
              const SizedBox(width: 6),
              Icon(Icons.edit_outlined, size: 18, color: decor.onBar),
            ],
          ),
        Text(
          detail,
          style: theme.textTheme.bodySmall?.copyWith(color: decor.onBar),
        ),
      ],
    );
    if (onEditTitle case final edit?) {
      words = MergeSemantics(
        child: Semantics(
          button: true,
          hint: l10n.nameChange,
          child: InkWell(
            onTap: edit,
            borderRadius: BorderRadius.circular(Tokens.space2),
            overlayColor: WidgetStatePropertyAll(
              decor.onBar.withValues(alpha: 0.08),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                heightFactor: 1,
                child: words,
              ),
            ),
          ),
        ),
      );
    } else {
      // TalkBack says what changed: "5 pages, in Documents/PageWick".
      words = MergeSemantics(child: Semantics(liveRegion: true, child: words));
    }
    var lead = 0.0;
    if (leading case final first?) {
      lead = leadingWidth + Tokens.space3;
      words = Row(
        children: [
          SizedBox(width: leadingWidth, child: first),
          const SizedBox(width: Tokens.space3),
          Expanded(child: words),
        ],
      );
    }
    return _BarFrame(
      aboveKeyboard: aboveKeyboard,
      child: LayoutBuilder(
        builder: (context, box) {
          final buttons = actions.fold(
            0.0,
            (sum, action) => sum + action.widthIn(context) + Tokens.space2,
          );
          // By how much this text grows: Android enlarges big sizes less.
          final growth = MediaQuery.textScalerOf(context).scale(14) / 14;
          if (box.maxWidth - buttons - lead >= _wordsWidth * growth) {
            return Row(
              children: [
                Expanded(child: words),
                for (final action in actions) ...[
                  const SizedBox(width: Tokens.space2),
                  action,
                ],
              ],
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              words,
              const SizedBox(height: Tokens.space2),
              Row(
                children: [
                  for (final (i, action) in actions.indexed) ...[
                    if (i > 0) const SizedBox(width: Tokens.space2),
                    Expanded(child: action),
                  ],
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Takes [ToolBar]'s place while a tool is saving. [value] is how much is
/// done, 0-1; null when that isn't known.
class ToolBarProgress extends StatelessWidget {
  const ToolBarProgress({
    super.key,
    required this.label,
    this.value,
    this.onCancel,
    this.canCancel = false,
  });

  final String label;
  final double? value;

  /// Shows Cancel; null [onCancel] then means it was tapped already.
  final bool canCancel;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    final cancel = canCancel
        ? ToolBarButton(
            label: AppLocalizations.of(context).cancel,
            onPressed: onCancel,
            main: false,
          )
        : null;
    if (decor.floatingBars) {
      return DockProgress(label, value: value, cancel: cancel);
    }
    return _BarFrame(
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontSize: 15, color: decor.onBar),
                ),
                const SizedBox(height: Tokens.space2),
                // The words above say the same, and better.
                ExcludeSemantics(
                  child: LinearProgressIndicator(
                    value: value,
                    color: decor.barMark,
                    backgroundColor: decor.onBar.withValues(alpha: 0.25),
                  ),
                ),
              ],
            ),
          ),
          if (cancel != null) ...[const SizedBox(width: Tokens.space3), cancel],
        ],
      ),
    );
  }
}

/// The bar while selecting: Stop selecting, how many are selected, then
/// what can be done with them. All PDFs and Folders show it in their tabs'
/// place, the tools in [ToolBar]'s ([tall]). The actions go on a line of
/// their own when the count wouldn't have room beside them (large text).
class SelectionActionsBar extends StatelessWidget {
  const SelectionActionsBar({
    super.key,
    required this.count,
    required this.onStop,
    required this.actions,
    this.tall = false,
  });

  final int count;
  final VoidCallback onStop;
  final List<BarAction> actions;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final words = l10n.allPdfsSelectedCount(count);
    final style = Theme.of(context).textTheme.titleMedium
        ?.copyWith(color: decor.onBar);
    final stop = IconButton(
      icon: Icon(Icons.close, color: decor.onBar),
      tooltip: l10n.allPdfsStopSelecting,
      onPressed: onStop,
    );
    final selected = Expanded(
      child: Semantics(
        liveRegion: true,
        child: Text(
          words,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
    );
    const edge = SizedBox(width: Tokens.space1);
    final height = LibraryTabBar.barHeight(context);
    return Material(
      color: decor.barBackground,
      shape: Border(top: decor.barEdge),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: tall ? readableInsets(context) : EdgeInsets.zero,
          child: LayoutBuilder(
            builder: (context, box) {
              final needed = actions.fold(
                2 * Tokens.space1 + 48 + _widthOf(context, words, style),
                (sum, action) => sum + action.widthIn(context),
              );
              if (needed <= box.maxWidth) {
                return SizedBox(
                  height: tall && height < _BarFrame.minHeight
                      ? _BarFrame.minHeight
                      : height,
                  child: Row(
                    children: [edge, stop, selected, ...actions, edge],
                  ),
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(children: [edge, stop, selected, edge]),
                  SizedBox(
                    height: height,
                    child: Row(
                      children: [
                        // Wider for longer names, so none is cut short.
                        for (final action in actions)
                          Expanded(
                            flex: action._labelWidth(context).round(),
                            child: action,
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// How wide [text] is on one line, at the phone's text size.
double _widthOf(BuildContext context, String text, TextStyle? style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width.ceilToDouble();
}

/// An action in [SelectionActionsBar]: an icon over its name, like the tabs.
class BarAction extends StatelessWidget {
  const BarAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.disabledReason,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Why it can't be used yet; null when it can.
  final String? disabledReason;

  static const _minWidth = 56.0;

  /// How wide it is beside the count: its whole name, at any text size.
  double widthIn(BuildContext context) =>
      math.max(_minWidth, _labelWidth(context));

  double _labelWidth(BuildContext context) =>
      _widthOf(context, label, LibraryTabBar.labelStyle(context)) +
      2 * Tokens.space2;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    final enabled = disabledReason == null;
    final colour = enabled ? decor.onBar : decor.onBar.withValues(alpha: 0.5);
    final style = LibraryTabBar.labelStyle(context).copyWith(color: colour);
    Widget action = Semantics(
      button: true,
      enabled: enabled,
      excludeSemantics: true,
      label: label,
      hint: disabledReason,
      onTap: enabled ? onTap : null,
      child: InkWell(
        onTap: enabled ? onTap : null,
        overlayColor: WidgetStatePropertyAll(
          decor.onBar.withValues(alpha: 0.08),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: _minWidth),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Tokens.space2),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 24, color: colour),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!enabled) {
      action = Tooltip(
        message: disabledReason,
        triggerMode: TooltipTriggerMode.tap,
        child: action,
      );
    }
    return action;
  }
}
