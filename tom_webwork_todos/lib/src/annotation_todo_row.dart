/// The D11 §8 annotation panel's todo slot (D8 §1.3).
///
/// The panel cannot name this package (seam S26), so `tom_webwork_ui` declares
/// [TomAnnotationTodoBuilder] and this widget satisfies it with
/// `tom_todo_ui`'s [TomTodoCopyRow]. An annotated todo lives in the
/// collaboration container and has to be handed back for
/// `TomAnnotationStore.updateTodo` to write, so the row **reports a
/// copy** and never mutates what it was given — a row that mutated in place
/// would have applied the edit before the store learned of it, and the
/// store's dirty tracking would never fire. An emptied title is not a delete:
/// D11 §7.2 keeps deletion an explicit act, which the panel owns.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart' show WebworkSection;
import 'package:tom_webwork_ui/tom_webwork_ui.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';

import 'agent_offers.dart';
import 'todo_references.dart';

/// One D11 annotated todo, rendered as the D8 §4 row.
class WebworkAnnotationTodoRow extends StatelessWidget {
  const WebworkAnnotationTodoRow({super.key, required this.data});

  /// The slot contract declared by the shell.
  final TomAnnotationTodoContext data;

  @override
  Widget build(BuildContext context) => TomTodoCopyRow(
    item: data.todo,
    readOnly: data.readOnly,
    author: data.author,
    candidates: () => webworkTodoCandidates(switch (data.subject) {
      final WebworkSection section => section.document,
      _ => null,
    }),
    onChanged: data.onChanged,
    agentOffers: webworkTodoAgentOffers(context, switch (data.subject) {
      final WebworkSection section => section.document,
      _ => null,
    }),
  );
}
