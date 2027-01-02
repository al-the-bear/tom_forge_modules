/// The bottom panel's Scripts tab (D4 §2.11, D33 §5.4): two sections side by
/// side that stay visible together — on the left the script sections of the
/// loaded documents (start one) and the session's runs, the user's and the
/// agents', with their state and elapsed time (Cancel the one running); on
/// the right the selected run's result in full, with jumps into the script.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../content/attachment.dart' show webworkUiScope;
import '../content/section_editor_hosting.dart' show WebworkSectionTarget;
import '../notifications/notification_sources.dart' show webworkPlaceName;
import '../output/output_channels.dart' show webworkScriptOutcomeText;
import '../shell/app_state.dart';
import 'script_controller.dart';
import 'script_result_panel.dart';
import 'script_result_presentation.dart';

/// The Scripts tab's id in the bottom panel.
const webworkScriptsTabId = 'scripts';

ForgeTextScope _texts() => ForgeTextScope(webworkUiScope());

/// A run's elapsed time, as the run list shows it: `0.4 s`, `12 s`, `3 min`.
String webworkElapsedText(Duration elapsed) {
  final texts = _texts();
  if (elapsed < const Duration(seconds: 10)) {
    return texts.text(
      'scripts.secondsText.label',
      params: {'seconds': (elapsed.inMilliseconds / 1000).toStringAsFixed(1)},
    );
  }
  if (elapsed < const Duration(minutes: 2)) {
    return texts.text(
      'scripts.secondsText.label',
      params: {'seconds': '${elapsed.inSeconds}'},
    );
  }
  return texts.text(
    'scripts.minutesText.label',
    params: {'minutes': '${elapsed.inMinutes}'},
  );
}

/// Opens what a frame of [run] points at, with the caret on its line
/// (D33 §5.4's jump): the run's own section, or — for a frame inside a section
/// spliced in at run time (D33 §6.3) — that section, opened as its own tab. A
/// spliced section that is no script section of the document lands on the
/// marker that stands for it in the run's source. A line past the end of an
/// edited source is clamped by the body that takes the reveal.
void webworkJumpToScriptFrame(
  WebworkAppState app,
  WebworkScriptRunEntry run,
  WebworkScriptFrame frame,
) {
  final document = app.workspace.documents[run.locator];
  final own = document?.sections[run.sectionId];
  if (document == null || own == null) return;
  var sectionId = run.sectionId;
  var line = frame.line;
  var column = frame.column;
  final embedded = frame.sectionId;
  if (embedded != null) {
    final spliced = document.sections[embedded];
    if (spliced != null && spliced.type == WebworkBodyKind.script) {
      sectionId = embedded;
    } else {
      final source = const WebworkScriptCodec()
          .scriptFromContent(own.content)
          .source;
      final marker = source
          .split('\n')
          .indexWhere(
            (text) =>
                webworkScriptEmbedMarker.firstMatch(text)?.group(2) ==
                WebworkRef.section(embedded).encode(),
          );
      if (marker >= 0) {
        line = marker + 1;
        column = null;
      }
    }
  }
  app.scripts.requestReveal(run.locator, sectionId, line: line, column: column);
  app.tabs.openSection(locator: run.locator, sectionId: sectionId);
}

/// The Scripts tab.
class WebworkScriptsPanel extends StatelessWidget {
  const WebworkScriptsPanel({super.key});

  static Key runButtonKey(String locator, String sectionId) =>
      ValueKey('webwork-scripts-run-$locator#$sectionId');
  static Key runRowKey(int id) => ValueKey('webwork-scripts-entry-$id');
  static Key cancelKey(int id) => ValueKey('webwork-scripts-cancel-$id');
  static const resultKey = Key('webwork-scripts-result');
  static const emptyResultKey = Key('webwork-scripts-no-result');

  static const _runsWidth = 320.0;
  static const _minRunsWidth = 160.0;

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.scripts, app.workspace]),
      builder: (context, _) => LayoutBuilder(
        // The result keeps most of a narrow panel: the run list takes a
        // third of it, between a readable minimum and its full width.
        builder: (context, constraints) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: (constraints.maxWidth / 3).clamp(
                _minRunsWidth,
                _runsWidth,
              ),
              child: _Runs(app: app),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: _Result(app: app)),
          ],
        ),
      ),
    );
  }
}

class _Runs extends StatelessWidget {
  const _Runs({required this.app});

  final WebworkAppState app;

  @override
  Widget build(BuildContext context) {
    final textScope = _texts();
    final theme = Theme.of(context);
    final run = textScope.auth('actions.runScriptSectionAction');
    final cancel = textScope.auth('actions.cancelScriptRunAction');
    final sections = [
      for (final MapEntry(key: locator, value: document)
          in app.workspace.documents.entries)
        if (app.workspace.openDocuments.containsKey(locator))
          for (final section in document.sections.values)
            if (section.type == WebworkBodyKind.script) (locator, section),
    ];
    final runs = app.scripts.history.reversed.toList();
    final selected = app.scripts.selectedRun?.id;
    String nameOf(String locator, String sectionId) {
      final headline =
          app.workspace.documents[locator]?.sections[sectionId]?.headline;
      return headline == null || headline.isEmpty ? sectionId : headline;
    }

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 4),
      children: [
        _Heading(textScope.text('scripts.sectionsText.label')),
        if (sections.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(
              textScope.text('scripts.noSectionsText.label'),
              style: theme.textTheme.bodySmall,
            ),
          ),
        for (final (locator, section) in sections)
          ListTile(
            dense: true,
            title: Text(
              nameOf(locator, section.id),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              webworkPlaceName(locator),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: ForgeGraded(
              grade: run,
              child: IconButton(
                key: WebworkScriptsPanel.runButtonKey(locator, section.id),
                tooltip: textScope.text('actions.runScriptSectionAction.label'),
                icon: const Icon(Icons.play_arrow),
                onPressed:
                    !run.isInteractive ||
                        app.scripts.isRunning(locator, section.id) ||
                        app.scripts.cannotRunReason(section) != null
                    ? null
                    : () {
                        // Checked again when it runs, as every action.
                        if (!_texts()
                            .auth('actions.runScriptSectionAction')
                            .isInteractive) {
                          return;
                        }
                        app.runScript(
                          WebworkSectionTarget(locator, section.id),
                        );
                      },
              ),
            ),
          ),
        const Divider(),
        _Heading(textScope.text('scripts.runsText.label')),
        if (runs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(
              textScope.text('scripts.noRunsText.label'),
              style: theme.textTheme.bodySmall,
            ),
          ),
        for (final entry in runs)
          ListTile(
            key: WebworkScriptsPanel.runRowKey(entry.id),
            dense: true,
            selected: entry.id == selected,
            leading: Icon(_icon(entry), size: 18),
            title: Text(
              nameOf(entry.locator, entry.sectionId),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              [
                webworkScriptOutcomeText(entry),
                webworkElapsedText(entry.elapsed),
                if (entry.origin == WebworkScriptRunOrigin.agent)
                  textScope.text('scripts.agentText.label'),
              ].join(' · '),
            ),
            trailing:
                entry.origin == WebworkScriptRunOrigin.user &&
                    entry.state == WebworkScriptRunState.running
                ? ForgeGraded(
                    grade: cancel,
                    child: TextButton(
                      key: WebworkScriptsPanel.cancelKey(entry.id),
                      onPressed: !cancel.isInteractive
                          ? null
                          : () {
                              if (!_texts()
                                  .auth('actions.cancelScriptRunAction')
                                  .isInteractive) {
                                return;
                              }
                              app.scripts.cancelRun(entry.id);
                            },
                      child: Text(
                        textScope.text('actions.cancelScriptRunAction.label'),
                      ),
                    ),
                  )
                : null,
            onTap: () => app.scripts.selectRun(entry.id),
          ),
      ],
    );
  }

  static IconData _icon(WebworkScriptRunEntry entry) {
    if (entry.state == WebworkScriptRunState.running) return Icons.autorenew;
    return switch (entry.result?.record.status) {
      ScriptRunStatus.ok => Icons.check_circle_outline,
      ScriptRunStatus.cancelled => Icons.cancel_outlined,
      _ => Icons.error_outline,
    };
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
    child: Text(text, style: Theme.of(context).textTheme.labelLarge),
  );
}

class _Result extends StatelessWidget {
  const _Result({required this.app});

  final WebworkAppState app;

  @override
  Widget build(BuildContext context) {
    final run = app.scripts.selectedRun;
    if (run == null) {
      final textScope = _texts();
      return Center(
        key: WebworkScriptsPanel.emptyResultKey,
        child: Text(textScope.text('scripts.noResultText.label')),
      );
    }
    final scripts = app.scripts;
    return SingleChildScrollView(
      key: WebworkScriptsPanel.resultKey,
      padding: const EdgeInsets.all(8),
      child: WebworkScriptResultPanel(
        state: run.state,
        result: run.result,
        // A clock, read by the panel on each tick while the run is in flight.
        elapsed: () => run.elapsed,
        output: run.transcript,
        onCancel:
            run.origin == WebworkScriptRunOrigin.user &&
                run.state == WebworkScriptRunState.running
            ? () => scripts.cancelRun(run.id)
            : null,
        onFrameSelected: (frame) => webworkJumpToScriptFrame(app, run, frame),
        expanded: scripts.expandedFor(run.locator, run.sectionId),
        onExpandedChanged: (value) =>
            scripts.setExpanded(run.locator, run.sectionId, value),
      ),
    );
  }
}
