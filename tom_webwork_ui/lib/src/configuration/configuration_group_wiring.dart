/// The behaviour behind the typed groups of `configuration_groups.dart` and
/// the state lines of the others (D4 §5): each group's adapter between the
/// tiles' document and its controller, the actions, choices, detector and
/// status lines the settings name, and what became of each group's last
/// write.
///
/// A group's document holds only what differs from the defaults, so a value
/// left alone reads as not set and has nothing to reset. Facts a setting is
/// shown by (`available.<x>`) and the outcome of the last write
/// (`report.<x>`) are part of the document too: the tiles evaluate
/// `visibleWhen` against them. An adapter never throws: a value it cannot
/// take is refused, the reason goes to the group's state line, and the tile
/// reads back the value in effect.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show BuildContext;
import 'package:tom_basics/diagnostics.dart' show TomDiagnosticLevel;
import 'package:tom_core_storage/tom_core_storage.dart'
    show TomBackoffPolicy, TomCacheSettings;
import 'package:tom_core_sync/tom_core_sync.dart' show TomSyncDirection;
import 'package:tom_configuration_ui/tom_configuration_ui.dart'
    show ForgePathPicker;
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_llm/tom_llm.dart' show LlmNodeResolution;
import 'package:tom_tool_installer_ui/tom_tool_installer_ui.dart'
    show agentSdkNodeFindingsText;
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_scripts/tom_webwork_scripts.dart'
    show webworkAgentResidualRiskStatement;

import '../ai/audit_viewer.dart';
import '../content/attachment.dart' show webworkUiScope;
import '../shell/app_state.dart';
import '../shell/shell_actions.dart' show WebworkExecutablePicker;
import 'settings_binding.dart';

/// The document keys of the groups this file adapts.
abstract final class WebworkConfigurationGroupKeys {
  static const sync = 'sync';
  static const ai = 'ai';
  static const scripting = 'scripting';
  static const agentTools = 'agentTools';
  static const aiTrail = 'aiTrail';
  static const logs = 'logs';
  static const cache = 'cache';
}

/// What became of each group's last write: landed, applied but not saved,
/// or refused with a reason.
class _Outcomes extends ChangeNotifier {
  final Map<String, bool> _saved = {};
  final Map<String, ForgeText> _refused = {};

  bool unsaved(String group) => _saved[group] == false;

  ForgeText? refusal(String group) => _refused[group];

  void saved(String group, bool landed) {
    _refused.remove(group);
    if (_saved[group] == landed) return;
    _saved[group] = landed;
    notifyListeners();
  }

  void refuse(String group, ForgeText reason) {
    _refused[group] = reason;
    notifyListeners();
  }

  void clearRefusal(String group) {
    if (_refused.remove(group) != null) notifyListeners();
  }
}

/// Announces a change no controller announces.
class _Touch extends ChangeNotifier {
  void touch() => notifyListeners();
}

/// A stream of [now] each time [source] changes, starting with the current
/// answer when it gains its first listener. A broadcast one (WONEPRPD20):
/// cancelling it never waits on a source that is gone.
Stream<ForgeStatusInfo> _follow(
  Listenable source,
  ForgeStatusInfo Function() now,
) {
  late final StreamController<ForgeStatusInfo> controller;
  void tell() {
    if (!controller.isClosed) controller.add(now());
  }

  controller = StreamController<ForgeStatusInfo>.broadcast(
    onListen: () {
      source.addListener(tell);
      tell();
    },
    onCancel: () => source.removeListener(tell),
  );
  return controller.stream;
}

/// A byte count as a person reads one.
String webworkCacheSize(int bytes) {
  const mebibyte = 1 << 20;
  if (bytes >= 1 << 30) return '${(bytes / (1 << 30)).toStringAsFixed(1)} GiB';
  if (bytes >= mebibyte) return '${(bytes / mebibyte).toStringAsFixed(1)} MiB';
  if (bytes >= 1 << 10) return '${(bytes / (1 << 10)).toStringAsFixed(1)} KiB';
  return '$bytes B';
}

/// Whether [locator] names a plaintext bundle — a folder bundle or a ZIP
/// bundle, the forms D28 §10 says a reader of the remote can read.
///
/// False for a KDBX container, and false for a locator that names no
/// document format at all: a target is a locator **prefix**, and a prefix
/// such as `github:acme/docs/` covers documents of every form, so nothing
/// true can be said about it until a document is named.
bool webworkIsPlaintextSyncTarget(String locator) {
  try {
    return !WebworkDocumentFormat.fromLocator(locator).isEncrypted;
  } on FormatException {
    return false;
  }
}

Map<String, Object?> _map(Object? value) =>
    value is Map ? Map<String, Object?>.from(value) : const {};

int? _int(Object? value) => value is int ? value : null;

/// The adapters and hooks of Webwork's typed groups over the app state.
class WebworkConfigurationGroups {
  WebworkConfigurationGroups(this.app);

  final WebworkAppState app;

  final _Outcomes _outcomes = _Outcomes();

  /// Changes of state the tiles read that no controller announces: a log
  /// level set, a cache emptied.
  final _Touch _local = _Touch();

  /// The panel the tiles are drawn in, for the hooks that open a dialog or
  /// a picker (set while the panel is built).
  BuildContext? panelContext;

  ForgeTextScope get _textScope => ForgeTextScope(webworkUiScope());

  void _touched() => _local.touch();

  // ── Outcomes of the groups adapted elsewhere ──────────────────────────────

  /// Records that [group]'s write landed or did not.
  void recordSaved(String group, bool landed) => _outcomes.saved(group, landed);

  /// Whether [group]'s last write did not reach where it is kept.
  bool isUnsaved(String group) => _outcomes.unsaved(group);

  /// The outcomes, for the adapters' `changes`.
  Listenable get outcomes => _outcomes;

  /// A state line that reports only a write of [group] that did not land:
  /// [message] then, nothing otherwise (its setting is shown only then).
  ForgeSettingStatusProvider unsavedStatus(
    String id,
    String group,
    ForgeText message,
  ) => _status(
    id,
    _outcomes,
    () => _outcomes.unsaved(group)
        ? ForgeStatusInfo(level: ForgeStatusLevel.warning, message: message)
        : const ForgeStatusInfo(level: ForgeStatusLevel.ok),
  );

  /// A status provider that answers [now], again whenever [source] changes.
  ForgeSettingStatusProvider followedStatus(
    String id,
    Listenable source,
    ForgeStatusInfo Function() now,
  ) => _status(id, source, now);

  // ── Adapters ──────────────────────────────────────────────────────────────

  /// The user binding's typed groups.
  Map<String, WebworkSettingsGroupAdapter> get userAdapters => {
    WebworkConfigurationGroupKeys.sync: WebworkSettingsGroupAdapter(
      read: _readSync,
      write: _writeSync,
      changes: Listenable.merge([app.sync, _outcomes]),
    ),
    WebworkConfigurationGroupKeys.ai: WebworkSettingsGroupAdapter(
      read: _readAi,
      write: _writeAi,
      changes: Listenable.merge([app.ai, _outcomes]),
    ),
    WebworkConfigurationGroupKeys.scripting: WebworkSettingsGroupAdapter(
      read: _readScripting,
      write: _writeScripting,
      changes: Listenable.merge([app.scripts, _outcomes]),
    ),
    WebworkConfigurationGroupKeys.agentTools: WebworkSettingsGroupAdapter(
      read: _readAgentTools,
      write: _writeAgentTools,
      changes: Listenable.merge([app.ai, _outcomes]),
    ),
  };

  /// The device binding's typed groups.
  Map<String, WebworkSettingsGroupAdapter> get deviceAdapters => {
    WebworkConfigurationGroupKeys.aiTrail: WebworkSettingsGroupAdapter(
      read: _readAiTrail,
      write: _writeAiTrail,
      changes: Listenable.merge([app.aiTrail, _outcomes]),
    ),
    WebworkConfigurationGroupKeys.logs: WebworkSettingsGroupAdapter(
      read: _readLogs,
      write: _writeLogs,
      changes: Listenable.merge([_local, _outcomes]),
    ),
    WebworkConfigurationGroupKeys.cache: WebworkSettingsGroupAdapter(
      read: _readCache,
      write: _writeCache,
      changes: Listenable.merge([?app.cache, _local, _outcomes]),
    ),
  };

  // Sync ----------------------------------------------------------------------

  Map<String, Object?> _readSync() {
    final settings = app.sync.settings;
    final backoff = settings.backoff;
    const defaults = TomBackoffPolicy.defaults;
    return {
      if (!settings.enabled) 'enabled': false,
      if (settings.requestedPollInterval !=
          WebworkSyncSettings.defaults.requestedPollInterval)
        'pollInterval': settings.requestedPollInterval.inSeconds,
      if (settings.targets.isNotEmpty) 'targets': [...settings.targets]..sort(),
      if (settings.directions.isNotEmpty)
        'directions': {
          for (final entry in settings.directions.entries)
            entry.key: entry.value.name,
        },
      if (!backoff.isDefault)
        'backoff': {
          if (backoff.throttleFallback != defaults.throttleFallback)
            'throttle': backoff.throttleFallback.inSeconds,
          if (backoff.blockFallback != defaults.blockFallback)
            'block': backoff.blockFallback.inSeconds,
          if (backoff.jitterPercent != defaults.jitterPercent)
            'jitter': backoff.jitterPercent,
        },
      // Without a sync target the controls are absent, not dead.
      'available': {'sync': app.sync.isSyncing},
    };
  }

  Future<void> _writeSync(Map<String, Object?>? document) async {
    final doc = document ?? const {};
    const defaults = TomBackoffPolicy.defaults;
    final raw = _map(doc['backoff']);
    final backoff = TomBackoffPolicy(
      throttleFallback: Duration(
        seconds: _int(raw['throttle']) ?? defaults.throttleFallback.inSeconds,
      ),
      blockFallback: Duration(
        seconds: _int(raw['block']) ?? defaults.blockFallback.inSeconds,
      ),
      jitterPercent: _int(raw['jitter']) ?? defaults.jitterPercent,
    );
    if (backoff.problem != null) {
      // The tiles check each value on its own; the one rule across two of
      // them is the block wait not being shorter than the throttle wait.
      _outcomes.refuse(
        WebworkConfigurationGroupKeys.sync,
        const ForgeText.id(
          'configuration.webworkSyncPanel.backoffShortMessage.text',
        ),
      );
      return;
    }
    _outcomes.clearRefusal(WebworkConfigurationGroupKeys.sync);
    final directions = <String, TomSyncDirection>{
      for (final MapEntry(:key, :value) in _map(doc['directions']).entries)
        if (TomSyncDirection.values.asNameMap()[value] case final direction?
            when direction != TomSyncDirection.twoWay)
          key: direction,
    };
    final targets = doc['targets'];
    app.sync.applySettings(
      app.sync.settings.copyWith(
        enabled: doc['enabled'] as bool? ?? true,
        pollInterval: Duration(
          seconds:
              _int(doc['pollInterval']) ??
              WebworkSyncSettings.defaults.requestedPollInterval.inSeconds,
        ),
        targets: {
          if (targets is List)
            for (final target in targets)
              if (target is String && target.trim().isNotEmpty) target.trim(),
        },
        directions: directions,
        backoff: backoff,
      ),
    );
  }

  ForgeStatusInfo _syncState() {
    final textScope = _textScope;
    final sync = app.sync;
    final settings = sync.settings;
    final items = <ForgeStatusItem>[
      if (settings.pollIntervalWasClamped)
        ForgeStatusItem(
          level: ForgeStatusLevel.info,
          text: textScope.text(
            'configuration.webworkSyncPanel.clampedMessage.text',
            params: {
              'floor': WebworkSyncSettings.minPollInterval.inSeconds,
              'seconds': settings.pollInterval.inSeconds,
            },
          ),
        ),
      if (settings.relayAccount case final account?)
        ForgeStatusItem(
          level: ForgeStatusLevel.info,
          text: textScope.text(
            'configuration.webworkSyncPanel.relayMessage.text',
            params: {'account': account},
          ),
        ),
      ..._outcomeItems(
        WebworkConfigurationGroupKeys.sync,
        unsaved: sync.settingsPersisted == false,
        unsavedText: textScope.text(
          'configuration.webworkSyncPanel.unsavedMessage.text',
        ),
      ),
    ];
    final ForgeText message;
    if (!sync.isSyncing) {
      message = const ForgeText.id(
        'configuration.webworkSyncPanel.noTargetMessage.text',
      );
    } else if (settings.enabled) {
      message = ForgeText.id(
        'configuration.webworkSyncPanel.pollingMessage.text',
        params: {'seconds': settings.pollInterval.inSeconds},
      );
    } else {
      message = const ForgeText.id(
        'configuration.webworkSyncPanel.manualMessage.text',
      );
    }
    return ForgeStatusInfo(
      level: _worst(items, ForgeStatusLevel.ok),
      message: message,
      items: items,
    );
  }

  // AI ------------------------------------------------------------------------

  Map<String, Object?> _readAi() {
    final settings = app.ai.settings;
    return {
      if (!settings.enabled) 'enabled': false,
      if (settings.semanticSearch) 'semanticSearch': true,
      if (settings.folderEnabled.isNotEmpty)
        'folders': {
          for (final entry in settings.folderEnabled.entries)
            entry.key: entry.value ? 'on' : 'off',
        },
      'hostedWorkspace': ?settings.hostedWorkspace,
      'nodePath': ?settings.nodePath,
      'available': {'node': app.ai.discoverNode != null},
    };
  }

  Future<void> _writeAi(Map<String, Object?>? document) async {
    final doc = document ?? const {};
    final pinned = (doc['hostedWorkspace'] as String? ?? '').trim();
    final node = (doc['nodePath'] as String? ?? '').trim();
    app.ai.applySettings(
      WebworkAiSettings(
        enabled: doc['enabled'] as bool? ?? true,
        semanticSearch: doc['semanticSearch'] as bool? ?? false,
        folderEnabled: {
          for (final MapEntry(:key, :value) in _map(doc['folders']).entries)
            if (value == 'on' || value == 'off') key: value == 'on',
        },
        hostedWorkspace: pinned.isEmpty ? null : pinned,
        nodePath: node.isEmpty ? null : node,
      ),
    );
  }

  /// The identities answering, deduplicated, and a pin nothing answers to:
  /// kept and shown as such, since settings are often edited with the editor
  /// closed (D13 §2.3).
  Future<List<ForgeSettingChoice>> _aiWindows(ForgeSettingContext _) async {
    final pinned = app.ai.settings.hostedWorkspace;
    // Two windows on one workspace answer identically (D13 §2.3) and a pin
    // cannot tell them apart: one choice, naming both ports.
    final ports = <String, List<int>>{};
    for (final candidate in app.ai.candidates ?? const []) {
      (ports[candidate.identity] ??= []).add(candidate.port);
    }
    return [
      for (final MapEntry(key: identity, value: found)
          in ports.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
        ForgeSettingChoice(
          identity,
          found.length == 1
              ? ForgeText.id(
                  'configuration.webworkAiPanel.portMessage.text',
                  params: {'workspace': identity, 'port': found.single},
                )
              : ForgeText.id(
                  'configuration.webworkAiPanel.portsMessage.text',
                  params: {'workspace': identity, 'ports': found..sort()},
                ),
        ),
      if (pinned != null && !ports.containsKey(pinned))
        ForgeSettingChoice(
          pinned,
          ForgeText.id(
            'configuration.webworkAiPanel.staleChoiceMessage.text',
            params: {'workspace': pinned},
          ),
        ),
    ];
  }

  ForgeStatusInfo _aiState() {
    final textScope = _textScope;
    final ai = app.ai;
    final pinned = ai.settings.hostedWorkspace;
    final candidates = ai.candidates;
    final offered = {for (final c in candidates ?? const []) c.identity};
    final node = ai.nodeDiscovery;
    final items = <ForgeStatusItem>[
      if (pinned != null && candidates != null && !offered.contains(pinned))
        ForgeStatusItem(
          level: ForgeStatusLevel.warning,
          text: textScope.text(
            'configuration.webworkAiPanel.staleMessage.text',
            params: {'workspace': pinned},
          ),
        ),
      if (ai.discoverNode != null && node != null)
        ForgeStatusItem(
          level: node.found ? ForgeStatusLevel.ok : ForgeStatusLevel.warning,
          text: node.found
              ? textScope.text(
                  'configuration.webworkAiPanel.nodeFoundMessage.text',
                )
              : textScope.text(
                  'configuration.webworkAiPanel.nodeMissingMessage.text',
                  params: {'floor': node.floor},
                ),
          detail: agentSdkNodeFindingsText(node.findings, node.floor),
        ),
      ..._outcomeItems(
        WebworkConfigurationGroupKeys.ai,
        unsaved: ai.settingsPersisted == false,
        unsavedText: textScope.text(
          'configuration.webworkAiPanel.unsavedMessage.text',
        ),
      ),
    ];
    if (ai.isDiscovering) {
      return ForgeStatusInfo(
        level: ForgeStatusLevel.info,
        message: const ForgeText.id(
          'configuration.webworkAiPanel.scanningMessage.text',
        ),
        items: items,
      );
    }
    final ForgeText? message;
    var level = ForgeStatusLevel.ok;
    if (candidates == null) {
      // Looked for on request: a scan probes local ports, which is the
      // user's to start.
      message = const ForgeText.id(
        'configuration.webworkAiPanel.notScannedMessage.text',
      );
      level = ForgeStatusLevel.info;
    } else if (offered.isEmpty) {
      message = const ForgeText.id(
        'configuration.webworkAiPanel.noWindowMessage.text',
      );
      level = ForgeStatusLevel.warning;
    } else if (offered.length == 1) {
      message = const ForgeText.id(
        'configuration.webworkAiPanel.oneWindowMessage.text',
      );
    } else {
      message = ForgeText.id(
        'configuration.webworkAiPanel.windowsMessage.text',
        params: {'count': offered.length},
      );
    }
    return ForgeStatusInfo(
      level: _worst(items, level),
      message: message,
      items: items,
    );
  }

  ForgeDetectedCandidate _nodeCandidate(LlmNodeResolution found) => found.found
      ? ForgeDetectedCandidate(
          value: found.executable!,
          level: ForgeStatusLevel.ok,
          version: found.version,
          reason: agentSdkNodeFindingsText(found.findings, found.floor),
        )
      : ForgeDetectedCandidate.missing(
          reason: agentSdkNodeFindingsText(found.findings, found.floor),
          message: ForgeText.id(
            'configuration.webworkAiPanel.nodeMissingMessage.text',
            params: {'floor': found.floor},
          ),
        );

  Future<LlmNodeResolution?> _discoverNode(String? path) async {
    final discover = app.ai.discoverNode;
    if (discover == null) return null;
    try {
      return await discover(app.ai.settings.copyWith(nodePath: path));
    } on Object {
      return null;
    }
  }

  // Scripting -----------------------------------------------------------------

  Map<String, Object?> _readScripting() {
    final set = app.scripts.settings;
    return {
      for (final profile in ScriptProfile.values)
        if (_profileDocument(profile, set.forProfile(profile)) case final doc
            when doc.isNotEmpty)
          profile.name: doc,
    };
  }

  Map<String, Object?> _profileDocument(
    ScriptProfile profile,
    WebworkScriptPermissionsNarrowing narrowing,
  ) {
    final defaults = ScriptPermissions.defaultsFor(profile);
    final effective = defaults.narrowedBy(narrowing);
    return {
      for (final name in ScriptPermissions.capabilityNames)
        if (defaults.capability(name) && !effective.capability(name))
          name: false,
      if (effective.timeout < defaults.timeout)
        'timeout': effective.timeout.inSeconds,
    };
  }

  Future<void> _writeScripting(Map<String, Object?>? document) async {
    var set = ScriptingPermissionSet.empty;
    for (final profile in ScriptProfile.values) {
      final doc = _map(document?[profile.name]);
      final defaults = ScriptPermissions.defaultsFor(profile);
      // Only what a profile has can be withheld; nothing can be added.
      bool? withheld(String name) =>
          defaults.capability(name) && doc[name] == false ? false : null;
      final seconds = _int(doc['timeout']);
      final timeout = seconds != null && seconds < defaults.timeout.inSeconds
          ? Duration(seconds: seconds)
          : null;
      final dcli = withheld('dcliBridges');
      final agents = withheld('agentsApi');
      final save = withheld('allowSave');
      // A profile that withholds nothing states nothing.
      if (dcli == null && agents == null && save == null && timeout == null) {
        continue;
      }
      set = set.withProfile(
        profile,
        WebworkScriptPermissionsNarrowing(
          dcliBridges: dcli,
          agentsApi: agents,
          allowSave: save,
          timeout: timeout,
        ),
      );
    }
    app.scripts.applySettings(set);
  }

  ForgeStatusInfo _scriptingState() {
    final textScope = _textScope;
    final items = _outcomeItems(
      WebworkConfigurationGroupKeys.scripting,
      unsaved: app.scripts.settingsPersisted == false,
      unsavedText: textScope.text(
        'configuration.webworkScriptingPanel.unsavedMessage.text',
      ),
    );
    return ForgeStatusInfo(
      level: _worst(items, ForgeStatusLevel.info),
      message: const ForgeText.id(
        'configuration.webworkScriptingPanel.explainMessage.text',
      ),
      items: items,
    );
  }

  // Agent tools ---------------------------------------------------------------

  Map<String, Object?> _readAgentTools() {
    final settings = app.ai.agentToolSettings;
    const defaults = WebworkAgentToolSettings.defaults;
    final types = settings.defaultScope.allowedTypes;
    return {
      if (!settings.enabled) 'enabled': false,
      if (!settings.defaultScope.allowWrite) 'allowWrite': false,
      if (types != null)
        'allowedTypes': [
          for (final type in WebworkAgentDefaultScope.nameableTypes)
            if (types.contains(type)) type.name,
        ],
      if (settings.scriptStepBudget != defaults.scriptStepBudget)
        'scriptSteps': settings.scriptStepBudget,
      if (settings.scriptTimeBudget != defaults.scriptTimeBudget)
        'scriptSeconds': settings.scriptTimeBudget.inSeconds,
      if (settings.auditRetention != defaults.auditRetention)
        'auditDays': settings.auditRetention.inDays,
      'available': {'scripts': app.scripts.isAvailable},
    };
  }

  Future<void> _writeAgentTools(Map<String, Object?>? document) async {
    final doc = document ?? const {};
    const defaults = WebworkAgentToolSettings.defaults;
    final nameable = WebworkAgentDefaultScope.nameableTypes;
    final raw = doc['allowedTypes'];
    final named = raw is List ? raw.whereType<String>().toSet() : null;
    final types = named == null
        ? null
        : {
            for (final type in nameable)
              if (named.contains(type.name)) type,
          };
    if (types != null && types.isEmpty) {
      // A scope that admits nothing refuses every call (D31 gate 3).
      _outcomes.refuse(
        WebworkConfigurationGroupKeys.agentTools,
        const ForgeText.id(
          'configuration.webworkAgentToolsPanel.noTypesMessage.text',
        ),
      );
      return;
    }
    _outcomes.clearRefusal(WebworkConfigurationGroupKeys.agentTools);
    final current = app.ai.agentToolSettings;
    app.ai.applyAgentToolSettings(
      current.copyWith(
        enabled: doc['enabled'] as bool? ?? true,
        defaultScope: WebworkAgentDefaultScope(
          allowWrite: doc['allowWrite'] as bool? ?? true,
          // Every nameable kind is no restriction at all, which also admits a
          // kind this build does not know.
          allowedTypes: types == null || nameable.every(types.contains)
              ? null
              : types,
        ),
        scriptStepBudget: _int(doc['scriptSteps']) ?? defaults.scriptStepBudget,
        scriptTimeBudget: Duration(
          seconds:
              _int(doc['scriptSeconds']) ?? defaults.scriptTimeBudget.inSeconds,
        ),
        auditRetention: Duration(
          days: _int(doc['auditDays']) ?? defaults.auditRetention.inDays,
        ),
      ),
    );
  }

  ForgeStatusInfo _agentToolsState() {
    final textScope = _textScope;
    final items = _outcomeItems(
      WebworkConfigurationGroupKeys.agentTools,
      unsaved: app.ai.agentToolSettingsPersisted == false,
      unsavedText: textScope.text(
        'configuration.webworkAgentToolsPanel.unsavedMessage.text',
      ),
    );
    return ForgeStatusInfo(
      level: _worst(items, ForgeStatusLevel.info),
      message: webworkAgentResidualRiskStatement,
      items: items,
    );
  }

  // AI trail ------------------------------------------------------------------

  Map<String, Object?> _readAiTrail() {
    final trail = app.aiTrail;
    return {
      if (!trail.autoOpen) 'autoOpen': false,
      'directory': ?trail.directory?.setting,
      'available': {'directory': trail.applyDirectory != null},
    };
  }

  Future<void> _writeAiTrail(Map<String, Object?>? document) async {
    final doc = document ?? const {};
    final trail = app.aiTrail;
    var landed = true;
    final autoOpen = doc['autoOpen'] as bool? ?? true;
    if (autoOpen != trail.autoOpen) {
      landed = await trail.applyAutoOpen(autoOpen) && landed;
    }
    final typed = (doc['directory'] as String? ?? '').trim();
    final path = typed.isEmpty ? null : typed;
    if (trail.applyDirectory case final apply?
        when path != trail.directory?.setting) {
      landed = await apply(path) && landed;
    }
    _outcomes.saved(WebworkConfigurationGroupKeys.aiTrail, landed);
  }

  ForgeStatusInfo _aiTrailState() {
    final textScope = _textScope;
    final directory = app.aiTrail.directory;
    final items = _outcomeItems(
      WebworkConfigurationGroupKeys.aiTrail,
      unsavedText: textScope.text(
        'configuration.webworkAiTrailPanel.unsavedMessage.text',
      ),
    );
    return ForgeStatusInfo(
      level: _worst(items, ForgeStatusLevel.info),
      message: directory == null
          ? null
          : ForgeText.id(
              'configuration.webworkAiTrailPanel.directoryMessage.text',
              params: {'path': directory.path, 'reason': directory.reason},
            ),
      items: items,
    );
  }

  // Log -----------------------------------------------------------------------

  Map<String, Object?> _readLogs() {
    final log = app.diagnosticsLog;
    return {
      if (log != null && log.level != TomDiagnosticLevel.info)
        'level': log.level.name,
    };
  }

  Future<void> _writeLogs(Map<String, Object?>? document) async {
    final log = app.diagnosticsLog;
    if (log == null) return;
    final level =
        TomDiagnosticLevel.values.asNameMap()[document?['level']] ??
        TomDiagnosticLevel.info;
    if (level == log.level) return;
    final landed = await log.setLevel(level);
    _outcomes.saved(WebworkConfigurationGroupKeys.logs, landed);
    _touched();
  }

  ForgeStatusInfo _logsState() {
    final textScope = _textScope;
    final log = app.diagnosticsLog;
    if (log == null) return ForgeStatusInfo.unknown;
    final items = _outcomeItems(
      WebworkConfigurationGroupKeys.logs,
      unsavedText: textScope.text(
        'configuration.webworkLogsPanel.unsavedMessage.text',
      ),
    );
    final failure = log.failure;
    return ForgeStatusInfo(
      level: failure != null
          ? ForgeStatusLevel.error
          : _worst(items, ForgeStatusLevel.ok),
      message: failure != null
          ? ForgeText.id(
              'configuration.webworkLogsPanel.stoppedMessage.text',
              params: {'failure': failure},
            )
          : ForgeText.id(
              'configuration.webworkLogsPanel.whereMessage.text',
              params: {'path': log.path},
            ),
      items: items,
    );
  }

  // Cache ---------------------------------------------------------------------

  Map<String, Object?> _readCache() {
    final cache = app.cache;
    const defaults = TomCacheSettings();
    return {
      if (cache != null && cache.settings.quotaBytes != defaults.quotaBytes)
        'quota': cache.settings.quotaBytes,
      if (cache != null && cache.settings.encrypted) 'encrypted': true,
      'available': {'clear': cache?.clear != null},
    };
  }

  Future<void> _writeCache(Map<String, Object?>? document) async {
    final cache = app.cache;
    if (cache == null) return;
    const defaults = TomCacheSettings();
    final next = cache.settings.copyWith(
      quotaBytes: _int(document?['quota']) ?? defaults.quotaBytes,
      encrypted: document?['encrypted'] as bool? ?? false,
    );
    if (next == cache.settings) return;
    final landed = await cache.apply(next);
    _outcomes.saved(WebworkConfigurationGroupKeys.cache, landed);
    await _measureCache();
  }

  /// What the cache held when last measured; null until a measurement
  /// landed.
  int? _heldBytes;
  Future<void>? _measurement;

  /// Measures what the cache holds, in the background: a followed state
  /// line answers at once ("Measuring…") and follows when the answer lands.
  Future<void> _measureCache() {
    final measure = app.cache?.heldBytes;
    if (measure == null) return Future<void>.value();
    return _measurement ??= measure()
        .then<void>((bytes) => _heldBytes = bytes, onError: (Object _) {})
        .whenComplete(() {
          _measurement = null;
          _touched();
        });
  }

  ForgeStatusInfo _cacheState() {
    final textScope = _textScope;
    final cache = app.cache;
    if (cache == null) return ForgeStatusInfo.unknown;
    final held = _heldBytes;
    final items = <ForgeStatusItem>[
      if (cache.location case final location?)
        ForgeStatusItem(
          level: ForgeStatusLevel.info,
          text: textScope.text(
            'configuration.webworkCachePanel.locationMessage.text',
            params: {'location': location},
          ),
        ),
      ..._outcomeItems(
        WebworkConfigurationGroupKeys.cache,
        unsavedText: textScope.text(
          'configuration.webworkCachePanel.unsavedMessage.text',
        ),
      ),
    ];
    return ForgeStatusInfo(
      level: _worst(items, ForgeStatusLevel.ok),
      message: held == null
          ? const ForgeText.id(
              'configuration.webworkCachePanel.measuringMessage.text',
            )
          : ForgeText.id(
              'configuration.webworkCachePanel.heldMessage.text',
              params: {
                'held': webworkCacheSize(held),
                'limit': webworkCacheSize(cache.settings.quotaBytes),
              },
            ),
      items: items,
    );
  }

  // Shared --------------------------------------------------------------------

  /// The lines of [group]'s last write: refused (with the reason) or applied
  /// but not saved.
  List<ForgeStatusItem> _outcomeItems(
    String group, {
    bool unsaved = false,
    required String unsavedText,
  }) {
    final textScope = _textScope;
    return [
      if (_outcomes.refusal(group) case final reason?)
        ForgeStatusItem(
          level: ForgeStatusLevel.error,
          text: textScope.resolve(reason),
        ),
      if (unsaved || _outcomes.unsaved(group))
        ForgeStatusItem(level: ForgeStatusLevel.warning, text: unsavedText),
    ];
  }

  static ForgeStatusLevel _worst(
    List<ForgeStatusItem> items,
    ForgeStatusLevel base,
  ) {
    if (items.any((item) => item.level == ForgeStatusLevel.error)) {
      return ForgeStatusLevel.error;
    }
    if (items.any((item) => item.level == ForgeStatusLevel.warning)) {
      return ForgeStatusLevel.warning;
    }
    return base;
  }

  // ── Hooks ─────────────────────────────────────────────────────────────────

  ForgeCallbackStatusProvider _status(
    String id,
    Listenable source,
    ForgeStatusInfo Function() now,
  ) => ForgeCallbackStatusProvider(
    id: id,
    onCurrent: (_) async => now(),
    onWatch: (_) => _follow(source, now),
  );

  /// The id of the advice under the sync targets' field
  /// ([ForgeSetting.advisor]).
  static const _plaintextTargetAdvisorId = 'webwork.sync.plaintextTarget';

  /// D28 §10, said while a target is typed: sync encrypts nothing, so a
  /// plaintext bundle on a remote is as private as the remote. A warning
  /// when the locator being typed (`context.key`) names a folder or ZIP
  /// bundle; nothing for a `.webwork.kdbx` container, whose stored bytes are
  /// ciphertext, or for a prefix that names no document form.
  ForgeStatusInfo? _advisePlaintextTarget(ForgeSettingContext context) {
    final locator = context.key?.trim() ?? '';
    if (!webworkIsPlaintextSyncTarget(locator)) return null;
    return ForgeStatusInfo(
      level: ForgeStatusLevel.warning,
      message: ForgeText.id(
        'configuration.webworkSyncPanel.plaintextTargetMessage.text',
        params: {'target': locator},
      ),
    );
  }

  /// The actions, choices, detector, status lines and advice the typed
  /// groups name.
  ForgeSettingHooks hooks() => ForgeSettingHooks(
    advisors: [
      ForgeCallbackAdvisor(
        id: _plaintextTargetAdvisorId,
        onAdvise: (context, _) => _advisePlaintextTarget(context),
      ),
    ],
    statuses: [
      _status(
        'webwork.sync.state',
        Listenable.merge([app.sync, app.workspace, _outcomes]),
        _syncState,
      ),
      _status(
        'webwork.ai.state',
        Listenable.merge([app.ai, _outcomes]),
        _aiState,
      ),
      _status(
        'webwork.scripting.state',
        Listenable.merge([app.scripts, _outcomes]),
        _scriptingState,
      ),
      _status(
        'webwork.agentTools.state',
        Listenable.merge([app.ai, _outcomes]),
        _agentToolsState,
      ),
      _status(
        'webwork.aiTrail.state',
        Listenable.merge([app.aiTrail, _outcomes]),
        _aiTrailState,
      ),
      _status(
        'webwork.logs.state',
        Listenable.merge([_local, _outcomes]),
        _logsState,
      ),
      ForgeCallbackStatusProvider(
        id: 'webwork.cache.state',
        onCurrent: (_) async {
          await _measureCache();
          return _cacheState();
        },
        onWatch: (_) {
          // Measured when the tile appears, and again after a change of the
          // cache (a new limit, emptied); after the build that asked.
          scheduleMicrotask(() => unawaited(_measureCache()));
          return _follow(Listenable.merge([?app.cache, _local, _outcomes]), () {
            return _cacheState();
          });
        },
      ),
    ],
    choices: [
      ForgeCallbackChoicesProvider(
        id: 'webwork.ai.windows',
        onChoices: _aiWindows,
        // Read again after a scan, or when the pin changes.
        changes: _aiChanges.stream,
      ),
    ],
    detectors: [
      ForgeCallbackDetector(
        id: 'webwork.ai.node',
        onCheck: (context, value, hints) async {
          final found = await _discoverNode(
            value.trim().isEmpty ? null : value,
          );
          return found == null
              ? const ForgeDetectedCandidate.missing()
              : _nodeCandidate(found);
        },
        onDetect: (context, hints) async {
          final found = await _discoverNode(null);
          return found == null ? const [] : [_nodeCandidate(found)];
        },
      ),
    ],
    actions: [
      ForgeCallbackAction(
        id: 'webwork.ai.rescan',
        label: const ForgeText.id(
          'configuration.webworkAiPanel.rescanMessage.text',
        ),
        onRun: (_) async {
          await app.ai.refreshWorkspaces();
          return const ForgeActionResult.success(refresh: true);
        },
      ),
      ForgeCallbackAction(
        id: 'webwork.agentTools.viewAudit',
        label: const ForgeText.id(
          'configuration.webworkAgentToolsPanel.viewAuditButton.label',
        ),
        onRun: (_) async {
          final context = panelContext;
          if (context == null || !context.mounted) {
            return const ForgeActionResult.cancelled();
          }
          await showWebworkAuditViewer(context, app.audit);
          return const ForgeActionResult.success();
        },
      ),
      ForgeCallbackAction(
        id: 'webwork.logs.reveal',
        label: const ForgeText.id(
          'configuration.webworkLogsPanel.revealButton.label',
        ),
        onRun: (_) async {
          await app.diagnosticsLog?.reveal();
          return const ForgeActionResult.success();
        },
      ),
      ForgeCallbackAction(
        id: 'webwork.cache.clear',
        label: const ForgeText.id(
          'configuration.webworkCachePanel.clearButton.label',
        ),
        onRun: (_) async {
          await app.cache?.clearCache();
          await _measureCache();
          return const ForgeActionResult.success(
            message: ForgeText.id(
              'configuration.webworkCachePanel.clearedMessage.text',
            ),
          );
        },
      ),
      ForgeCallbackAction(
        id: 'webwork.layout.reset',
        label: const ForgeText.id(
          'configuration.webworkLayoutPanel.resetButton.label',
        ),
        onRun: (_) async {
          final keeps = app.layoutPersistence.clear != null;
          app.aiTrail.resetLayout();
          // Every area's panels go back to their defaults too.
          app.areaLayout.resetLayout();
          final cleared = await app.layoutPersistence.reset();
          return ForgeActionResult.success(
            message: !keeps
                ? const ForgeText.id(
                    'configuration.webworkLayoutPanel.resetSessionMessage.text',
                  )
                : cleared
                ? const ForgeText.id(
                    'configuration.webworkLayoutPanel.resetDoneMessage.text',
                  )
                : const ForgeText.id(
                    'configuration.webworkLayoutPanel.resetUnsavedMessage.text',
                  ),
          );
        },
      ),
    ],
  );

  /// The host's executable picker, for every file path and tool path of
  /// Webwork's configuration (the AI tile's Node.js path); null when the
  /// host has none (the paths stay typeable). It picks no folder: the panel
  /// offers it only where [canPickPath] says so.
  ForgePathPicker? get filePathPicker {
    final actions = app.actions;
    if (actions is! WebworkExecutablePicker) return null;
    final picker = actions as WebworkExecutablePicker;
    return (setting, current) async {
      final context = panelContext;
      if (context == null || !context.mounted) return null;
      return picker.pickExecutable(context);
    };
  }

  /// Which path settings [filePathPicker] picks for: file paths only, since
  /// the host's picker is an executable picker and the desktop root has no
  /// folder dialog (a folder path such as the AI trail's directory is
  /// typed).
  static bool canPickPath(ForgePathSetting setting) =>
      setting.pathKind == ForgePathKind.file;

  /// The AI controller's changes, for the window choices.
  late final StreamController<void> _aiChanges = () {
    final controller = StreamController<void>.broadcast();
    void tell() {
      if (!controller.isClosed) controller.add(null);
    }

    controller.onListen = () => app.ai.addListener(tell);
    controller.onCancel = () => app.ai.removeListener(tell);
    return controller;
  }();

  void dispose() {
    unawaited(_aiChanges.close());
    _outcomes.dispose();
    _local.dispose();
  }
}
