import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tom_basics/diagnostics.dart';
import 'package:tom_basics/utilities.dart';
import 'package:tom_core_agentic/agent_tools.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import 'script_result_presentation.dart';

import 'package:tom_webwork_scripts/tom_webwork_scripts.dart';

import '../texts/resolve_text.dart';

/// The shell's half of D32/D33 §5: the one object every run affordance reads
/// its gate from, and the one place a script is asked to run.
///
/// It holds a [WebworkScriptHost] — the **core** port, not the D4rt host — so
/// the shell runs scripts without naming `tom_webwork_scripts`, exactly as it
/// consumes AI without naming `tom_webwork_ai` (S26). The composition root
/// supplies the implementation, and **owns its teardown**: the D4rt host holds
/// a resident worker isolate, and a root that builds one and never releases it
/// leaks it for the life of the process. That is why [dispose] here does not
/// reach for the host — this object did not build it and does not know whether
/// anybody else holds it.
///
/// Non-null but *unavailable* by default, for the reason `WebworkAiController`
/// is: "this build has no scripting" is a state the surface can describe
/// truthfully, whereas a nullable controller would push a null check into every
/// call site on the way to the same answer.
///
/// **Run state is device state** (D33 §5.4, last bullet). It lives here, keyed
/// by document and section; it is never written into `content`, never marks a
/// document dirty and never reaches the format. A closed tab [forget]s it.
class WebworkScriptController extends ChangeNotifier {
  WebworkScriptController({
    WebworkScriptHost? host,
    this.diagnostics = const TomNullDiagnostics(),
    this._settings = ScriptingPermissionSet.empty,
    this.persistSettings,
  }) : _host = host ?? const WebworkUnavailableScriptHost();

  /// Writes the D3 §1.2 `scripting` group, answering whether it landed. A
  /// callback because the shell does not decide where settings live (D3 §1.1);
  /// null for a build with nowhere to keep them.
  final Future<bool> Function(ScriptingPermissionSet settings)? persistSettings;

  /// Where a refusal is recorded (D3 §7.1).
  ///
  /// The *host* already logs every run it performs through
  /// `webworkLogScriptRun`, so this is not a second audit line. It is where the
  /// refusals go — the ones that never reach a host at all, because they were
  /// declined here.
  final TomDiagnostics diagnostics;

  WebworkScriptHost _host;
  ScriptingPermissionSet _settings;
  String? _pendingNotice;

  /// How a script's embed marker into **another document** resolves when its
  /// source is spliced (D33 §6.3). The shell binds its workspace; without one,
  /// such a marker compiles as the comment it is.
  WebworkDocumentResolver resolver = const WebworkNoExternalDocuments();

  WebworkDocumentResolver get _resolver => resolver;

  /// Where the agent tool calls a script made through the agents corpus are
  /// recorded (D35 §6.3). The shell binds its log.
  AgentAuditLog audit = AgentMemoryAuditLog();

  /// The save a script's `document.save()` reaches (D32 §2.2): the shell
  /// binds the lifecycle's, the D3 path its own Save takes. The host performs
  /// it after a run that kept its writes, and only under `allowSave`. Null —
  /// nothing bound — makes `save()` refuse inside the run.
  WebworkDomSave? saveDocument;

  /// The locators of the open documents, for a script's `dom.documents`
  /// (D32 §2.1). The shell binds its workspace.
  List<String> Function() openDocuments = () => const [];

  /// Run state, by document locator then by section id.
  ///
  /// Nested rather than keyed by a joined string, because [forgetDocument]
  /// would otherwise prefix-match — and a locator is a path, so there is no
  /// separator a locator provably cannot contain.
  final Map<String, Map<String, WebworkScriptRunEntry>> _runs = {};

  WebworkScriptRunEntry? _runFor(String locator, String sectionId) =>
      _runs[locator]?[sectionId];

  WebworkScriptHost get host => _host;

  /// The host an agent's `webwork_run_script` runs on (D35 §3.5): [host],
  /// with each run listed in [history] as an agent's.
  late final WebworkScriptHost agentHost = _AgentRecordingHost(this);

  final List<WebworkScriptRunEntry> _history = [];
  int _nextRunId = 1;

  /// The session's runs, the user's and the agents', oldest first; at most
  /// [webworkScriptHistoryLimit], and only of documents still open (D4 §2.11's
  /// run list).
  List<WebworkScriptRunEntry> get history => List.unmodifiable(_history);

  /// The run with [id], or null when it is no longer listed.
  WebworkScriptRunEntry? _runById(int id) =>
      _history.where((r) => r.id == id).firstOrNull;

  /// The run the Scripts tab shows in full; null shows the newest.
  int? get selectedRunId => _selectedRunId;
  int? _selectedRunId;

  /// The run the Scripts tab shows: the selected one while it is listed,
  /// else the newest.
  WebworkScriptRunEntry? get selectedRun =>
      (_selectedRunId == null ? null : _runById(_selectedRunId!)) ??
      _history.lastOrNull;

  /// Shows run [id] in the Scripts tab.
  void selectRun(int id) {
    if (_selectedRunId == id) return;
    _selectedRunId = id;
    notifyListeners();
  }

  /// Shows [sectionId]'s newest run in the Scripts tab (the section's *Show
  /// result*); false when it has none.
  bool selectLatestOf(String locator, String sectionId) {
    final latest = _history
        .where((r) => r.locator == locator && r.sectionId == sectionId)
        .lastOrNull;
    if (latest == null) return false;
    selectRun(latest.id);
    return true;
  }

  WebworkScriptRunEntry _begin(
    String locator,
    String sectionId,
    WebworkScriptRunOrigin origin,
  ) {
    final entry = WebworkScriptRunEntry._(
      id: _nextRunId++,
      locator: locator,
      sectionId: sectionId,
      origin: origin,
    );
    _history.add(entry);
    if (_history.length > webworkScriptHistoryLimit) {
      _history.removeRange(0, _history.length - webworkScriptHistoryLimit);
    }
    // A new run is what the Scripts tab shows, until the user picks another.
    _selectedRunId = null;
    notifyListeners();
    return entry;
  }

  void _changed() => notifyListeners();

  set host(WebworkScriptHost value) {
    if (identical(_host, value)) return;
    _host = value;
    notifyListeners();
  }

  /// The D3 §1.2 `scripting` group — the **ceiling** every run resolves
  /// against (D32 §4.3.2 step 1).
  ///
  /// Hydrated by the composition root once the settings container is open, so
  /// it starts empty. Empty states nothing, which is the neutral element of the
  /// narrowing: a run before hydration gets the built-in defaults rather than a
  /// guess at what the user's settings might say.
  ScriptingPermissionSet get settings => _settings;

  /// Whether the last [applySettings] reached the settings container; null
  /// until one was attempted.
  bool? get settingsPersisted => _settingsPersisted;
  bool? _settingsPersisted;

  /// Adopts the group read at start-up, **without writing it back** —
  /// hydrating through the persisting path would author a settings revision
  /// on every launch for a user who never opened the panel.
  void adoptSettings(ScriptingPermissionSet value) {
    if (value == _settings) return;
    _settings = value;
    notifyListeners();
  }

  /// A user's change: applied at once — the next run resolves against it —
  /// and then persisted. Kept even when the write is refused, because a
  /// ceiling just chosen should hold for this session whether or not there is
  /// anywhere to remember it; [settingsPersisted] says which it was.
  void applySettings(ScriptingPermissionSet value) {
    _settings = value;
    notifyListeners();
    final persist = persistSettings;
    if (persist == null) {
      _settingsPersisted = false;
      notifyListeners();
      return;
    }
    unawaited(
      persist(value).then((ok) {
        _settingsPersisted = ok;
        notifyListeners();
      }),
    );
  }

  /// The D32 §1.2 gate, and the only one.
  ///
  /// Free to read — a field access — because the frame bar asks it on every
  /// rebuild. D32 §1.2 makes a false answer mean *no host is linked*, which is
  /// the S25 capability seam rather than a transient failure: the affordance is
  /// **hidden**, not disabled, because nothing a user can do in this build will
  /// turn it on.
  bool get isAvailable => _host.isAvailable;

  /// Why [section] cannot be run right now, or null when it can.
  ///
  /// One predicate with two readers: the menu disables itself and shows this as
  /// its tooltip, and [run] refuses with it. A second copy of the rule in the
  /// widget is how a disabled button and a refusing method come to disagree.
  ///
  /// It answers only about *this section*. Whether scripting exists at all is
  /// [isAvailable], and the two are deliberately separate: D32 §1.2's absence
  /// is a property of the build, D33 §5.1's disablement is a property of the
  /// body.
  String? cannotRunReason(WebworkSection section) {
    if (section.type != WebworkBodyKind.script) {
      return 'Only a script section can be run.';
    }
    final language = const WebworkScriptCodec()
        .scriptFromContent(section.content)
        .language;
    if (language != WebworkScript.defaultLanguage) {
      // D33 §5.1 — disabled rather than absent: the language is a body field,
      // so editing it is exactly the thing that turns this back on.
      return 'Run needs language "${WebworkScript.defaultLanguage}"; '
          'this section declares "$language".';
    }
    return null;
  }

  /// What the D33 §5.4 panel is showing for this section.
  WebworkScriptRunState stateFor(String locator, String sectionId) =>
      _runFor(locator, sectionId)?.state ?? WebworkScriptRunState.idle;

  /// The last finished run, or null while one is in flight or none has run.
  ///
  /// Null **during** a run, which D33 §5.4 requires — a running panel offers
  /// Cancel and no verdict, and a previous result left readable would be
  /// attributed to the run now going. It holds because [run] *replaces* the
  /// entry rather than reusing it, so a fresh run carries no result to return;
  /// a read-time check on the state was written first and removed when a
  /// mutation showed it could never fail. Keeping the property in one place is
  /// also what makes it survive: a guard here and a replacement there are two
  /// mechanisms for one rule, and the second reader has to work out which is
  /// load-bearing.
  WebworkScriptResult? resultFor(String locator, String sectionId) =>
      _runFor(locator, sectionId)?.result;

  /// What this section's run has printed so far (D33 §5.4).
  ///
  /// Live while the run is in flight and settled afterwards, from **one**
  /// place: the lines are appended as they arrive and the drop count comes from
  /// the finished result, so there is no moment at which a caller has to decide
  /// which of two transcripts is the current one.
  @visibleForTesting
  TomOutputTranscript transcriptFor(String locator, String sectionId) {
    final run = _runFor(locator, sectionId);
    if (run == null) return TomOutputTranscript.empty;
    return TomOutputTranscript(
      lines: List.unmodifiable(run.output),
      droppedLines: run.result?.output.droppedLines ?? 0,
    );
  }

  /// How long the in-flight run has been going, or null when none is.
  Duration? runningFor(String locator, String sectionId) {
    final run = _runFor(locator, sectionId);
    if (run == null || run.state != WebworkScriptRunState.running) return null;
    return run.watch.elapsed;
  }

  /// Whether a run is in flight for this section (D33 §5.5 — at most one).
  bool isRunning(String locator, String sectionId) =>
      stateFor(locator, sectionId) == WebworkScriptRunState.running;

  /// Runs [section]'s program against [document].
  ///
  /// The host opens **one** undo group for the whole run (D32 §3.1, D33 §5.6),
  /// so nothing here wraps it in a second: two groups would make the outer one
  /// reversible on its own and the inner one invisible.
  ///
  /// The source is read **once, here**, which is what D33 §5.5's "the run uses
  /// the snapshot taken at invocation" means — editing the body while it runs
  /// changes the next run and not this one.
  Future<WebworkScriptResult?> run({
    required WebworkDocument document,
    required String locator,
    required WebworkSection section,
  }) async {
    final refusal = cannotRunReason(section);
    if (refusal != null) {
      _refuse(locator, section.id, refusal, 'not-runnable');
      return null;
    }
    if (!isAvailable) {
      _refuse(
        locator,
        section.id,
        'Scripting is not available in this build.',
        'unavailable',
      );
      return null;
    }
    if (isRunning(locator, section.id)) {
      // D33 §5.5 — refused with a notice rather than queued. A queue would make
      // a double press run the program twice, the second time against a
      // document the first run had already changed.
      _refuse(
        locator,
        section.id,
        'That script is already running.',
        'already-running',
      );
      return null;
    }

    // D33 §6.3: what compiles is the source with the script sections that
    // were extracted out of it put back in place, so extraction does not
    // change what the script does.
    final WebworkSplicedScript spliced;
    try {
      spliced = webworkSpliceScript(section, resolver: _resolver);
    } on WebworkScriptSpliceRefused catch (refused) {
      _refuse(
        locator,
        section.id,
        'Not run: ${webworkResolveText(refused.reason)}',
        'splice',
      );
      return null;
    }
    final source = spliced.source;
    final run = _begin(locator, section.id, WebworkScriptRunOrigin.user);
    (_runs[locator] ??= {})[section.id] = run;
    notifyListeners();

    final WebworkScriptResult result;
    try {
      result = await _host.run(
        WebworkScriptRun(
          document: document,
          documentLocator: locator,
          source: WebworkScriptSource(source: source, sectionId: section.id),
          settings: _settings,
          save: saveDocument,
          openDocuments: [
            for (final open in openDocuments())
              if (open != locator) open,
          ],
          cancellation: run.cancellation.token,
          // D33 §5.4 asks the panel to stream *while the run is in flight*, so
          // the lines arrive as they happen rather than with the verdict.
          // Notifying per line is not per rebuild: Flutter marks dirty and
          // repaints once a frame however many times it is told, so a chatty
          // run costs one rebuild per frame and not one per `print`.
          onOutput: (line) {
            // A run whose entry has been dropped — a closed tab — has nowhere to
            // put a line, and re-creating the entry would put a transcript back
            // on a section nobody is looking at.
            if (!identical(_runFor(locator, section.id), run)) return;
            run.output.add(line);
            notifyListeners();
          },
        ),
      );
    } finally {
      run.watch.stop();
    }
    // Recorded whether or not anyone is still looking at the section: the
    // trail is a record of what happened, not of what is on screen.
    audit.append(result.agentAudit);
    // A tab closed mid-run dropped its entry; re-creating it here would put a
    // verdict back on a section nobody is looking at, and leave it there.
    if (!identical(_runFor(locator, section.id), run)) return result;
    run
      ..state = WebworkScriptRunState.finished
      ..result = _inAuthoredLines(result, spliced, section.id);
    notifyListeners();
    return result;
  }

  /// [result] with every frame counted in the section its line was written
  /// in, rather than in the spliced source the host compiled.
  static WebworkScriptResult _inAuthoredLines(
    WebworkScriptResult result,
    WebworkSplicedScript spliced,
    String sectionId,
  ) {
    final error = result.error;
    if (error == null || error.frames.isEmpty) return result;
    return WebworkScriptResult(
      record: result.record,
      value: result.value,
      output: result.output,
      sheetShifts: result.sheetShifts,
      agentAudit: result.agentAudit,
      saved: result.saved,
      saveFailure: result.saveFailure,
      error: WebworkScriptError(
        error.message,
        kind: error.kind,
        frames: [
          for (final frame in error.frames)
            switch (spliced.origin(frame.line)) {
              null => frame,
              final origin => WebworkScriptFrame(
                line: origin.line,
                column: frame.column,
                member: frame.member,
                sectionId: origin.sectionId == sectionId
                    ? null
                    : origin.sectionId,
              ),
            },
        ],
      ),
    );
  }

  /// Asks the in-flight run to stop (D33 §5.4's Cancel control).
  ///
  /// The token is the host's own cancellation, so a cancelled run rolls back
  /// exactly as a failed one does (D33 §5.6) — there is no second stop path to
  /// keep in step with the first.
  void cancel(String locator, String sectionId) {
    final run = _runFor(locator, sectionId);
    if (run == null || run.state != WebworkScriptRunState.running) return;
    run.cancellation.cancel('Cancelled.');
  }

  /// Asks the run [id] to stop (the Scripts tab's Cancel). Only a user's run:
  /// an agent's is bounded by its invocation, whose cancellation is the
  /// agent run's.
  void cancelRun(int id) {
    final run = _runById(id);
    if (run == null ||
        run.origin != WebworkScriptRunOrigin.user ||
        run.state != WebworkScriptRunState.running) {
      return;
    }
    run.cancellation.cancel('Cancelled.');
  }

  /// Whether the D33 §5.4 panel for this section is expanded. Expanded by
  /// default.
  ///
  /// **Device state, held here rather than in the body's `State`** (D33 §5.4).
  /// The widget would have been the obvious home and is the wrong one for a
  /// concrete reason: D4 §3.1 lets a tab be dragged between panes, which
  /// re-parents the subtree and takes its `State` with it — so a panel the user
  /// had collapsed would spring open because they moved the tab. Holding it
  /// beside the run state it annotates also gives it one lifetime rather than
  /// two: [forgetDocument] drops both when the document leaves the open set,
  /// which is what D33 §5.4 means by "discarded when the tab closes".
  ///
  /// It is deliberately **not** on the run itself. A re-run replaces that, and
  /// collapsing a panel is a statement about this screen rather than about the
  /// run being reported in it.
  bool expandedFor(String locator, String sectionId) =>
      !(_collapsed[locator]?.contains(sectionId) ?? false);

  void setExpanded(String locator, String sectionId, bool expanded) {
    if (expandedFor(locator, sectionId) == expanded) return;
    if (expanded) {
      final ids = _collapsed[locator];
      if (ids == null) return;
      ids.remove(sectionId);
      if (ids.isEmpty) _collapsed.remove(locator);
    } else {
      (_collapsed[locator] ??= <String>{}).add(sectionId);
    }
    notifyListeners();
  }

  /// Collapsed panels, by locator. Absence is the default, so an expanded
  /// panel costs no entry.
  final Map<String, Set<String>> _collapsed = {};

  /// D33 §5.4's jump **across a splice**: a frame inside a section spliced in
  /// at run time (§6.3) opens that section as its own tab, at its own line.
  ///
  /// The one jump that has to be routed. Within a section the panel calls its
  /// editor directly; here the editor that must move its caret belongs to a
  /// tab that may not exist yet, so the request is left here, addressed by
  /// locator and section, and the target body takes it when it mounts — or at
  /// once, if it is already showing. One request per section: a second jump
  /// before the first is taken replaces it.
  void requestReveal(
    String locator,
    String sectionId, {
    required int line,
    int? column,
  }) {
    (_reveals[locator] ??= {})[sectionId] = (line: line, column: column);
    notifyListeners();
  }

  /// Takes the pending reveal for [sectionId] of [locator], or null.
  ///
  /// Taking removes it, so a caret is moved once and not again on every later
  /// rebuild. It does not notify: it is called from inside the notification
  /// that announced it.
  ({int line, int? column})? takeReveal(String locator, String sectionId) {
    final forDocument = _reveals[locator];
    final reveal = forDocument?.remove(sectionId);
    if (forDocument != null && forDocument.isEmpty) _reveals.remove(locator);
    return reveal;
  }

  final Map<String, Map<String, ({int line, int? column})>> _reveals = {};

  /// Drops the device state for every section of [locator] — a closed document.
  ///
  /// **Per document, and deliberately not per section.** A section may be open
  /// in two panes, so one tab closing does not end its run; the document
  /// leaving the open set is the event that does. A per-section form existed
  /// and had no caller, which made its own bookkeeping unverifiable.
  void forgetDocument(String locator) {
    final listed = _history.length;
    _history.removeWhere((r) => r.locator == locator);
    final had = _runs.remove(locator) != null || listed != _history.length;
    final collapsed = _collapsed.remove(locator) != null;
    _reveals.remove(locator);
    if (had || collapsed) notifyListeners();
  }

  /// The outstanding refusal, or null.
  String? get pendingNotice => _pendingNotice;

  void clearNotice() {
    if (_pendingNotice == null) return;
    _pendingNotice = null;
    notifyListeners();
  }

  void _refuse(
    String locator,
    String sectionId,
    String message,
    String reason,
  ) {
    _pendingNotice = message;
    // Shown *and* recorded, which is what `TomDiagnosticNotice` exists for:
    // the snack bar is consumed on display, so a refusal that happened while
    // nobody was watching the screen would otherwise leave no trace. The fields
    // carry no source and no document content — a locator, a section id, and
    // why.
    diagnostics.log(
      TomDiagnosticEvent(
        operation: 'script.run.refused',
        fields: {
          'documentLocator': locator,
          'sectionId': sectionId,
          'reason': reason,
        },
      ),
    );
    notifyListeners();
  }

  @override
  void dispose() {
    for (final run in _runs.values.expand((byId) => byId.values)) {
      if (run.state == WebworkScriptRunState.running) {
        run.cancellation.cancel('The workspace closed.');
      }
    }
    _runs.clear();
    _collapsed.clear();
    super.dispose();
  }
}

/// Who started a run (D4 §2.11's run list shows both).
enum WebworkScriptRunOrigin {
  /// The user, from the section's Run or the Scripts tab.
  user,

  /// An agent, through `webwork_run_script` (D35 §3.5).
  agent,
}

/// One run of a script section: the section's current run and an entry of
/// the session's run list (D4 §2.11's Scripts tab).
///
/// Its state is written by [WebworkScriptController] only: device state with
/// a single owner, and a value type would mean rebuilding the list on every
/// stopwatch read.
class WebworkScriptRunEntry {
  WebworkScriptRunEntry._({
    required this.id,
    required this.locator,
    required this.sectionId,
    required this.origin,
  }) : startedAt = DateTime.now(),
       watch = Stopwatch()..start();

  /// Unique in the session, increasing: a newer run has a higher id.
  final int id;
  final String locator;
  final String sectionId;
  final WebworkScriptRunOrigin origin;
  final DateTime startedAt;

  /// The write side stays here and the token goes to the host, so the authority
  /// to stop a run belongs to whatever offered the Cancel control.
  final TomCancellationSource cancellation = TomCancellationSource();
  final Stopwatch watch;

  /// The D33 §5.4 lines, in arrival order. Bounded by the worker, which is the
  /// only end that can stop a runaway before it reaches the port.
  final List<TomOutputLine> output = [];
  WebworkScriptRunState state = WebworkScriptRunState.running;
  WebworkScriptResult? result;

  /// How long it ran, or has run so far.
  Duration get elapsed => result?.record.elapsed ?? watch.elapsed;

  /// What it printed: the lines as they arrived, or — for a run whose lines
  /// were not streamed here, an agent's — the finished result's.
  TomOutputTranscript get transcript {
    final finished = result?.output;
    if (output.isEmpty && finished != null) return finished;
    return TomOutputTranscript(
      lines: List.unmodifiable(output),
      droppedLines: finished?.droppedLines ?? 0,
    );
  }
}

/// How many runs the Scripts tab keeps in its list; older ones are dropped.
const webworkScriptHistoryLimit = 50;

/// The host agents run scripts through: the controller's, with every run
/// listed among the session's runs.
class _AgentRecordingHost implements WebworkScriptHost {
  _AgentRecordingHost(this.controller);

  final WebworkScriptController controller;

  @override
  bool get isAvailable => controller._host.isAvailable;

  @override
  Future<WebworkScriptAnalysis> analyze(WebworkScriptSource source) =>
      controller._host.analyze(source);

  @override
  Future<WebworkScriptResult> run(WebworkScriptRun run) async {
    final entry = controller._begin(
      run.documentLocator ?? '',
      run.source.sectionId ?? '',
      WebworkScriptRunOrigin.agent,
    );
    try {
      final result = await controller._host.run(run);
      entry.result = result;
      return result;
    } finally {
      entry
        ..watch.stop()
        ..state = WebworkScriptRunState.finished;
      controller._changed();
    }
  }
}
