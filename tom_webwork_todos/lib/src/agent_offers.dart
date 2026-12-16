/// The roles and guideline choices a todo's details editor offers (D8 §4,
/// 05a_woneb9): those of the workspace a document sits in, as the section
/// editor host answers them.
library;

import 'package:flutter/widgets.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';

/// Asks the host above [context], when the details editor opens, for the
/// offers of [document]'s workspace; answers null where there is no host or
/// no document, and the editor then offers nothing.
Future<TomTodoAgentOffers?> Function() webworkTodoAgentOffers(
  BuildContext context,
  WebworkDocument? document,
) => () async {
  if (document == null || !context.mounted) return null;
  final host = WebworkSectionEditorHost.maybeOf(context);
  return host?.todoAgentOffersFor(document);
};
