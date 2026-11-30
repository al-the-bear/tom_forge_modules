import 'package:flutter/material.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

/// [child] with the not-permitted tooltip around it
/// ([forgeNotPermittedTooltip]) while [notPermitted]: an action or element
/// the user sees but may not use (`ForgeActionState.notPermitted`, a grade
/// of `disabled` or `read`); [child] itself otherwise. The element draws
/// itself greyed out; this says why.
class ForgeNotPermitted extends StatelessWidget {
  const ForgeNotPermitted({
    super.key,
    required this.notPermitted,
    required this.child,
  });

  /// The tooltip for an element of [grade].
  ForgeNotPermitted.grade({
    super.key,
    required TomAuthState grade,
    required this.child,
  }) : notPermitted = grade.isVisible && !grade.isInteractive;

  /// Whether the tooltip is shown.
  final bool notPermitted;

  final Widget child;

  @override
  Widget build(BuildContext context) => notPermitted
      ? Tooltip(message: forgeNotPermittedTooltip(), child: child)
      : child;
}
