import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:tom_forge_core/tom_forge_core.dart' show StatusBarAlignment;

// Where a status item sits is data and lives in tom_forge_core; re-exported
// here so this library's users keep finding it where they did.
export 'package:tom_forge_core/tom_forge_core.dart' show StatusBarAlignment;

/// Builds a status item's content in place of its icon and text — a chip, a
/// countdown, a coloured indicator. [foreground] is the colour the bar draws
/// its text in.
typedef ForgeStatusItemBuilder = Widget Function(
  BuildContext context,
  Color foreground,
);

/// One item of a [ForgeStatusBar], free of any shell state: what it shows
/// ([text], [icon], or [builder]), where ([alignment], [priority]), whether
/// it is shown now ([visible]), and what a tap does.
class ForgeStatusItem {
  const ForgeStatusItem({
    required this.text,
    this.icon,
    this.alignment = StatusBarAlignment.left,
    this.priority = 0,
    this.onTap,
    this.tooltip,
    this.visible,
    this.color,
    this.emphasis = false,
    this.builder,
    this.flex,
  });

  /// The text shown, followed as it changes.
  final ValueListenable<String> text;

  /// An icon before the text.
  final IconData? icon;

  final StatusBarAlignment alignment;

  /// Higher first within its alignment.
  final int priority;

  final VoidCallback? onTap;
  final String? tooltip;

  /// Whether the item is shown; the bar rebuilds when it changes. Null:
  /// always shown.
  final ValueListenable<bool>? visible;

  /// The colour of the icon and text; null: the bar's foreground.
  final Color? color;

  /// Draws the text bold.
  final bool emphasis;

  /// Replaces the icon and text with a widget of its own.
  final ForgeStatusItemBuilder? builder;

  /// Makes the item flexible: it takes at most its share (by [flex]) of the
  /// bar's width and its text ellipsizes, where a text that differs per host
  /// (a path, a headline, a reason) must not push the rest off the bar. A
  /// [builder] item with a flex is given that bounded width. Null: as wide
  /// as its content, and a bar of such items is cut at its right edge.
  final int? flex;

  /// Whether the item shrinks to its share of the width ([flex]).
  bool get isFlexible => flex != null;

  /// Whether the item is shown now.
  bool get isVisible => visible?.value ?? true;
}
