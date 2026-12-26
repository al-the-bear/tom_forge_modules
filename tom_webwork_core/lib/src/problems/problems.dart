/// The Problems model (D4 §2.11): one list of findings about what is loaded —
/// the open documents and the todo files loaded in the views — each with its
/// severity, source and anchor.
///
/// It is **derived**, never a log: a finding is set per owner (a document's
/// locator, a todo file's path) and source by whoever checks that source, it
/// is replaced when the check runs again, and it leaves the list when its
/// cause is gone or its owner is no longer loaded. Plain Dart, so the agent
/// tools and a phone build read the same list as the shell's tab.
library;

import 'dart:async';

import 'package:meta/meta.dart';

import '../model/user_message.dart';

/// Where a finding comes from (D4 §2.11's table).
enum WebworkProblemSource {
  /// A part of the document that could not be read (D2 §2.5).
  documentParts,

  /// A `$ref` that does not resolve, or a reference cycle (D5 §6).
  references,

  /// A cell evaluating to an error (D7 §4.3).
  formulas,

  /// A conflict not yet resolved, a document that cannot sync (D28 §8).
  sync,

  /// An annotation whose anchor no longer resolves, or that was not
  /// delivered (D11 §7.3, §8.1).
  annotations,

  /// A script section's analyzer diagnostics and its last run's errors (D33).
  scripts,

  /// A todo file's schema findings (D36).
  todoFiles,

  /// An item's fields that contradict each other (D2's item model).
  items,

  /// Names a dataset cannot resolve (D25) — wave 2: nothing raises it yet.
  datasets,
}

/// How bad a finding is.
enum WebworkProblemSeverity { error, warning, info }

/// One analyzer diagnostic of a script section, as its editor reports it
/// (D33 §3): 1-based line and column, the analyzer's words.
typedef WebworkScriptProblem = ({
  int line,
  int column,
  String message,
  WebworkProblemSeverity severity,
});

/// What a finding is about, as the right panel's anchors (D4 §2.10): a
/// document and section, or a todo file and todo, with the place inside it
/// a jump goes to — a cell for a formula, a line for a script.
@immutable
class WebworkProblemAnchor {
  const WebworkProblemAnchor({
    this.documentLocator,
    this.sectionId,
    this.todoFile,
    this.todoId,
    this.cell,
    this.line,
    this.column,
  });

  final String? documentLocator;
  final String? sectionId;

  /// A todo file's absolute path.
  final String? todoFile;
  final String? todoId;

  /// A spreadsheet cell, as written (`B3`).
  final String? cell;

  /// 1-based line and column in a script's or a file's source.
  final int? line;
  final int? column;

  /// The document or file it belongs to: what the list groups by.
  String get owner => documentLocator ?? todoFile ?? '';

  @override
  bool operator ==(Object other) =>
      other is WebworkProblemAnchor &&
      other.documentLocator == documentLocator &&
      other.sectionId == sectionId &&
      other.todoFile == todoFile &&
      other.todoId == todoId &&
      other.cell == cell &&
      other.line == line &&
      other.column == column;

  @override
  int get hashCode => Object.hash(
    documentLocator,
    sectionId,
    todoFile,
    todoId,
    cell,
    line,
    column,
  );
}

/// One finding.
@immutable
class WebworkProblem {
  const WebworkProblem({
    required this.source,
    required this.severity,
    required this.message,
    required this.anchor,
    this.headline,
  });

  final WebworkProblemSource source;
  final WebworkProblemSeverity severity;

  /// What is wrong, as a text reference the showing widget resolves.
  final ForgeText message;
  final WebworkProblemAnchor anchor;

  /// The headline of the section (or the title of the todo) it is about, to
  /// name it — never content beyond a headline, and never a password
  /// section's fields (S9).
  final String? headline;

  @override
  bool operator ==(Object other) =>
      other is WebworkProblem &&
      other.source == source &&
      other.severity == severity &&
      other.message == message &&
      other.anchor == anchor &&
      other.headline == headline;

  @override
  int get hashCode => Object.hash(source, severity, message, anchor, headline);
}

/// The findings of the loaded set, per owner and source.
class WebworkProblems {
  final Map<String, Map<WebworkProblemSource, List<WebworkProblem>>> _byOwner =
      {};
  final StreamController<void> _changes = StreamController<void>.broadcast(
    sync: true,
  );

  /// Fires after every change of the list.
  Stream<void> get changes => _changes.stream;

  /// Counts the changes: what a listener compares.
  int get revision => _revision;
  int _revision = 0;

  /// Replaces the findings of [source] for [owner] with [problems]; an
  /// empty list removes them. Changes nothing (and tells nobody) when the
  /// findings are the same.
  void set(
    String owner,
    WebworkProblemSource source,
    Iterable<WebworkProblem> problems,
  ) {
    final next = List<WebworkProblem>.unmodifiable(problems);
    final sources = _byOwner[owner];
    final current = sources?[source] ?? const <WebworkProblem>[];
    if (_same(current, next)) return;
    if (next.isEmpty) {
      sources!.remove(source);
      if (sources.isEmpty) _byOwner.remove(owner);
    } else {
      (_byOwner[owner] ??= {})[source] = next;
    }
    _changed();
  }

  /// Removes every finding of [owner]: it is no longer loaded.
  void clearOwner(String owner) {
    if (_byOwner.remove(owner) != null) _changed();
  }

  /// Removes the findings of [source] from every owner but [keep].
  void clearSourceExcept(WebworkProblemSource source, Set<String> keep) {
    var changed = false;
    for (final owner in _byOwner.keys.toList()) {
      if (keep.contains(owner)) continue;
      final sources = _byOwner[owner]!;
      if (sources.remove(source) == null) continue;
      changed = true;
      if (sources.isEmpty) _byOwner.remove(owner);
    }
    if (changed) _changed();
  }

  /// The owners with findings, in the order they were first given.
  Iterable<String> get owners => _byOwner.keys;

  /// The findings of [owner], by source in the enum's order.
  Map<WebworkProblemSource, List<WebworkProblem>> forOwner(String owner) {
    final sources = _byOwner[owner] ?? const {};
    return {
      for (final source in WebworkProblemSource.values)
        if (sources.containsKey(source)) source: sources[source]!,
    };
  }

  /// Every finding.
  List<WebworkProblem> get all => [
    for (final owner in _byOwner.keys)
      ...forOwner(owner).values.expand((l) => l),
  ];

  /// The badge: errors and warnings, as one number (D4 §2.11).
  int get errorsAndWarnings =>
      all.where((p) => p.severity != WebworkProblemSeverity.info).length;

  void dispose() => unawaited(_changes.close());

  void _changed() {
    _revision++;
    _changes.add(null);
  }

  static bool _same(List<WebworkProblem> a, List<WebworkProblem> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
