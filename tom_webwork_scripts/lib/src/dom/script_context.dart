import 'package:tom_webwork_core/tom_webwork_core.dart';

import 'content_views.dart';
import 'dom.dart';

/// D32 §4.2's `ScriptContext` — what one run's program is handed, built where
/// the program runs (the worker isolate), from the run's own DOM.
///
/// The interpreter binds its members as top-level identifiers: `document`,
/// `section`, `currentSheet` and `args` read them, `formula` is built over the
/// same document, and `stdout`/`stderr` are the run's sinks. The interpreter
/// is resident, so these are read per access from the run in flight and never
/// captured at registration.
///
/// The cancellation, the deadline and the sinks D32 §4.2 also lists are the
/// host's, on the other side of the port, because a synchronous interpreter
/// cannot observe them: the deadline is the owner's and a cancellation kills
/// the worker (D32 §6.1).
class WebworkScriptContext {
  WebworkScriptContext({
    required this.dom,
    required this.profile,
    required this.permissions,
    this.section,
    this.currentSheet,
    this.args = const [],
  });

  /// The run's DOM — the whole document, or the D35 proxy for an agent run.
  final WebworkDom dom;

  /// The injected document handle.
  WebworkDocumentHandle get document => dom.currentDocument;

  /// The invoking section, when there is one — the `script` section a user
  /// ran. Null for a program with no section behind it.
  final WebworkSectionHandle? section;

  /// The sheet a sheet-scoped run is bound to (D34's lowering), else null.
  final WebworkSheetContentView? currentSheet;

  /// The arguments the run was invoked with.
  final List<Object?> args;

  /// The run's role (D32 §4.3).
  final ScriptProfile profile;

  /// The permissions resolved for this run, once (D32 §4.3.2).
  final ScriptPermissions permissions;
}
