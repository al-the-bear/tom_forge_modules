/// The bottom panel's Output tab (D4 §2.11): Tom Forge's `ForgeOutputView`
/// over the session's text in four channels — Webwork (the session's
/// diagnostics, filtered by level and operation), Sync and AI transport
/// (narrower views of it), and Scripts (the runs' transcripts). Each is a
/// [ForgeOutputChannel] that is also a [ForgeOutputPresentation]: read-only
/// (the owner's record, no *Clear*), copyable, appending as new text arrives,
/// bounded by the device key `outputBounds` with the line saying from when it
/// holds text, and its own controls in the tool bar. In memory only; wave
/// 1b2 replaces the view with the Tom AI Runtime's.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_basics/diagnostics.dart';
import 'package:tom_forge_core/tom_forge_core.dart'
    show
        ForgeOutputBound,
        ForgeOutputChannel,
        ForgeOutputChannelManager,
        ForgeOutputText,
        OutputMessageType,
        forgeBoundedOutput;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_output_view/tom_forge_output_view.dart'
    show ForgeOutputPresentation, ForgeOutputView;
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

/// The scope the view reads its own words and grades under: its package's,
/// where every Webwork root mounts it.
final ForgeTextScope webworkOutputViewTexts = ForgeTextScope.library(
  'tom_forge_output_view',
);

/// Output's channels, in the order the channel select lists them; the first
/// is the one shown first.
enum WebworkOutputChannel {
  /// The session's diagnostics.
  webwork,

  /// The transcripts of script runs, one entry per run.
  scripts,

  /// The Webwork channel's sync operations.
  sync,

  /// The Webwork channel's AI transport operations.
  aiTransport,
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

/// The device's bound for a channel as the kit's bound.
ForgeOutputBound webworkOutputBound(WebworkOutputBound bound) =>
    ForgeOutputBound(lines: bound.lines, bytes: bound.bytes);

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

/// The name [channel] is listed under in the channel select.
String webworkOutputChannelLabel(WebworkOutputChannel channel) {
  final textScope = _texts();
  return switch (channel) {
    WebworkOutputChannel.webwork => textScope.text(
      'output.webworkOption.label',
    ),
    WebworkOutputChannel.scripts => textScope.text(
      'output.scriptsOption.label',
    ),
    WebworkOutputChannel.sync => textScope.text('output.syncOption.label'),
    WebworkOutputChannel.aiTransport => textScope.text(
      'output.aiTransportOption.label',
    ),
  };
}

/// A channel whose text its owner keeps: the session or the script
/// controller. Nothing appends to it and nothing clears it.
abstract class WebworkOutputPresentedChannel
    implements ForgeOutputChannel, ForgeOutputPresentation {
  WebworkOutputPresentedChannel(this.app, this.kind);

  final WebworkAppState app;

  /// Which of Output's channels it is.
  final WebworkOutputChannel kind;

  @override
  String get name => webworkOutputChannelLabel(kind);

  @override
  bool get readOnly => true;

  /// The device's bound for the channel (`outputBounds`, by channel id).
  ForgeOutputBound get bound =>
      webworkOutputBound(app.device.outputBoundFor(kind.name));

  @override
  void append(String text, {OutputMessageType type = OutputMessageType.info}) =>
      throw UnsupportedError('$name is read-only: its owner keeps its text');

  @override
  void appendLine(
    String line, {
    OutputMessageType type = OutputMessageType.info,
  }) => throw UnsupportedError('$name is read-only: its owner keeps its text');

  @override
  void clear() =>
      throw UnsupportedError('$name is read-only: its owner keeps its text');

  // The bottom panel shows and hides the tab; a channel has no window.
  @override
  void show({bool preserveFocus = true}) {}

  @override
  void hide() {}

  @override
  void dispose() {}
}

/// The Scripts channel: the runs' transcripts.
class WebworkScriptsOutputChannel extends WebworkOutputPresentedChannel {
  WebworkScriptsOutputChannel(WebworkAppState app)
    : super(app, WebworkOutputChannel.scripts);

  @override
  ForgeOutputText get outputText => forgeBoundedOutput(
    webworkScriptChannelLines(app, app.scripts.history),
    bound,
  );

  @override
  Listenable get changes => Listenable.merge([app.scripts, app.device]);

  @override
  List<Widget> buildToolbar(BuildContext context) => const [];
}

/// The Webwork channel, or one of its narrower views (Sync, AI transport):
/// the session's events, filtered by their level and part of their
/// operation's name, with *Open log file* where the root writes one.
class WebworkEventsOutputChannel extends WebworkOutputPresentedChannel {
  WebworkEventsOutputChannel(super.app, super.kind)
    : assert(kind != WebworkOutputChannel.scripts);

  /// The tool bar's controls, for the tests that drive them.
  @visibleForTesting
  static const levelSelectKey = Key('webwork-output-level');
  @visibleForTesting
  static const operationFieldKey = Key('webwork-output-operation');
  @visibleForTesting
  static const openLogKey = Key('webwork-output-open-log');

  /// The least important level shown.
  final ValueNotifier<TomDiagnosticLevel> level = ValueNotifier(
    TomDiagnosticLevel.debug,
  );

  /// Part of the operation's name an event must have; empty: any.
  final TextEditingController operation = TextEditingController();

  @override
  ForgeOutputText get outputText {
    final log = app.diagnostics;
    final events = log is WebworkSessionLog
        ? log.ring.events
        : const <TomDiagnosticEvent>[];
    final part = operation.text.trim();
    return forgeBoundedOutput([
      for (final event in events)
        if (webworkOutputChannelShows(kind, event.operation) &&
            event.level.index <= level.value.index &&
            (part.isEmpty || event.operation.contains(part)))
          (event.at, webworkOutputEventLine(event)),
    ], bound);
  }

  @override
  Listenable get changes {
    final log = app.diagnostics;
    return Listenable.merge([
      app.device,
      level,
      operation,
      if (log is WebworkSessionLog) log,
    ]);
  }

  @override
  List<Widget> buildToolbar(BuildContext context) {
    final textScope = _texts();
    final levelGrade = textScope.auth('output.levelSelect');
    final operationGrade = textScope.auth('output.operationField');
    final openLog = textScope.auth('actions.openLogFileAction');
    final diagnosticsLog = app.diagnosticsLog;
    final style = Theme.of(context).textTheme.bodySmall;
    return [
      ForgeGraded(
        grade: levelGrade,
        child: Tooltip(
          message: textScope.text('output.levelSelect.tooltip'),
          child: DropdownButton<TomDiagnosticLevel>(
            key: levelSelectKey,
            value: level.value,
            isDense: true,
            style: style,
            underline: const SizedBox.shrink(),
            onChanged: !levelGrade.isInteractive
                ? null
                : (next) {
                    // Checked again when it runs, as every element.
                    if (next == null ||
                        !_texts().auth('output.levelSelect').isInteractive) {
                      return;
                    }
                    level.value = next;
                  },
            items: [
              for (final value in TomDiagnosticLevel.values)
                DropdownMenuItem(value: value, child: Text(_levelLabel(value))),
            ],
          ),
        ),
      ),
      const SizedBox(width: 8),
      SizedBox(
        width: 180,
        child: ForgeGraded(
          grade: operationGrade,
          child: TextField(
            key: operationFieldKey,
            controller: operation,
            enabled: operationGrade.isInteractive,
            style: style,
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: textScope.text('output.operationField.hint'),
            ),
          ),
        ),
      ),
      if (diagnosticsLog != null) ...[
        const SizedBox(width: 8),
        ForgeGraded(
          grade: openLog,
          child: TextButton(
            key: openLogKey,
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
            child: Text(
              textScope.text('actions.openLogFileAction.label'),
              style: style,
            ),
          ),
        ),
      ],
    ];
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

  @override
  void dispose() {
    level.dispose();
    operation.dispose();
  }
}

/// Output's four channels, as the view lists them; nothing creates others.
class WebworkOutputChannels implements ForgeOutputChannelManager {
  WebworkOutputChannels(WebworkAppState app)
    : _channels = [
        for (final kind in WebworkOutputChannel.values)
          kind == WebworkOutputChannel.scripts
              ? WebworkScriptsOutputChannel(app)
              : WebworkEventsOutputChannel(app, kind),
      ];

  final List<WebworkOutputPresentedChannel> _channels;

  /// The channel [kind].
  WebworkOutputPresentedChannel of(WebworkOutputChannel kind) =>
      _channels.firstWhere((channel) => channel.kind == kind);

  @override
  ForgeOutputChannel create(String name) => throw UnsupportedError(
    "Output's channels are Webwork's four; $name cannot be added",
  );

  @override
  ForgeOutputChannel? get(String name) =>
      _channels.where((channel) => channel.name == name).firstOrNull;

  @override
  List<ForgeOutputChannel> get channels => List.unmodifiable(_channels);

  void dispose() {
    for (final channel in _channels) {
      channel.dispose();
    }
  }
}

/// The Output view over [app]'s channels.
ForgeOutputView webworkOutputView(WebworkAppState app) => ForgeOutputView(
  channelManager: app.outputChannels,
  textScope: webworkOutputViewTexts,
);
