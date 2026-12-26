/// What feeds the Problems model (D4 §2.11) from the shell: each open
/// document's own findings, recomputed from its D2 §8.2 change stream and its
/// sheets' recalculations; and the findings only the shell can see — sync
/// conflicts and documents that cannot sync, annotations not delivered or no
/// longer anchored, script diagnostics and last runs, todo files' schema
/// findings. A closed document's or file's findings leave the list.
library;

import 'dart:async';

import 'package:tom_core_sync/tom_core_sync.dart';
import 'package:tom_core_storage/tom_core_storage.dart' show TomRateLimitKind;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../content/attachment.dart' show webworkUiScope;
import '../controller/workspace_controller.dart' show WebworkFileTab;
import '../scripting/script_result_presentation.dart'
    show WebworkScriptRunState;
import '../shell/app_state.dart';

/// One schema finding of a todo file, as its validator words it.
typedef WebworkTodoFileProblem = ({
  String message,
  String? todoId,
  String? title,
});

/// Keeps `WebworkAppState.problems` current. Built by the app state.
class WebworkProblemSources {
  WebworkProblemSources(this.app);

  final WebworkAppState app;

  WebworkProblems get _problems => app.problems;
  ForgeTextScope get _texts => ForgeTextScope(webworkUiScope());

  final Map<String, StreamSubscription<WebworkChangeEvent>> _feeds = {};
  final Map<String, WebworkDocument> _followed = {};
  final Map<String, WebworkFileTab> _todoFiles = {};
  StreamSubscription<WebworkSheetRecalculation>? _recalculations;
  bool _started = false;

  /// Starts following the app state.
  void start() {
    if (_started) return;
    _started = true;
    app.workspace.addListener(_documents);
    app.sync.addListener(_sync);
    app.annotations?.addListener(_annotations);
    app.scripts.addListener(_scripts);
    app.tabs.addListener(_pruneTodoFiles);
    _recalculations = app.sheetEngines.recalculated.listen(
      (event) => _schedule(_locatorOf(event.document)),
    );
    _documents();
  }

  void dispose() {
    for (final feed in _feeds.values) {
      unawaited(feed.cancel());
    }
    _feeds.clear();
    unawaited(_recalculations?.cancel());
    if (!_started) return;
    app.workspace.removeListener(_documents);
    app.sync.removeListener(_sync);
    app.annotations?.removeListener(_annotations);
    app.scripts.removeListener(_scripts);
    app.tabs.removeListener(_pruneTodoFiles);
  }

  // ── The loaded documents and their own findings ─────────────────────────

  Map<String, WebworkDocument> get _open => {
    for (final MapEntry(:key, :value) in app.workspace.openDocuments.entries)
      key: value.document,
  };

  String? _locatorOf(WebworkDocument document) {
    for (final MapEntry(:key, :value) in _followed.entries) {
      if (identical(value, document)) return key;
    }
    return null;
  }

  void _documents() {
    final open = _open;
    for (final locator in _followed.keys.toList()) {
      if (identical(open[locator], _followed[locator])) continue;
      unawaited(_feeds.remove(locator)?.cancel());
      _followed.remove(locator);
      _problems.clearOwner(locator);
    }
    for (final MapEntry(key: locator, value: document) in open.entries) {
      if (_followed.containsKey(locator)) continue;
      _followed[locator] = document;
      _feeds[locator] = document.changes.listen((_) => _schedule(locator));
    }
    // A document opened or closed resolves or breaks the references of the
    // others: every open document is checked again.
    for (final locator in open.keys) {
      _recompute(locator);
    }
    _sync();
    _annotations();
    _scripts();
  }

  final Set<String> _due = {};

  /// Checks [locator] again once the current burst of changes is over: a
  /// mutation group, a sync's merge and a recalculation each change many
  /// things at once.
  void _schedule(String? locator) {
    if (locator == null || !_due.add(locator) || _due.length > 1) return;
    scheduleMicrotask(() {
      final due = _due.toList();
      _due.clear();
      due.forEach(_recompute);
    });
  }

  void _recompute(String? locator) {
    if (locator == null) return;
    final document = _followed[locator];
    if (document == null) return;
    final found = webworkDocumentProblems(
      locator: locator,
      document: document,
      resolver: app.resolver,
      sheetFor: app.sheetEngines.engineFor,
    );
    for (final MapEntry(key: source, value: problems) in found.entries) {
      _problems.set(locator, source, problems);
    }
    _annotationsOf(locator);
  }

  // ── Sync (D28 §8) ────────────────────────────────────────────────────────

  void _sync() {
    final open = _open;
    final reported = <String>{};
    for (final MapEntry(key: locator, value: status)
        in app.sync.statuses.entries) {
      if (!open.containsKey(locator)) continue;
      final text = switch (status) {
        _ when status.state == TomSyncState.conflicted => (
          WebworkProblemSeverity.error,
          _texts.text('problems.syncConflictText.label'),
        ),
        _ when status.keyRequiredReason != null => (
          WebworkProblemSeverity.warning,
          _texts.text('problems.syncKeyRequiredText.label'),
        ),
        _ when status.rateLimitKind == TomRateLimitKind.blocked => (
          WebworkProblemSeverity.warning,
          _texts.text('problems.syncRefusedText.label'),
        ),
        _ => null,
      };
      if (text == null) continue;
      reported.add(locator);
      _problems.set(locator, WebworkProblemSource.sync, [
        WebworkProblem(
          source: WebworkProblemSource.sync,
          severity: text.$1,
          message: ForgeText.literal(text.$2),
          anchor: WebworkProblemAnchor(documentLocator: locator),
        ),
      ]);
    }
    _problems.clearSourceExcept(WebworkProblemSource.sync, reported);
  }

  // ── Annotations (D11 §7.3, §8.1) ────────────────────────────────────────

  void _annotations() {
    for (final locator in _followed.keys) {
      _annotationsOf(locator);
    }
  }

  /// The annotations of [locator]'s sections: those not delivered, and those
  /// on a block that is gone from its section.
  void _annotationsOf(String locator) {
    final document = _followed[locator];
    final store = document == null ? null : app.annotationsFor(locator);
    if (document == null || store == null) {
      _problems.set(locator, WebworkProblemSource.annotations, const []);
      return;
    }
    final found = <WebworkProblem>[];
    for (final anchor in store.offlineFailures.keys) {
      final section = document.sections[anchor];
      if (section == null) continue;
      found.add(
        WebworkProblem(
          source: WebworkProblemSource.annotations,
          severity: WebworkProblemSeverity.warning,
          message: ForgeText.literal(
            _texts.text('problems.annotationsUndeliveredText.label'),
          ),
          anchor: WebworkProblemAnchor(
            documentLocator: locator,
            sectionId: section.id,
          ),
          headline: _headline(section),
        ),
      );
    }
    for (final MapEntry(key: anchor, value: bucket) in store.allAnchors()) {
      final section = document.sections[anchor];
      if (section == null) continue;
      final lost = {
        for (final c in bucket.comments) ?c.blockId,
        for (final t in bucket.todos) ?t.blockId,
      }.where((block) => !webworkSectionHasBlock(section, block));
      for (final _ in lost) {
        found.add(
          WebworkProblem(
            source: WebworkProblemSource.annotations,
            severity: WebworkProblemSeverity.warning,
            message: ForgeText.literal(
              _texts.text('problems.annotationAnchorLostText.label'),
            ),
            anchor: WebworkProblemAnchor(
              documentLocator: locator,
              sectionId: section.id,
            ),
            headline: _headline(section),
          ),
        );
      }
    }
    _problems.set(locator, WebworkProblemSource.annotations, found);
  }

  // ── Scripts (D33 §3, §5.4) ──────────────────────────────────────────────

  /// Per script section, the analyzer's diagnostics as its editor last
  /// reported them.
  final Map<String, Map<String, List<WebworkScriptProblem>>> _analysis = {};

  /// The analyzer's diagnostics of [sectionId] in [locator], as its editor
  /// reports each finished analysis (the editor analyses while it is shown).
  void reportScriptDiagnostics(
    String locator,
    String sectionId,
    List<WebworkScriptProblem> diagnostics,
  ) {
    (_analysis[locator] ??= {})[sectionId] = List.unmodifiable(diagnostics);
    _scriptsOf(locator);
  }

  void _scripts() {
    _analysis.removeWhere((locator, _) => !_followed.containsKey(locator));
    for (final locator in _followed.keys) {
      _scriptsOf(locator);
    }
  }

  void _scriptsOf(String locator) {
    final document = _followed[locator];
    if (document == null) return;
    final found = <WebworkProblem>[];
    final analysed = _analysis[locator] ?? const {};
    for (final section in document.sections.values) {
      if (section.type != WebworkBodyKind.script) continue;
      for (final d in analysed[section.id] ?? const <WebworkScriptProblem>[]) {
        found.add(
          WebworkProblem(
            source: WebworkProblemSource.scripts,
            severity: d.severity,
            message: ForgeText.literal(
              _texts.text(
                'problems.scriptDiagnosticText.label',
                params: {'line': d.line, 'message': d.message},
              ),
            ),
            anchor: WebworkProblemAnchor(
              documentLocator: locator,
              sectionId: section.id,
              line: d.line,
              column: d.column,
            ),
            headline: _headline(section),
          ),
        );
      }
      if (app.scripts.stateFor(locator, section.id) !=
          WebworkScriptRunState.finished) {
        continue;
      }
      final error = app.scripts.resultFor(locator, section.id)?.error;
      if (error == null) continue;
      final frame = error.frames.firstOrNull;
      found.add(
        WebworkProblem(
          source: WebworkProblemSource.scripts,
          severity: WebworkProblemSeverity.error,
          message: ForgeText.literal(
            _texts.text(
              'problems.scriptRunFailedText.label',
              params: {'message': error.message},
            ),
          ),
          anchor: WebworkProblemAnchor(
            documentLocator: locator,
            sectionId: frame?.sectionId ?? section.id,
            line: frame?.line,
            column: frame?.column,
          ),
          headline: _headline(section),
        ),
      );
    }
    _problems.set(locator, WebworkProblemSource.scripts, found);
  }

  // ── Todo files (D36) ─────────────────────────────────────────────────────

  /// The schema findings of the todo file [path] open in [tab], as its
  /// validator words them; an empty list clears them.
  void reportTodoFile(
    WebworkFileTab tab,
    String path,
    List<WebworkTodoFileProblem> findings,
  ) {
    _todoFiles[path] = tab;
    _problems.set(path, WebworkProblemSource.todoFiles, [
      for (final finding in findings)
        WebworkProblem(
          source: WebworkProblemSource.todoFiles,
          severity: WebworkProblemSeverity.error,
          message: ForgeText.literal(finding.message),
          anchor: WebworkProblemAnchor(todoFile: path, todoId: finding.todoId),
          headline: finding.title,
        ),
    ]);
    _pruneTodoFiles();
  }

  /// The tab the todo file [path] was reported from, while it is loaded.
  WebworkFileTab? todoFileTab(String path) => _todoFiles[path];

  /// A todo file no tab shows any more is not loaded: its findings go.
  void _pruneTodoFiles() {
    final open = [
      for (final pane in app.tabs.panes)
        for (final tab in pane.tabs)
          if (tab is WebworkFileTab) tab,
    ];
    for (final MapEntry(key: path, value: tab) in _todoFiles.entries.toList()) {
      if (open.any(tab.sameFile)) continue;
      _todoFiles.remove(path);
      _problems.clearOwner(path);
    }
  }

  /// A section is named by its headline only — a password section too (S9).
  static String? _headline(WebworkSection section) =>
      section.headline.isEmpty ? null : section.headline;
}
