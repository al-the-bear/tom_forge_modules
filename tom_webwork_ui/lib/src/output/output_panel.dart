/// The bottom panel's Output tab (D4 §2.11): a channel picker over the
/// session's text — Scripts (the runs' transcripts), Webwork (the session's
/// diagnostics, filtered by level and operation), and Sync and AI transport
/// (narrower views of it). Each channel is read-only, copyable, appends as
/// new text arrives, follows its end until the reader scrolls up, and is
/// bounded by the device key `outputBounds`, saying from when it holds text.
/// In memory only.
///
/// Webwork's own bounded text view. Tom Forge's `tom_forge_output_view`
/// (0.3.0, with `tom_forge_core` 3.3.0) now fits it: a bound per channel with
/// the line saying from when, read-only channels, a channel's own tool-bar
/// controls (filters, *Open log file*), lines formatted by the channel's owner
/// and Copy. A channel here would become a `ForgeOutputChannel` that is also a
/// `ForgeOutputPresentation`, listed by the `ForgeOutputChannelManager` the
/// view takes (the package README). Switching over is a Webwork todo; wave 1b2
/// replaces this view with the Tom AI Runtime's.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_basics/diagnostics.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../content/attachment.dart' show webworkUiScope;
import '../scripting/script_controller.dart';
import '../scripting/script_result_presentation.dart'
    show WebworkScriptRunState;
import '../shell/app_state.dart';
import 'session_log.dart';

/// The Output tab's id in the bottom panel.
const webworkOutputTabId = 'output';

ForgeTextScope _texts() => ForgeTextScope(webworkUiScope());

/// Output's channels.
enum WebworkOutputChannel {
  /// The transcripts of script runs, one entry per run.
  scripts,

  /// The session's diagnostics.
  webwork,

  /// The Webwork channel's sync operations.
  sync,

  /// The Webwork channel's AI transport operations.
  aiTransport,
}

/// What a channel holds now, within its bound.
@immutable
class WebworkOutputText {
  const WebworkOutputText(this.lines, {this.holdsFrom, this.trimmed = false});

  final List<String> lines;

  /// When its oldest kept text was written; null when it holds nothing.
  final DateTime? holdsFrom;

  /// Whether the bound dropped older text.
  final bool trimmed;
}

String _clock(DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  final local = at.toLocal();
  return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}

/// The line an event is shown as: its time, level, operation and fields —
/// the same structural map a file sink writes, never a sentence built from
/// contents (D3 §7.1).
String webworkOutputEventLine(TomDiagnosticEvent event) {
  final fields = [
    for (final MapEntry(:key, :value) in event.fields.entries) '$key=$value',
  ];
  return [
    _clock(event.at),
    event.level.name.toUpperCase(),
    event.operation,
    ...fields,
  ].join(' ');
}

/// The operations a narrower channel shows.
bool webworkOutputChannelShows(
  WebworkOutputChannel channel,
  String operation,
) => switch (channel) {
  WebworkOutputChannel.sync => operation.startsWith('sync.'),
  WebworkOutputChannel.aiTransport => operation.startsWith('ai.'),
  _ => true,
};

/// [lines] (each with its time) kept within [bound]: the newest lines up to
/// its line count or its byte count, whichever is reached first.
WebworkOutputText webworkBoundedOutput(
  List<(DateTime, String)> lines,
  WebworkOutputBound bound,
) {
  final kept = <(DateTime, String)>[];
  var bytes = 0;
  for (final line in lines.reversed) {
    final size = line.$2.length + 1;
    if (kept.length >= bound.lines || bytes + size > bound.bytes) break;
    kept.add(line);
    bytes += size;
  }
  final shown = kept.reversed.toList();
  return WebworkOutputText(
    [for (final line in shown) line.$2],
    holdsFrom: shown.firstOrNull?.$1,
    trimmed: shown.length < lines.length,
  );
}

/// What the Scripts channel holds: per run, a header naming its section, its
/// time and its outcome, then its lines tagged `out` or `err`, and the lines
/// the worker's caps dropped.
List<(DateTime, String)> webworkScriptChannelLines(
  WebworkAppState app,
  List<WebworkScriptRunEntry> runs,
) {
  final texts = _texts();
  final lines = <(DateTime, String)>[];
  for (final run in runs) {
    final headline =
        app.workspace.documents[run.locator]?.sections[run.sectionId]?.headline;
    final name = headline == null || headline.isEmpty
        ? run.sectionId
        : headline;
    lines.add((
      run.startedAt,
      texts.text(
        'output.runHeaderText.label',
        params: {
          'section': name,
          'time': _clock(run.startedAt),
          'outcome': webworkScriptOutcomeText(run),
        },
      ),
    ));
    final transcript = run.transcript;
    for (final line in transcript.lines) {
      final tag = line.stream.name == 'stderr' ? 'err' : 'out';
      lines.add((line.at, '$tag │ ${line.text}'));
    }
    if (transcript.droppedLines > 0) {
      lines.add((
        run.startedAt,
        texts.texts.count(
          'output.droppedLinesMessage',
          transcript.droppedLines,
          params: {'count': transcript.droppedLines},
        ),
      ));
    }
  }
  return lines;
}

/// A run's outcome in a word or two: running, succeeded, failed, cancelled,
/// timed out.
String webworkScriptOutcomeText(WebworkScriptRunEntry run) {
  final texts = _texts();
  if (run.state == WebworkScriptRunState.running) {
    return texts.text('output.runningText.label');
  }
  return switch (run.result?.record.status) {
    ScriptRunStatus.ok => texts.text('output.succeededText.label'),
    ScriptRunStatus.cancelled => texts.text('output.cancelledText.label'),
    ScriptRunStatus.timedOut => texts.text('output.timedOutText.label'),
    _ => texts.text('output.failedText.label'),
  };
}

/// The Output tab.
class WebworkOutputPanel extends StatefulWidget {
  const WebworkOutputPanel({super.key});

  static const channelSelectKey = Key('webwork-output-channel');
  static const levelSelectKey = Key('webwork-output-level');
  static const operationFieldKey = Key('webwork-output-operation');
  static const copyKey = Key('webwork-output-copy');
  static const openLogKey = Key('webwork-output-open-log');
  static const textKey = Key('webwork-output-text');
  static const holdsFromKey = Key('webwork-output-holds-from');

  @override
  State<WebworkOutputPanel> createState() => _WebworkOutputPanelState();
}

class _WebworkOutputPanelState extends State<WebworkOutputPanel> {
  WebworkOutputChannel _channel = WebworkOutputChannel.webwork;
  TomDiagnosticLevel _level = TomDiagnosticLevel.debug;
  String _operation = '';
  final ScrollController _scroll = ScrollController();
  bool _following = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final position = _scroll.position;
      final atEnd = position.pixels >= position.maxScrollExtent - 16;
      if (atEnd != _following) _following = atEnd;
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  WebworkOutputText _text(WebworkAppState app) {
    final bound = app.device.outputBoundFor(_channel.name);
    if (_channel == WebworkOutputChannel.scripts) {
      return webworkBoundedOutput(
        webworkScriptChannelLines(app, app.scripts.history),
        bound,
      );
    }
    final log = app.diagnostics;
    final events = log is WebworkSessionLog
        ? log.ring.events
        : const <TomDiagnosticEvent>[];
    final operation = _operation.trim();
    return webworkBoundedOutput([
      for (final event in events)
        if (webworkOutputChannelShows(_channel, event.operation) &&
            event.level.index <= _level.index &&
            (operation.isEmpty || event.operation.contains(operation)))
          (event.at, webworkOutputEventLine(event)),
    ], bound);
  }

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final log = app.diagnostics;
    return ListenableBuilder(
      listenable: Listenable.merge([
        app.scripts,
        app.device,
        if (log is WebworkSessionLog) log,
      ]),
      builder: (context, _) {
        final text = _text(app);
        if (_following) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_scroll.hasClients) {
              _scroll.jumpTo(_scroll.position.maxScrollExtent);
            }
          });
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _toolbar(context, app, text),
            const Divider(height: 1),
            Expanded(child: _body(context, text)),
          ],
        );
      },
    );
  }

  Widget _toolbar(
    BuildContext context,
    WebworkAppState app,
    WebworkOutputText text,
  ) {
    final textScope = _texts();
    final select = textScope.auth('output.channelSelect');
    final level = textScope.auth('output.levelSelect');
    final operation = textScope.auth('output.operationField');
    final copy = textScope.auth('output.copyButton');
    final openLog = textScope.auth('actions.openLogFileAction');
    final diagnosticsLog = app.diagnosticsLog;
    final events = _channel != WebworkOutputChannel.scripts;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 2),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          ForgeGraded(
            grade: select,
            child: DropdownButton<WebworkOutputChannel>(
              key: WebworkOutputPanel.channelSelectKey,
              value: _channel,
              hint: Text(textScope.text('output.channelSelect.label')),
              isDense: true,
              onChanged: !select.isInteractive
                  ? null
                  : (next) {
                      if (next == null ||
                          !_texts()
                              .auth('output.channelSelect')
                              .isInteractive) {
                        return;
                      }
                      setState(() {
                        _channel = next;
                        _following = true;
                      });
                    },
              items: [
                for (final channel in WebworkOutputChannel.values)
                  DropdownMenuItem(
                    value: channel,
                    child: Text(_channelLabel(channel)),
                  ),
              ],
            ),
          ),
          if (events)
            ForgeGraded(
              grade: level,
              child: DropdownButton<TomDiagnosticLevel>(
                key: WebworkOutputPanel.levelSelectKey,
                value: _level,
                hint: Text(textScope.text('output.levelSelect.label')),
                isDense: true,
                onChanged: !level.isInteractive
                    ? null
                    : (next) {
                        if (next == null) return;
                        setState(() => _level = next);
                      },
                items: [
                  for (final value in TomDiagnosticLevel.values)
                    DropdownMenuItem(
                      value: value,
                      child: Text(_levelLabel(value)),
                    ),
                ],
              ),
            ),
          if (events)
            SizedBox(
              width: 200,
              child: ForgeGraded(
                grade: operation,
                child: TextField(
                  key: WebworkOutputPanel.operationFieldKey,
                  enabled: operation.isInteractive,
                  onChanged: (value) => setState(() => _operation = value),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: textScope.text('output.operationField.label'),
                    hintText: textScope.text('output.operationField.hint'),
                  ),
                ),
              ),
            ),
          ForgeGraded(
            grade: copy,
            child: TextButton(
              key: WebworkOutputPanel.copyKey,
              onPressed: !copy.isInteractive
                  ? null
                  : () {
                      if (!_texts().auth('output.copyButton').isInteractive) {
                        return;
                      }
                      unawaited(
                        Clipboard.setData(
                          ClipboardData(text: text.lines.join('\n')),
                        ),
                      );
                    },
              child: Text(textScope.text('output.copyButton.label')),
            ),
          ),
          if (events && diagnosticsLog != null)
            ForgeGraded(
              grade: openLog,
              child: TextButton(
                key: WebworkOutputPanel.openLogKey,
                onPressed: !openLog.isInteractive
                    ? null
                    : () {
                        if (!_texts()
                            .auth('actions.openLogFileAction')
                            .isInteractive) {
                          return;
                        }
                        unawaited(diagnosticsLog.reveal());
                      },
                child: Text(textScope.text('actions.openLogFileAction.label')),
              ),
            ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, WebworkOutputText text) {
    final textScope = _texts();
    final theme = Theme.of(context);
    final holdsFrom = text.holdsFrom;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (holdsFrom != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
            child: Text(
              text.trimmed
                  ? textScope.text(
                      'output.holdsFromTrimmedText.label',
                      params: {'time': _clock(holdsFrom)},
                    )
                  : textScope.text(
                      'output.holdsFromText.label',
                      params: {'time': _clock(holdsFrom)},
                    ),
              key: WebworkOutputPanel.holdsFromKey,
              style: theme.textTheme.bodySmall,
            ),
          ),
        Expanded(
          child: text.lines.isEmpty
              ? Center(child: Text(textScope.text('output.emptyText.label')))
              : SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.all(8),
                  child: SelectableText(
                    text.lines.join('\n'),
                    key: WebworkOutputPanel.textKey,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  static String _channelLabel(WebworkOutputChannel channel) {
    final textScope = _texts();
    return switch (channel) {
      WebworkOutputChannel.scripts => textScope.text(
        'output.scriptsOption.label',
      ),
      WebworkOutputChannel.webwork => textScope.text(
        'output.webworkOption.label',
      ),
      WebworkOutputChannel.sync => textScope.text('output.syncOption.label'),
      WebworkOutputChannel.aiTransport => textScope.text(
        'output.aiTransportOption.label',
      ),
    };
  }

  static String _levelLabel(TomDiagnosticLevel level) {
    final textScope = _texts();
    return switch (level) {
      TomDiagnosticLevel.error => textScope.text('output.errorOption.label'),
      TomDiagnosticLevel.warn => textScope.text('output.warnOption.label'),
      TomDiagnosticLevel.info => textScope.text('output.infoOption.label'),
      TomDiagnosticLevel.debug => textScope.text('output.debugOption.label'),
    };
  }
}
