import 'package:tom_basics/diagnostics.dart';

import 'package:tom_forge_core/tom_forge_core.dart'
    show
        DiagnosticCategory,
        ForgeDiagnostic,
        ForgeDiagnosticCollection,
        ForgeSeverity,
        ForgeTextRange;
import 'package:tom_webwork_core/tom_webwork_core.dart'
    show ForgeText, WebworkProblems;
import 'package:tom_webwork_ui/tom_webwork_ui.dart'
    show WebworkProblemDiagnostics, webworkProblemOwnerUri;

/// D12 §6: Webwork's D3 §7 diagnostics, surfaced in Forge's Problems panel.
///
/// A binding of the existing port, not a mechanism: the module hands this to
/// every document state it creates, exactly as a standalone root hands its
/// rolling file. Errors and warnings reach the panel; info and debug are the
/// log's business and would drown it.
///
/// The Problems panel groups by file, so a finding is filed under the document
/// its fields name (`locator`) and otherwise under one `webwork:` entry. What is
/// shown is the operation and the event's fields — the same redacted map a
/// file sink writes, so the panel shows nothing the log would not.
class WebworkForgeDiagnostics implements TomDiagnostics {
  WebworkForgeDiagnostics(this.collection, {this.perDocument = 50});

  final ForgeDiagnosticCollection collection;

  /// The newest findings kept per document; the panel is a view of what is
  /// wrong now, not a history.
  final int perDocument;

  final Map<Uri, List<ForgeDiagnostic>> _byUri = {};

  @override
  void log(TomDiagnosticEvent event) {
    final severity = switch (event.level) {
      TomDiagnosticLevel.error => ForgeSeverity.error,
      TomDiagnosticLevel.warn => ForgeSeverity.warning,
      TomDiagnosticLevel.info || TomDiagnosticLevel.debug => null,
    };
    if (severity == null) return;
    final locator = event.fields['locator'];
    final uri = webworkProblemOwnerUri(locator is String ? locator : null);
    final list = _byUri.putIfAbsent(uri, () => []);
    list.add(
      ForgeDiagnostic(
        uri: uri,
        range: const ForgeTextRange.empty(),
        message: _message(event),
        severity: severity,
        source: 'webwork',
        code: event.operation,
        category: DiagnosticCategory.system,
      ),
    );
    if (list.length > perDocument) list.removeAt(0);
    collection.set(uri, List.unmodifiable(list));
  }

  static String _message(TomDiagnosticEvent event) {
    final details = [
      for (final entry in event.fields.entries)
        if (entry.key != 'locator') '${entry.key}: ${entry.value}',
    ];
    return details.isEmpty
        ? event.operation
        : '${event.operation} (${details.join(', ')})';
  }
}

/// D4 §2.11 in Webforge: the hosted Webwork's Problems (`WebworkProblems`)
/// also reach Forge's Problems view, mirrored by tom_webwork_ui's
/// [WebworkProblemDiagnostics] (the full-screen application's own Problems
/// tab shows the same mirror, D37 §2.2): each finding as an analysis
/// diagnostic under its document's or todo file's URI, filed under the
/// source `webwork` with its section's headline after its words, gone from
/// Forge's view when its cause is gone.
WebworkProblemDiagnostics webworkForgeProblems(
  ForgeDiagnosticCollection collection,
  WebworkProblems problems, {
  required String Function(ForgeText text) resolve,
}) => WebworkProblemDiagnostics(
  collection,
  problems,
  describe: (problem) {
    final message = resolve(problem.message);
    final place = problem.headline;
    return (
      message: place == null ? message : '$message ($place)',
      source: 'webwork',
    );
  },
);
