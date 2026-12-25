import 'package:material_ui/material_ui.dart';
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

/// An optional part of a host (a menu bar, a status bar, a tool bar, a side
/// pane) drawn as its authorization [grade] says (the workspace guideline
/// `ui_authorization.md` section 3): not built for `none`; greyed out and
/// inert under the not-permitted tooltip for `disabled` and `read`; as it
/// is for `full`. Its subtree is below a `ForgeAuthGrade` of the grade, so
/// what it holds is never wider than it. The grade is narrowed by an owner
/// above ([ForgeAuthGrade.of]).
class ForgeGraded extends StatelessWidget {
  const ForgeGraded({super.key, required this.grade, required this.child});

  /// The part's own grade (`textScope.auth('<id>')`).
  final TomAuthState grade;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final grade = ForgeAuthGrade.narrow(context, this.grade);
    if (!grade.isVisible) return const SizedBox.shrink();
    if (grade.isInteractive) return child;
    return ForgeAuthGrade(
      grade: grade,
      child: Tooltip(
        message: forgeNotPermittedTooltip(),
        child: IgnorePointer(
          child: ExcludeFocus(child: Opacity(opacity: 0.5, child: child)),
        ),
      ),
    );
  }
}
