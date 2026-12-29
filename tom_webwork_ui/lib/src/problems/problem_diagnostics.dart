/// The loaded set's problems (D4 §2.11) as Tom Forge diagnostics: the
/// bottom panel's Problems tab is Forge's `ForgeProblemsView` over them, and
/// Webforge's own Problems view lists them too.
///
/// One mirror for both places: [WebworkProblemDiagnostics] files each
/// owner's findings (a document, a todo file) under its URI in a
/// `ForgeDiagnosticCollection`, as analysis diagnostics, whenever the list
/// changes, so a finding leaves the view when its cause is gone. What a
/// finding shows (its message and the source it is grouped under) is the
/// caller's: the tab names each source, Webforge files them under `webwork`.
library;

import 'dart:async';

import 'package:tom_forge_core/tom_forge_core.dart'
    show
        DiagnosticCategory,
        ForgeDiagnostic,
        ForgeDiagnosticCollection,
        ForgeSeverity,
        ForgeTextPosition,
        ForgeTextRange;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../content/attachment.dart' show webworkUiScope;
import '../shell/app_state.dart';

ForgeTextScope _texts() => ForgeTextScope(webworkUiScope());

/// The URI an owner's findings are filed under: a locator or path as a URI
/// (a bare path as a file), or `webwork:workspace` for none.
Uri webworkProblemOwnerUri(String? owner) {
  if (owner == null || owner.isEmpty) return webworkWorkspaceProblemUri;
  return owner.contains('://') || owner.startsWith('mem:')
      ? Uri.parse(owner)
      : Uri.file(owner);
}

/// Where a finding that names no document is filed.
final Uri webworkWorkspaceProblemUri = Uri.parse('webwork:workspace');

/// What a finding shows: its [message], and the [source] it is grouped and
/// filtered under.
typedef WebworkProblemShown = ({String message, String source});

/// Mirrors [problems] into [collection], each owner's findings under its URI
/// ([webworkProblemOwnerUri]); [describe] says what each shows. Holds which
/// problem a diagnostic stands for ([problemOf]) and which owner a URI is
/// ([ownerOf]), for the view's jump and group names.
class WebworkProblemDiagnostics {
  WebworkProblemDiagnostics(
    this.collection,
    this.problems, {
    required this.describe,
  }) {
    _feed = problems.changes.listen((_) => _mirror());
    _mirror();
  }

  final ForgeDiagnosticCollection collection;
  final WebworkProblems problems;
  final WebworkProblemShown Function(WebworkProblem problem) describe;

  StreamSubscription<void>? _feed;
  final Map<Uri, String> _owners = {};
  // Why identity: two findings with the same words at the same place are
  // still two rows, each opening its own problem.
  final Map<ForgeDiagnostic, WebworkProblem> _problems = Map.identity();

  /// The problem [diagnostic] stands for; null when it is not one of ours
  /// (or no longer).
  WebworkProblem? problemOf(ForgeDiagnostic diagnostic) =>
      _problems[diagnostic];

  /// The owner (locator or todo file path) filed under [uri].
  String? ownerOf(Uri uri) => _owners[uri];

  void _mirror() {
    final now = <Uri, String>{};
    _problems.clear();
    for (final owner in problems.owners) {
      final uri = webworkProblemOwnerUri(owner);
      now[uri] = owner;
      collection.set(uri, [
        for (final list in problems.forOwner(owner).values)
          for (final problem in list) _diagnostic(uri, problem),
      ]);
    }
    for (final gone in _owners.keys.toSet().difference(now.keys.toSet())) {
      collection.delete(gone);
    }
    _owners
      ..clear()
      ..addAll(now);
  }

  ForgeDiagnostic _diagnostic(Uri uri, WebworkProblem problem) {
    final at = ForgeTextPosition(
      line: (problem.anchor.line ?? 1) - 1,
      column: (problem.anchor.column ?? 1) - 1,
    );
    final shown = describe(problem);
    final diagnostic = ForgeDiagnostic(
      uri: uri,
      range: ForgeTextRange(start: at, end: at),
      message: shown.message,
      severity: switch (problem.severity) {
        WebworkProblemSeverity.error => ForgeSeverity.error,
        WebworkProblemSeverity.warning => ForgeSeverity.warning,
        WebworkProblemSeverity.info => ForgeSeverity.info,
      },
      source: shown.source,
      code: problem.source.name,
      category: DiagnosticCategory.analysis,
    );
    _problems[diagnostic] = problem;
    return diagnostic;
  }

  void dispose() {
    unawaited(_feed?.cancel());
    for (final uri in _owners.keys) {
      collection.delete(uri);
    }
    _owners.clear();
    _problems.clear();
  }
}

/// The name of [source], the group and filter chip its findings are under.
String webworkProblemSourceLabel(WebworkProblemSource source) {
  final textScope = _texts();
  return switch (source) {
    WebworkProblemSource.documentParts => textScope.text(
      'problems.documentPartsSourceText.label',
    ),
    WebworkProblemSource.references => textScope.text(
      'problems.referencesSourceText.label',
    ),
    WebworkProblemSource.formulas => textScope.text(
      'problems.formulasSourceText.label',
    ),
    WebworkProblemSource.sync => textScope.text(
      'problems.syncSourceText.label',
    ),
    WebworkProblemSource.annotations => textScope.text(
      'problems.annotationsSourceText.label',
    ),
    WebworkProblemSource.scripts => textScope.text(
      'problems.scriptsSourceText.label',
    ),
    WebworkProblemSource.todoFiles => textScope.text(
      'problems.todoFilesSourceText.label',
    ),
    WebworkProblemSource.items => textScope.text(
      'problems.itemsSourceText.label',
    ),
    WebworkProblemSource.datasets => textScope.text(
      'problems.datasetsSourceText.label',
    ),
  };
}

/// Where in its owner [problem] is, as a row shows it: its section's
/// headline, its cell, its line; null when it names none of them.
String? webworkProblemPlace(WebworkProblem problem) {
  final textScope = _texts();
  final anchor = problem.anchor;
  final parts = [
    ?problem.headline,
    if (anchor.cell case final cell?)
      textScope.text('problems.cellText.label', params: {'cell': cell}),
    if (anchor.line case final line?)
      textScope.text('problems.lineText.label', params: {'line': line}),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Opens what [problem] is about: its section (at its cell or line), or its
/// todo file at its todo. False when that is no longer loaded.
bool webworkJumpToProblem(WebworkAppState app, WebworkProblem problem) {
  final anchor = problem.anchor;
  final locator = anchor.documentLocator;
  if (locator != null) {
    final document = app.workspace.documents[locator];
    if (document == null) return false;
    final sectionId = anchor.sectionId ?? document.rootId;
    if (!document.sections.containsKey(sectionId)) return false;
    if (anchor.cell case final cell?) {
      app.requestBlockReveal(locator, sectionId, cell);
    }
    if (anchor.line case final line?) {
      app.scripts.requestReveal(
        locator,
        sectionId,
        line: line,
        column: anchor.column,
      );
    }
    app.tabs.openSection(locator: locator, sectionId: sectionId);
    return true;
  }
  final path = anchor.todoFile;
  final tab = path == null ? null : app.problemSources.todoFileTab(path);
  if (tab == null) return false;
  final host = app.workspaceHost;
  if (anchor.todoId case final todoId? when host != null) {
    host.openTodo(tab.root, tab.path, todoId);
  } else {
    app.tabs.openFile(root: tab.root, path: tab.path);
  }
  return true;
}
