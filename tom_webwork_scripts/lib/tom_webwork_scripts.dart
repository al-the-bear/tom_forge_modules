/// W4, the Webwork module for scripting and agent tools over documents: the
/// script DOM (D32 §2: `WebworkDom`, the document and section handles, the
/// typed content views, the command stream that carries a run's writes to the
/// owner, the splice that puts extracted script sections back in place) and
/// the D35 agent document tools (the closed registry of ten tools, the
/// scope-bound proxy, the invocation record, the audit trail).
///
/// This default entry point is **interpreter-free**: it reaches no
/// interpreter package, so the shell may name it (`tool/package_seams.dart`
/// holds that). The D4rt host, its worker, the bridges and the formula
/// backend are behind `package:tom_webwork_scripts/d4rt.dart`, which only a
/// composition root imports.
///
/// The Webwork modules: W1 `tom_webwork_core` (the document model), W2
/// `tom_webwork_export` (search index, table of contents, serialize and its
/// emitters), W3 `tom_webwork_structure` (structural operations), W4 this
/// package, W5 `tom_webwork_documents` (the section frame and editors).
///
/// License: BSD-3-Clause.
library;

export 'src/agents/agent_audit.dart';
export 'src/agents/agent_invocation.dart';
export 'src/agents/agent_scope.dart';
export 'src/agents/agent_tool.dart';
export 'src/agents/agent_tool_set.dart';
export 'src/dom/content_views.dart';
export 'src/dom/dom.dart';
export 'src/dom/dom_command.dart';
export 'src/dom/script_context.dart';
export 'src/dom/script_splice.dart';
export 'src/texts/installed_text.dart';
export 'src/texts/scripts_text.dart';
