/// The Webwork keys of the D3 §1.1 **device** settings scope:
/// `device.webwork.yaml`.
///
/// The file itself — plain YAML, never synced, never a secret, an open
/// registry written back whole — is `tom_core_storage`'s [TomDeviceSettings],
/// which also carries the keys every application has: the settings-key handle
/// (D3 §1.4), the log's path and level (§7.1) and the cache's quota and
/// sealing (§3). What follows are the keys only Webwork reads: the layout the
/// shell left, the Workspace browser's state, the AI trail and sessions, the
/// formula backend and the device theme.
library;

import 'package:meta/meta.dart';
import 'package:tom_core_storage/settings.dart';

import 'roaming_preferences.dart';

/// Webwork's keys on the device settings file.
extension WebworkDeviceKeys on TomDeviceSettings {
  /// The conventional file name of the device settings file.
  static const fileName = 'device.webwork.yaml';

  /// D34 §4.5: which formula backend this device evaluates with — a
  /// developer/diagnostic entry, absent (native) unless somebody chose the
  /// interpreter to measure it.
  ///
  /// Device-scoped because the backend is chosen once per **process**, at
  /// composition time (§4.1), from a file read before the first frame; and
  /// because a promotion decision is about a machine's measurements, not about
  /// the user who signs in.
  @visibleForTesting
  static const formulaBackendKey = 'formulaBackend';

  /// D4 §2.1: how wide the side panel was on this device, in logical
  /// pixels, as the shell before the area layout kept it. Read once, when a
  /// layout stored before the area layout is read (it becomes the Documents
  /// area's left panel width), and cleared with the layout; no longer
  /// written.
  @visibleForTesting
  static const sidePanelWidthKey = 'sidePanelWidth';

  /// D4 §2.7: the layout as it was left — the area on show and each area's
  /// panels and sizes (written by the area layout, `tom_area_layout`), and
  /// the editing area: which documents were open, the panes, their
  /// proportions and their tabs — restored on the next start.
  ///
  /// A mapping the shell owns the shape of; this class stores it verbatim, as
  /// it stores every key it does not interpret. Device-scoped as D3 §1.1's
  /// "last-open state": the documents open on one machine say nothing about
  /// what should open on another.
  @visibleForTesting
  static const workspaceLayoutKey = 'workspaceLayout';

  /// D4 §2.1, §2.7: the action bar's order and hidden areas
  /// (`{order, hidden}`), written by the area layout.
  ///
  /// Device-scoped like the rest of the layout, but not one of the
  /// [layoutKeys]: which areas a person keeps on the bar is a preference a
  /// layout reset leaves alone.
  @visibleForTesting
  static const areaBarKey = 'areaBar';

  /// D4 §2.7: the right panel's layout per area (the tab in front, its open
  /// subpanels and their sizes), written by the kit's right panel model under
  /// its store key.
  @visibleForTesting
  static const rightPanelLayoutsKey = 'forge.rightPanel.layouts';

  /// D4 §3.2: the corner the phone overlay cluster sits in on this device —
  /// one of [overlayClusterCorners].
  ///
  /// Device-scoped because it is a fact about a screen: where a thumb rests
  /// is a fact about the hand and the handset, and the same user's tablet has
  /// no cluster at all.
  @visibleForTesting
  static const overlayClusterCornerKey = 'overlayClusterCorner';

  /// The values [overlayClusterCornerKey] may hold.
  @visibleForTesting
  static const overlayClusterCorners = {
    'topLeft',
    'topRight',
    'bottomLeft',
    'bottomRight',
  };

  /// D4 §3.2: whether the phone overlay cluster is a column or a row on this
  /// device — one of [overlayClusterArrangements].
  @visibleForTesting
  static const overlayClusterArrangementKey = 'overlayClusterArrangement';

  /// The values [overlayClusterArrangementKey] may hold.
  @visibleForTesting
  static const overlayClusterArrangements = {'column', 'row'};

  /// D13 §12.5: the AI trail panel's `{open, height}` on this device.
  ///
  /// Device-scoped because a height is a fact about a screen, and one of the [layoutKeys], since the panel is part of the
  /// arrangement a layout reset puts back.
  @visibleForTesting
  static const aiTrailPanelKey = 'aiTrailPanel';

  /// D13 §12.6: the directory the AI sessions' trail files are written to on
  /// this device. Absent means the command line, the working directory or the
  /// app's data directory decides, in that order.
  @visibleForTesting
  static const aiTrailDirectoryKey = 'aiTrailDirectory';

  /// D13 §12.5: whether a starting AI run opens the trail panel on this
  /// device. Absent means yes.
  @visibleForTesting
  static const aiTrailAutoOpenKey = 'aiTrailAutoOpen';

  /// D13 §12.8: the AI sessions the user created on this device, a list of
  /// `{id, name, kind, folder?}` (`LlmSessionRegistry.encode`). Device
  /// scoped because a quest session names a folder on this machine.
  @visibleForTesting
  static const aiSessionsKey = 'aiSessions';

  /// The keys D4 §5's "Reset pane layout" clears: everything the shell writes
  /// as it is arranged, and nothing else on the file.
  @visibleForTesting
  static const layoutKeys = {
    sidePanelWidthKey,
    workspaceLayoutKey,
    rightPanelLayoutsKey,
    overlayClusterCornerKey,
    overlayClusterArrangementKey,
    aiTrailPanelKey,
  };

  /// D4 §2.1, D3 §1.1: per item area, what it gathers — the loaded stores
  /// (the default, absent) or every document of the registered locations
  /// through the device index ([WebworkGatheringMode]); a map of area id to
  /// mode name. Device-scoped: the index it reads is this device's.
  @visibleForTesting
  static const areaGatheringKey = 'areaGathering';

  /// D4 §2.1: the documents opened most recently on this device, newest
  /// first, as locators — the Documents area's empty state lists them.
  /// Device-scoped like the layout: a locator is a place on this machine.
  @visibleForTesting
  static const recentDocumentsKey = 'recentDocuments';

  /// How many [recentDocuments] are kept.
  static const recentDocumentsLimit = 10;

  /// D36 §2.1: the folders registered as Workspace roots on this device, a
  /// list of `{name, path}` mappings.
  ///
  /// Like [workspaceLayoutKey], a value whose shape the owner reads — here
  /// `tom_webwork_workspace` — stored verbatim. Device-scoped because a root
  /// is a path on this machine (D36 §13).
  @visibleForTesting
  static const workspaceRootsKey = 'workspaceRoots';

  /// D36 §2.1: the path of the root the Workspace area showed last.
  @visibleForTesting
  static const workspaceLastRootKey = 'workspaceLastRoot';

  /// D36 §4.5: per root path, the selected filter preset and any unsaved
  /// edit of its rules.
  @visibleForTesting
  static const workspaceFiltersKey = 'workspaceFilters';

  /// D36 §4.3: the user's own filter presets, a list of `{name, rules}`.
  @visibleForTesting
  static const workspacePresetsKey = 'workspacePresets';

  /// D36 §7.5: per todo file, by its absolute path, the board the user made
  /// over it — the kanban section body `{columns: [...]}`. A todo file has no
  /// place for a board of its own, so the board is kept beside it, on the
  /// device that shows it.
  @visibleForTesting
  static const workspaceBoardsKey = 'workspaceBoards';

  /// D4 §5 "Appearance": this device's theme, shadowing the roaming
  /// `preferences.themeMode` (D3 §1.2) while it is stated.
  ///
  /// The one per-device override of a user setting, and therefore — by the
  /// D3 §1.1 rule that the two scopes hold disjoint keys — a key of its own
  /// name rather than `themeMode` repeated here. A dark room is a fact about
  /// a machine; the theme a person prefers everywhere else still roams, and
  /// the Settings area shows the device value with an override badge.
  @visibleForTesting
  static const appearanceThemeModeKey = 'appearanceThemeMode';

  /// D4 §4.3, D3 §1.1: seconds between writes of the local copies of
  /// documents with unsaved changes while editing goes on.
  static const autosaveIntervalKey = 'autosaveInterval';

  /// [autosaveInterval]'s default, in seconds.
  static const defaultAutosaveSeconds = 5;

  /// [autosaveInterval]'s floor, in seconds.
  static const minAutosaveSeconds = 1;

  /// D4 §4.3: the time between the autosave's writes while editing goes on:
  /// [autosaveIntervalKey] in seconds, [defaultAutosaveSeconds] when this
  /// device states none or something that is no number, never below
  /// [minAutosaveSeconds].
  Duration get autosaveInterval {
    final value = this[autosaveIntervalKey];
    final seconds = value is num ? value.toDouble() : defaultAutosaveSeconds;
    return Duration(
      milliseconds:
          (seconds < minAutosaveSeconds ? minAutosaveSeconds : seconds) *
          1000 ~/
          1,
    );
  }

  set autosaveInterval(Duration? interval) => this[autosaveIntervalKey] =
      interval == null ? null : interval.inMilliseconds / 1000;

  /// D4 §2.11, D3 §1.1: per Output channel, how much it keeps — a map from
  /// channel id to `{lines, bytes}`, either left out for its default.
  static const outputBoundsKey = 'outputBounds';

  /// The bound of Output channel [channel]: what this device states, the
  /// default for what it does not ([WebworkOutputBound.standard]). A value
  /// that is no positive number states nothing.
  WebworkOutputBound outputBoundFor(String channel) {
    final all = this[outputBoundsKey];
    final mine = all is Map ? all[channel] : null;
    if (mine is! Map) return WebworkOutputBound.standard;
    int? positive(Object? value) =>
        value is num && value > 0 ? value.toInt() : null;
    return WebworkOutputBound(
      lines: positive(mine['lines']) ?? WebworkOutputBound.standard.lines,
      bytes: positive(mine['bytes']) ?? WebworkOutputBound.standard.bytes,
    );
  }

  /// Every channel this device states a bound for.
  Map<String, WebworkOutputBound> get outputBounds {
    final all = this[outputBoundsKey];
    if (all is! Map) return const {};
    return {
      for (final channel in all.keys.whereType<String>())
        channel: outputBoundFor(channel),
    };
  }

  /// D34 §4.5: the formula backend id this device states, or null for the
  /// default (native). A value that is not a string states nothing.
  String? get formulaBackend {
    final value = this[formulaBackendKey];
    return value is String && value.isNotEmpty ? value : null;
  }

  set formulaBackend(String? id) => this[formulaBackendKey] = id;

  /// D4 §2.1: the side panel's width, or null when this device states none and
  /// the shell's default applies. A value that is not a positive number states
  /// nothing.
  double? get sidePanelWidth {
    final value = this[sidePanelWidthKey];
    return value is num && value > 0 ? value.toDouble() : null;
  }

  set sidePanelWidth(double? width) => this[sidePanelWidthKey] = width;

  /// D4 §2.2: the stored editing-area arrangement, or null when this device
  /// states none. A value that is not a mapping states nothing; what is inside
  /// one is the shell's to read.
  Map<String, Object?>? get workspaceLayout {
    final value = this[workspaceLayoutKey];
    return value is Map ? value.cast<String, Object?>() : null;
  }

  set workspaceLayout(Map<String, Object?>? layout) =>
      this[workspaceLayoutKey] = layout;

  /// D36 §2.1: the registered Workspace roots as stored, or null when this
  /// device states none. What is inside a mapping is the workspace's to read.
  List<Object?>? get workspaceRoots {
    final value = this[workspaceRootsKey];
    return value is List ? value.cast<Object?>() : null;
  }

  set workspaceRoots(List<Object?>? roots) =>
      this[workspaceRootsKey] = (roots == null || roots.isEmpty) ? null : roots;

  /// D36 §2.1: the root shown last, or null.
  String? get workspaceLastRoot {
    final value = this[workspaceLastRootKey];
    return value is String && value.isNotEmpty ? value : null;
  }

  set workspaceLastRoot(String? path) => this[workspaceLastRootKey] = path;

  /// D36 §4.5: the per-root filter state as stored, or null.
  Map<String, Object?>? get workspaceFilters {
    final value = this[workspaceFiltersKey];
    return value is Map ? value.cast<String, Object?>() : null;
  }

  set workspaceFilters(Map<String, Object?>? filters) =>
      this[workspaceFiltersKey] = (filters == null || filters.isEmpty)
      ? null
      : filters;

  /// D36 §4.3: the user's presets as stored, or null.
  List<Object?>? get workspacePresets {
    final value = this[workspacePresetsKey];
    return value is List ? value.cast<Object?>() : null;
  }

  set workspacePresets(List<Object?>? presets) => this[workspacePresetsKey] =
      (presets == null || presets.isEmpty) ? null : presets;

  /// D36 §7.5: the todo-file boards as stored, or null.
  Map<String, Object?>? get workspaceBoards {
    final value = this[workspaceBoardsKey];
    return value is Map ? value.cast<String, Object?>() : null;
  }

  set workspaceBoards(Map<String, Object?>? boards) =>
      this[workspaceBoardsKey] = (boards == null || boards.isEmpty)
      ? null
      : boards;

  /// D4 §2.1: the documents opened most recently, newest first; a value
  /// that is no list of locators states none.
  List<String> get recentDocuments {
    final value = this[recentDocumentsKey];
    if (value is! List) return const [];
    return [
      for (final locator in value)
        if (locator is String && locator.isNotEmpty) locator,
    ].take(recentDocumentsLimit).toList();
  }

  set recentDocuments(List<String> locators) =>
      this[recentDocumentsKey] = locators.isEmpty
      ? null
      : locators.take(recentDocumentsLimit).toList();

  /// Per item area, what it gathers; an area not named gathers the loaded
  /// stores. A value naming no mode states nothing.
  Map<String, WebworkGatheringMode> get areaGathering {
    final value = this[areaGatheringKey];
    if (value is! Map) return const {};
    final out = <String, WebworkGatheringMode>{};
    for (final MapEntry(:key, :value) in value.entries) {
      final mode = WebworkGatheringMode.parse(value);
      if (key is String && mode != null && mode != WebworkGatheringMode.loaded) {
        out[key] = mode;
      }
    }
    return out;
  }

  /// Writes only the areas that differ from the default; none: the key goes.
  set areaGathering(Map<String, WebworkGatheringMode> modes) {
    final written = {
      for (final MapEntry(:key, :value) in modes.entries)
        if (value != WebworkGatheringMode.loaded) key: value.name,
    };
    this[areaGatheringKey] = written.isEmpty ? null : written;
  }

  /// D4 §3.2: the overlay cluster's corner, or null when this device states
  /// none and the default (lower right) applies. A value that names no corner
  /// states nothing.
  String? get overlayClusterCorner {
    final value = this[overlayClusterCornerKey];
    return overlayClusterCorners.contains(value) ? value as String : null;
  }

  set overlayClusterCorner(String? corner) {
    assert(
      corner == null || overlayClusterCorners.contains(corner),
      'not a corner: $corner',
    );
    this[overlayClusterCornerKey] = corner;
  }

  /// D4 §3.2: the overlay cluster's arrangement, or null when this device
  /// states none and the default (a column) applies. A value that names no
  /// arrangement states nothing.
  String? get overlayClusterArrangement {
    final value = this[overlayClusterArrangementKey];
    return overlayClusterArrangements.contains(value) ? value as String : null;
  }

  set overlayClusterArrangement(String? arrangement) {
    assert(
      arrangement == null || overlayClusterArrangements.contains(arrangement),
      'not an arrangement: $arrangement',
    );
    this[overlayClusterArrangementKey] = arrangement;
  }

  /// D13 §12.5: whether the trail panel was left open, or null when this
  /// device states nothing.
  bool? get aiTrailPanelOpen {
    final value = this[aiTrailPanelKey];
    return value is Map && value['open'] is bool ? value['open'] as bool : null;
  }

  /// D13 §12.5: the trail panel's height, or null when this device states
  /// none. A value that is not a positive number states nothing.
  double? get aiTrailPanelHeight {
    final value = this[aiTrailPanelKey];
    final height = value is Map ? value['height'] : null;
    return height is num && height > 0 ? height.toDouble() : null;
  }

  /// Records the trail panel's state as one mapping; the session shown
  /// ([aiTrailSession]) is kept.
  void setAiTrailPanel({required bool open, required double height}) =>
      this[aiTrailPanelKey] = {
        'open': open,
        'height': height,
        'session': ?aiTrailSession,
      };

  /// D4 §4.3: the AI session whose trail the panel showed — the run the user
  /// left — or null for the **All** tab or when this device states none.
  String? get aiTrailSession {
    final value = this[aiTrailPanelKey];
    final session = value is Map ? value['session'] : null;
    return session is String && session.isNotEmpty ? session : null;
  }

  set aiTrailSession(String? session) {
    final value = this[aiTrailPanelKey];
    final panel = value is Map
        ? {for (final e in value.entries) '${e.key}': e.value}
        : <String, Object?>{};
    if (session == null || session.isEmpty) {
      panel.remove('session');
    } else {
      panel['session'] = session;
    }
    this[aiTrailPanelKey] = panel.isEmpty ? null : panel;
  }

  /// D13 §12.6: the trail directory this device states, or null.
  String? get aiTrailDirectory {
    final value = this[aiTrailDirectoryKey];
    return value is String && value.isNotEmpty ? value : null;
  }

  set aiTrailDirectory(String? path) =>
      this[aiTrailDirectoryKey] = (path == null || path.isEmpty) ? null : path;

  /// D13 §12.5: whether a starting run opens the panel, or null when this
  /// device states nothing (and the default, yes, applies).
  bool? get aiTrailAutoOpen {
    final value = this[aiTrailAutoOpenKey];
    return value is bool ? value : null;
  }

  set aiTrailAutoOpen(bool? open) => this[aiTrailAutoOpenKey] = open;

  /// D13 §12.8: the user-created AI sessions as stored, or null.
  List<Object?>? get aiSessions {
    final value = this[aiSessionsKey];
    return value is List ? value.cast<Object?>() : null;
  }

  set aiSessions(List<Object?>? sessions) => this[aiSessionsKey] =
      (sessions == null || sessions.isEmpty) ? null : sessions;

  /// D4 §5: this device's theme, or null when it states none and the roaming
  /// theme applies. A value that names no mode states nothing.
  WebworkThemeMode? get appearanceThemeMode {
    final value = this[appearanceThemeModeKey];
    for (final mode in WebworkThemeMode.values) {
      if (mode.name == value) return mode;
    }
    return null;
  }

  set appearanceThemeMode(WebworkThemeMode? mode) =>
      this[appearanceThemeModeKey] = mode?.name;

  /// D4 §5's layout reset: removes every [layoutKeys] entry, so the next
  /// start lays the shell out from its defaults.
  void clearLayout() {
    for (final key in layoutKeys) {
      this[key] = null;
    }
  }
}

/// How much an Output channel keeps (D4 §2.11): its last [lines] lines or
/// [bytes] bytes, whichever is reached first.
@immutable
class WebworkOutputBound {
  const WebworkOutputBound({required this.lines, required this.bytes});

  /// 5 000 lines or 1 MiB (D3 §1.1's `outputBounds` default).
  static const standard = WebworkOutputBound(lines: 5000, bytes: 1 << 20);

  final int lines;
  final int bytes;

  @override
  bool operator ==(Object other) =>
      other is WebworkOutputBound && other.lines == lines && other.bytes == bytes;

  @override
  int get hashCode => Object.hash(lines, bytes);
}

/// What an item area gathers (D4 §2.1, DPAREAS-6).
enum WebworkGatheringMode {
  /// The loaded stores: the open documents, the registered locations' todo
  /// files, the folders' sidecars.
  loaded,

  /// Every document of the registered locations, through the device index.
  everyDocument;

  /// The mode [value] names, or null.
  static WebworkGatheringMode? parse(Object? value) {
    for (final mode in values) {
      if (mode.name == value) return mode;
    }
    return null;
  }
}

/// The item areas whose gathering is a device setting, by the ids the area
/// layout knows them by (D4 §2.1's table): Todos, Reminders, Calendar,
/// Boards.
const webworkItemAreaIds = ['todos', 'reminders', 'calendar', 'boards'];
