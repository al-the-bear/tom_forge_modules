import 'package:tom_basics/diagnostics.dart';

import 'dart:async';

import 'package:tom_forge_core/tom_forge_core.dart'
    show
        DiagnosticCategory,
        ForgeDiagnostic,
        ForgeDiagnosticCollection,
        ForgeSeverity,
        ForgeTextPosition,
        ForgeTextRange;
import 'package:flutter/foundation.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart'
    show ForgeText, WebworkProblem, WebworkProblemSeverity, WebworkProblems;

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

  /// Where a finding with no document goes.
  @visibleForTesting
  static final Uri workspaceUri = Uri.parse('webwork:workspace');

  final Map<Uri, List<ForgeDiagnostic>> _byUri = {};

  @override
  void log(TomDiagnosticEvent event) {
    final severity = switch (event.level) {
      TomDiagnosticLevel.error => ForgeSeverity.error,
      TomDiagnosticLevel.warn => ForgeSeverity.warning,
      TomDiagnosticLevel.info || TomDiagnosticLevel.debug => null,
    };
    if (severity == null) return;
    final uri = _uriOf(event.fields['locator']);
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

  static Uri _uriOf(Object? locator) {
    if (locator is! String || locator.isEmpty) return workspaceUri;
    return locator.contains('://') || locator.startsWith('mem:')
        ? Uri.parse(locator)
        : Uri.file(locator);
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
/// also reach Forge's Problems view, as analysis diagnostics filed under
/// each document's or todo file's URI, mirrored whenever the list changes —
/// so a finding leaves Forge's view when its cause is gone. The full-screen
/// application keeps its own Problems tab (D37 §2.2).
class WebworkForgeProblems {
  WebworkForgeProblems(
    this.collection,
    this.problems, {
    required this.resolve,
  }) {
    _feed = problems.changes.listen((_) => _mirror());
    _mirror();
  }

  final ForgeDiagnosticCollection collection;
  final WebworkProblems problems;

  /// How a finding's words are read: the hosted application's texts.
  final String Function(ForgeText text) resolve;

  StreamSubscription<void>? _feed;
  final Set<Uri> _filed = {};

  void _mirror() {
    final now = <Uri>{};
    for (final owner in problems.owners) {
      final uri = WebworkForgeDiagnostics._uriOf(owner);
      now.add(uri);
      collection.set(uri, [
        for (final list in problems.forOwner(owner).values)
          for (final problem in list) _diagnostic(uri, problem),
      ]);
    }
    for (final gone in _filed.difference(now)) {
      collection.delete(gone);
    }
    _filed
      ..clear()
      ..addAll(now);
  }

  ForgeDiagnostic _diagnostic(Uri uri, WebworkProblem problem) {
    final at = ForgeTextPosition(
      line: (problem.anchor.line ?? 1) - 1,
      column: (problem.anchor.column ?? 1) - 1,
    );
    final place = problem.headline;
    final message = resolve(problem.message);
    return ForgeDiagnostic(
      uri: uri,
      range: ForgeTextRange(start: at, end: at),
      message: place == null ? message : '$message ($place)',
      severity: switch (problem.severity) {
        WebworkProblemSeverity.error => ForgeSeverity.error,
        WebworkProblemSeverity.warning => ForgeSeverity.warning,
        WebworkProblemSeverity.info => ForgeSeverity.info,
      },
      source: 'webwork',
      code: problem.source.name,
      category: DiagnosticCategory.analysis,
    );
  }

  void dispose() {
    unawaited(_feed?.cancel());
    for (final uri in _filed) {
      collection.delete(uri);
    }
    _filed.clear();
  }
}
