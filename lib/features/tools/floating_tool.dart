import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/parts/large_app_bar.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';

/// The pieces of a page tool: Organise pages, Extract or split, Combine PDFs,
/// New PDF.

/// The top: ✕ and the tool's own buttons, with [ToolHeader] in the list
/// under it. On a short screen the title is here instead. [option] is a
/// button with the tool's settings. While pages are selected it says how
/// many, and ✕ lets go of them.
AppBar floatingToolTop(
  BuildContext context, {
  required String title,
  int selected = 0,
  VoidCallback? onStop,
  Widget? option,
  List<Widget> actions = const [],
}) {
  final l10n = AppLocalizations.of(context);
  final selecting = selected > 0;
  final words = selecting
      ? l10n.allPdfsSelectedCount(selected)
      : isShortScreen(context)
      ? title
      : null;
  return largeAppBar(
    context,
    leading: selecting
        ? IconButton(
            icon: const Icon(Icons.close),
            tooltip: l10n.allPdfsStopSelecting,
            onPressed: onStop,
          )
        : const CloseButton(),
    title: words == null
        ? null
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: Semantics(
              liveRegion: selecting,
              child: Text(words, style: largeTitleStyle(context, small: true)),
            ),
          ),
    actions: [
      if (option != null && !selecting)
        // Beside ✕, and on a short screen the title too.
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth:
                MediaQuery.sizeOf(context).width * (words == null ? 0.7 : 0.5),
          ),
          child: option,
        ),
      if (actions.isNotEmpty) ButtonPill(children: actions),
    ],
  );
}

/// Buttons that belong together, on one pill.
class ButtonPill extends StatelessWidget {
  const ButtonPill({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    shape: const StadiumBorder(),
    child: Row(mainAxisSize: MainAxisSize.min, children: children),
  );
}

/// The tool's name, large, and under it what it's working on. It scrolls
/// away with the pages.
class ToolHeader extends StatelessWidget {
  const ToolHeader({super.key, required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (!isShortScreen(context)) ...[
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Semantics(
            header: true,
            child: Text(title, style: largeTitleStyle(context)),
          ),
        ),
        const SizedBox(height: Tokens.space1),
      ],
      Text(
        subtitle,
        style: TextStyle(
          fontSize: 15,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );
}

/// The name the new PDF will have, to tap and change.
class ToolNameCard extends StatelessWidget {
  const ToolNameCard({super.key, required this.name, required this.onTap});

  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(28),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          hint: l10n.nameChange,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            title: Text(
              name,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              l10n.splitWhere,
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
            trailing: const Icon(Icons.edit_outlined),
            onTap: onTap,
          ),
        ),
      ),
    );
  }
}

/// Something to do with what's selected.
class BarAction {
  const BarAction({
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
}

/// [actions] as tools on a dock, all off with [offReason] when there is one.
List<DockTool> dockTools(List<BarAction> actions, {String? offReason}) => [
  for (final action in actions)
    DockTool(
      icon: Icon(action.icon),
      label: action.label,
      offReason: offReason ?? action.disabledReason,
      onPressed: action.onTap,
    ),
];

/// Room under a list for the dock floating over its end.
class SliverDockSpace extends StatelessWidget {
  const SliverDockSpace({super.key});

  @override
  Widget build(BuildContext context) =>
      SliverToBoxAdapter(child: SizedBox(height: dockInset(context)));
}
