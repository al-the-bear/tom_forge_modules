import 'package:material_ui/material_ui.dart';

import '../forge_dimensions.dart';
import '../forge_shell_theme.dart';
import 'forge_status_item.dart';

/// The status bar along the bottom of a Forge window or an application
/// beside it: [items] split into left, centre and right by their alignment,
/// higher priority first, with an inline [progressMessage] before the
/// centre items.
///
/// It rebuilds when an item's [ForgeStatusItem.visible] changes and when
/// [rebuild] notifies (e.g. the caller's list of items changed). Its height
/// is at least [ForgeDimensions.statusBarHeight] and grows with the text
/// scale. The colours are [ForgeShellTheme.statusBarBackground] and
/// [ForgeShellTheme.statusBarForeground], else the colour scheme's primary
/// and `onPrimary`. Items with a [ForgeStatusItem.flex] share the bar's width
/// and ellipsize; without any, the row is cut at the right edge.
class ForgeStatusBar extends StatelessWidget {
  const ForgeStatusBar({
    super.key,
    required this.items,
    this.rebuild,
    this.progressMessage,
  });

  final List<ForgeStatusItem> items;

  /// Notifies when [items] must be read again.
  final Listenable? rebuild;

  /// A progress message shown with a spinner; null: none.
  final String? progressMessage;

  @override
  Widget build(BuildContext context) {
    final visibility = [?rebuild, for (final item in items) ?item.visible];
    if (visibility.isEmpty) return _build(context);
    return ListenableBuilder(
      listenable: Listenable.merge(visibility),
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final shown = items.where((i) => i.isVisible).toList();
    List<ForgeStatusItem> at(StatusBarAlignment alignment) =>
        shown.where((i) => i.alignment == alignment).toList()
          ..sort((a, b) => b.priority.compareTo(a.priority));
    final left = at(StatusBarAlignment.left);
    final center = at(StatusBarAlignment.center);
    final right = at(StatusBarAlignment.right);

    final theme = Theme.of(context);
    final shellTheme = theme.extension<ForgeShellTheme>();
    final foreground =
        shellTheme?.statusBarForeground ?? theme.colorScheme.onPrimary;

    Widget item(ForgeStatusItem item) => _buildItem(context, item, foreground);

    return Container(
      // A floor, not a height: the bar is one line of text, and how tall
      // that is follows the user's text scale.
      constraints: const BoxConstraints(
        minHeight: ForgeDimensions.statusBarHeight,
      ),
      color: shellTheme?.statusBarBackground ?? theme.colorScheme.primary,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: shown.any((i) => i.isFlexible)
          ? _flexibleRow(left, center, right, item, foreground)
          : _clippedRow(left, center, right, item, foreground),
    );
  }

  /// Items as wide as their texts, which differ per host (a path, a label):
  /// when they are wider than the window the row is cut at its right edge
  /// instead of overflowing. At least the bar's width, the groups sit in
  /// their places: left, centre between them, right at the end.
  Widget _clippedRow(
    List<ForgeStatusItem> left,
    List<ForgeStatusItem> center,
    List<ForgeStatusItem> right,
    Widget Function(ForgeStatusItem) item,
    Color foreground,
  ) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: constraints.maxWidth),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _group([for (final i in left) item(i)]),
            _group([
              if (progressMessage != null)
                _buildProgressIndicator(context, foreground),
              for (final i in center) item(i),
            ]),
            _group([for (final i in right) item(i)]),
          ],
        ),
      ),
    ),
  );

  /// A bar with flexible items ([ForgeStatusItem.flex]): one row the width
  /// of the bar, each flexible item at most its share and ellipsized, the
  /// others as wide as their content; the left group starts at the left
  /// edge, the right group ends at the right edge, the centre sits between.
  Widget _flexibleRow(
    List<ForgeStatusItem> left,
    List<ForgeStatusItem> center,
    List<ForgeStatusItem> right,
    Widget Function(ForgeStatusItem) item,
    Color foreground,
  ) {
    Widget placed(ForgeStatusItem i) =>
        i.isFlexible ? Flexible(flex: i.flex!, child: item(i)) : item(i);
    final middle = [
      if (progressMessage != null)
        Builder(
          builder: (context) => _buildProgressIndicator(context, foreground),
        ),
      for (final i in center) placed(i),
    ];
    return Row(
      children: [
        for (final i in left) placed(i),
        if (middle.isNotEmpty || right.isNotEmpty) const Spacer(),
        ...middle,
        if (middle.isNotEmpty && right.isNotEmpty) const Spacer(),
        for (final i in right) placed(i),
      ],
    );
  }

  static Widget _group(List<Widget> children) =>
      Row(mainAxisSize: MainAxisSize.min, children: children);

  Widget _buildProgressIndicator(BuildContext context, Color color) {
    final theme = Theme.of(context);
    final mediaQuery = MediaQuery.maybeOf(context);
    final useStaticIndicator =
        (mediaQuery?.disableAnimations ?? false) ||
        (mediaQuery?.highContrast ?? false);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (useStaticIndicator)
            Icon(Icons.sync, size: 12, color: color)
          else
            SizedBox(
              width: 10,
              height: 10,
              child: CircularProgressIndicator(strokeWidth: 1.5, color: color),
            ),
          const SizedBox(width: 4),
          Text(
            progressMessage!,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontSize: 11,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildItem(
    BuildContext context,
    ForgeStatusItem item,
    Color foreground,
  ) {
    final theme = Theme.of(context);
    final color = item.color ?? foreground;
    final builder = item.builder;
    final text = ValueListenableBuilder<String>(
      valueListenable: item.text,
      builder: (context, text, _) => Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontSize: 11,
          fontWeight: item.emphasis ? FontWeight.bold : null,
        ),
      ),
    );

    return GestureDetector(
      onTap: item.onTap,
      behavior: HitTestBehavior.opaque,
      child: MouseRegion(
        cursor: item.onTap != null
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: Tooltip(
          message: item.tooltip ?? '',
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: builder != null
                ? builder(context, color)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (item.icon != null) ...[
                        Icon(item.icon, size: 12, color: color),
                        const SizedBox(width: 2),
                      ],
                      // A flexible item's text gets the width left after its
                      // icon and ellipsizes there.
                      if (item.isFlexible) Flexible(child: text) else text,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
