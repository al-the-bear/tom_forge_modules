import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeDimensions;

/// A separator a mouse or a finger drags: between two panels side by side
/// ([Axis.vertical] line, dragged sideways) or one above the other
/// ([Axis.horizontal] line, dragged up and down).
///
/// Its hit target is [ForgeDimensions.dividerHitTarget] wide around a
/// visible line of [ForgeDimensions.dividerVisual] / 2, so it is easy to
/// grab without taking room from the panels. [onDrag] gets each move's
/// delta along the drag axis; [onDragEnd] ends the gesture.
class TomAreaSeparator extends StatelessWidget {
  const TomAreaSeparator({
    super.key,
    required this.direction,
    required this.onDrag,
    this.onDragEnd,
  });

  /// The direction of the line: [Axis.vertical] between panels side by side.
  final Axis direction;

  final ValueChanged<double> onDrag;
  final VoidCallback? onDragEnd;

  @override
  Widget build(BuildContext context) {
    final vertical = direction == Axis.vertical;
    final line = Container(
      width: vertical ? 1 : null,
      height: vertical ? null : 1,
      color: Theme.of(context).dividerColor,
    );
    return MouseRegion(
      cursor: vertical
          ? SystemMouseCursors.resizeColumn
          : SystemMouseCursors.resizeRow,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: vertical
            ? (details) => onDrag(details.delta.dx)
            : null,
        onHorizontalDragEnd: vertical ? (_) => onDragEnd?.call() : null,
        onVerticalDragUpdate: vertical
            ? null
            : (details) => onDrag(details.delta.dy),
        onVerticalDragEnd: vertical ? null : (_) => onDragEnd?.call(),
        child: SizedBox(
          width: vertical ? ForgeDimensions.dividerHitTarget : null,
          height: vertical ? null : ForgeDimensions.dividerHitTarget,
          child: Center(child: line),
        ),
      ),
    );
  }
}
