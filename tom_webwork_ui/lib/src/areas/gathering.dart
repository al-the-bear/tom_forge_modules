/// What an item area gathers (D4 §2.1, DPAREAS-6).
///
/// - **The loaded stores**, the default: the open documents (with their
///   folders' sidecars) and the registered locations' todo files. An item of
///   a document that is not open, or of a KDBX file still locked, does not
///   show; the area says so ([WebworkGatheringNotice]) rather than showing an
///   empty list.
/// - **Every document of the registered locations**, a device setting per
///   area (the device key `areaGathering`): the device index
///   (`WebworkDeviceItemRecords`), read in the background — a KDBX document
///   only once unlocked — and refreshed when the locations change or a sync
///   lands, feeds the item index read-only. Opening such an item loads its
///   document ([webworkOpenGatheredItem]).
library;

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/settings.dart' show TomStorageLocation;
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;
import 'package:tom_query/tom_query.dart' show TomIndexEntry;
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../content/attachment.dart' show webworkUiScope;
import '../items/item_views.dart';
import '../lifecycle/open_flow.dart';
import '../shell/app_state.dart';
import '../shell/shell_actions.dart' show WebworkLocationBrowser;
import 'location_walk.dart';

/// One item an area gathered.
class WebworkGatheredItem {
  const WebworkGatheredItem({required this.entry, this.locator, this.todoFile});

  final TomIndexEntry<TomItem> entry;

  /// The document holding it; null for a todo file's item.
  final String? locator;

  /// The todo file holding it, for a todo file's item.
  final String? todoFile;

  /// Read from the device index: its document is not open.
  bool get fromDeviceIndex => entry.origin == WebworkIndexSource.deviceIndex;
}

/// What an area gathers now, and what it does not show.
class WebworkGathered {
  const WebworkGathered({
    required this.mode,
    required this.items,
    required this.notShown,
    required this.locked,
    required this.reading,
  });

  final WebworkGatheringMode mode;
  final List<WebworkGatheredItem> items;

  /// Documents of the registered locations whose items do not show: not
  /// open (the loaded stores), or not read yet (every document).
  final Set<String> notShown;

  /// KDBX documents a background read found locked.
  final Set<String> locked;

  /// The background reading is running.
  final bool reading;

  /// The encrypted documents among [notShown].
  Set<String> get encryptedNotShown => {
    for (final locator in notShown)
      if (_isEncrypted(locator)) locator,
  };
}

bool _isEncrypted(String locator) {
  try {
    return WebworkDocumentFormat.fromLocator(locator).isEncrypted;
  } on FormatException {
    return false;
  }
}

/// A todo file read and written through the storage that holds it.
class _StorageTodoFileText implements TomTodoFileText {
  _StorageTodoFileText(this.storage, this.locator);

  final TomStorage storage;
  final String locator;

  @override
  Future<String> read() async =>
      utf8.decode(await storage.readBytes(locator), allowMalformed: true);

  @override
  Future<void> write(String text) async {
    final head = await storage.headOf(locator);
    await storage.commit(
      locator,
      TomChangeset.singleFile(utf8.encode(text)),
      expectedHead: head,
      message: 'webwork: update a todo file',
    );
  }
}

/// The todo files open in an editor (the Documents area's file tabs, D36
/// §7.2), each as the store its editor writes through: the item areas read
/// and write the same store, so an edit in the file tab and one in Todos are
/// one edit of the file's session. By absolute path.
class WebworkTodoFileStores extends ChangeNotifier {
  final Map<String, TomItemStore> _stores = {};

  /// The stores, by path.
  Map<String, TomItemStore> get stores => Map.unmodifiable(_stores);

  /// Registers [path]'s store; null takes it away (the tab closed).
  void set(String path, TomItemStore? store) {
    if (store == null) {
      if (_stores.remove(path) != null) notifyListeners();
      return;
    }
    if (identical(_stores[path], store)) return;
    _stores[path] = store;
    notifyListeners();
  }
}

/// The session's gathering: each area's mode, the device index and its
/// background reading, the registered locations' todo files.
class WebworkAreaGathering extends ChangeNotifier {
  WebworkAreaGathering(this._app) {
    _app.workspace.addListener(_onWorkspace);
    _app.sync.addListener(_onSync);
    _app.todoFileStores.addListener(_onTodoFileStores);
    // A file tab may have registered its store before the gathering was
    // first asked for.
    if (_app.todoFileStores.stores.isNotEmpty) _onTodoFileStores();
    _indexChanges = index.changes.listen((_) => notifyListeners());
  }

  final WebworkAppState _app;

  /// The device index.
  final WebworkDeviceItemRecords index = WebworkDeviceItemRecords();
  StreamSubscription<Set<String>>? _indexChanges;

  Map<String, WebworkGatheringMode> _modes = const {};

  /// Keeps the modes in the device file; null on a root that keeps none.
  Future<bool> Function(Map<String, WebworkGatheringMode> modes)? persistModes;

  WebworkDeviceIndexFile? _file;
  Set<String> _known = const {};
  List<String> _todoFiles = const [];
  WebworkItemIndex? _stores;
  StreamSubscription<void>? _storesChanges;
  bool _active = false;
  bool _reading = false;
  Future<void>? _running;
  bool _again = false;
  bool _disposed = false;
  DateTime? _lastSync;

  /// What [areaId] gathers.
  WebworkGatheringMode modeOf(String areaId) =>
      _modes[areaId] ?? WebworkGatheringMode.loaded;

  /// Each area's mode, the areas gathering the loaded stores left out.
  Map<String, WebworkGatheringMode> get modes => Map.unmodifiable(_modes);

  /// Whether any area gathers every document.
  bool get _readsEveryDocument =>
      _modes.values.contains(WebworkGatheringMode.everyDocument);

  /// The background reading is running.
  bool get reading => _reading;

  /// The documents of the registered locations at the last walk.
  Set<String> get known => Set.unmodifiable(_known);

  /// The registered locations' todo files at the last walk.
  List<String> get todoFiles => List.unmodifiable(_todoFiles);

  /// Takes the modes as read, writing nothing back.
  void adoptModes(Map<String, WebworkGatheringMode> modes) {
    _modes = {
      for (final MapEntry(:key, :value) in modes.entries)
        if (value != WebworkGatheringMode.loaded) key: value,
    };
    notifyListeners();
    if (_readsEveryDocument) unawaited(refresh());
  }

  /// Sets [areaId]'s mode and keeps it; switching to every document starts
  /// the background reading. Answers whether it landed.
  Future<bool> setMode(String areaId, WebworkGatheringMode mode) =>
      applyModes({..._modes, areaId: mode});

  /// Sets every area's mode at once (Configuration's group).
  Future<bool> applyModes(Map<String, WebworkGatheringMode> modes) async {
    final before = _readsEveryDocument;
    _modes = {
      for (final MapEntry(:key, :value) in modes.entries)
        if (value != WebworkGatheringMode.loaded) key: value,
    };
    notifyListeners();
    if (_readsEveryDocument && !before) unawaited(refresh());
    return await persistModes?.call(modes) ?? true;
  }

  /// Binds the device file and reads what it holds.
  Future<void> bindFile(WebworkDeviceIndexFile file) async {
    _file = file;
    await file.loadInto(index);
    await _rebuildStores();
    _notify();
  }

  /// The device file's size, in bytes.
  int get indexSize => index.sizeInBytes;

  /// Walks the registered locations again and, when an area gathers every
  /// document, reads the documents that are not open into the device index
  /// — one at a time, yielding between them, a locked KDBX recorded as such.
  /// A call while one runs runs once more after it.
  Future<void> refresh() {
    _active = true;
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _refresh().whenComplete(() => _running = null);
  }

  Future<void> _refresh() async {
    do {
      _again = false;
      _reading = true;
      _notify();
      try {
        await _walkAndRead();
        if (_disposed) return;
        await _rebuildStores();
        await _file?.save(index);
      } finally {
        _reading = false;
      }
      _notify();
    } while (_again && !_disposed);
  }

  Future<void> _walkAndRead() async {
    final actions = _app.actions;
    final locations = actions is WebworkLocationBrowser
        ? (actions as WebworkLocationBrowser).registeredLocations
        : const <TomStorageLocation>[];
    final known = <String>{};
    final todoFiles = <String>[];
    for (final location in locations) {
      final TomStorage storage;
      try {
        storage = _app.lifecycle.store.storageFor(location.locator);
      } on TomStorageException {
        continue;
      }
      final contents = await webworkWalkLocation(storage, location.locator);
      known.addAll(contents.documents);
      todoFiles.addAll(contents.todoFiles);
    }
    if (_disposed) return;
    _known = known;
    _todoFiles = todoFiles;
    index.retainOnly(known);
    if (!_readsEveryDocument) return;
    for (final locator in known) {
      if (_disposed) return;
      final open = _app.workspace.documents[locator];
      if (open != null) {
        index.put(locator, open);
      } else {
        try {
          final read = await _app.lifecycle.store.open(locator);
          index.put(locator, read.document);
        } on TomKeyRequiredException {
          index.markLocked(locator);
        } on Object {
          // Unreachable or unreadable: its last entries stay until it reads.
        }
      }
      // One document at a time: the frames go on between them.
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> _rebuildStores() async {
    unawaited(_storesChanges?.cancel());
    await _stores?.dispose();
    final stores = <WebworkIndexedStore>[
      // The todo files open in an editor: their editors' own stores.
      for (final store in _app.todoFileStores.stores.values)
        WebworkIndexedStore(store, WebworkIndexSource.todoFile),
      for (final locator in _todoFiles)
        if (_todoFileStore(locator) case final store?)
          WebworkIndexedStore(store, WebworkIndexSource.todoFile),
      WebworkIndexedStore(
        WebworkDeviceIndexItemStore(index),
        WebworkIndexSource.deviceIndex,
      ),
    ];
    final built = await WebworkItemIndex.load(stores: stores);
    if (_disposed) {
      await built.dispose();
      return;
    }
    _stores = built;
    _storesChanges = built.changes.listen((_) => _notify());
  }

  TomTodoFileStore? _todoFileStore(String locator) {
    try {
      final storage = _app.lifecycle.store.storageFor(locator);
      return TomTodoFileStore(
        storeId: locator,
        text: _StorageTodoFileText(storage, locator),
      );
    } on TomStorageException {
      return null;
    }
  }

  /// The items of the further stores (todo files, the device index).
  List<TomIndexEntry<TomItem>> get storeEntries => _stores?.entries ?? const [];

  /// A further store's item written through its store (D8 §3.3): a todo
  /// file's through the file's store — the open editor's when it is open. A
  /// device-index item is refused (read-only).
  Future<WebworkTodoEdit?> applyToStoreItem(
    String id,
    void Function(TomItem draft) mutate, {
    required ForgeText label,
  }) async {
    final stores = _stores;
    if (stores == null) return null;
    return stores.apply(id, mutate, label: label);
  }

  /// The item types of a further store's entry, computed in its context.
  /// [entry]'s property [key] as the store index computes it (a todo
  /// file's or the device index's item).
  Object? storeValueOf(TomIndexEntry<TomItem> entry, String key) =>
      _stores?.valueOf(entry, key);

  List<String> storeTypesOf(TomIndexEntry<TomItem> entry) => [
    for (final t
        in (_stores?.valueOf(entry, WebworkMatchKey.type) as List?) ?? const [])
      '$t',
  ];

  void _onTodoFileStores() {
    _active = true;
    unawaited(_rebuildStores().then((_) => _notify()));
  }

  /// Called when the registered locations change.
  void locationsChanged() {
    if (_active) unawaited(refresh());
  }

  void _onWorkspace() {
    // An opened document's items are read live; the index takes its newest
    // state so they are current once it is closed again.
    if (!_readsEveryDocument) return;
    for (final MapEntry(:key, :value) in _app.workspace.documents.entries) {
      if (_known.contains(key) && index.documents[key] == null) {
        index.put(key, value);
      }
    }
  }

  void _onSync() {
    final synced = _app.sync.aggregate.lastSyncedAt;
    if (synced == null || synced == _lastSync) return;
    _lastSync = synced;
    if (_active && _readsEveryDocument) unawaited(refresh());
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _app.workspace.removeListener(_onWorkspace);
    _app.sync.removeListener(_onSync);
    _app.todoFileStores.removeListener(_onTodoFileStores);
    unawaited(_indexChanges?.cancel());
    unawaited(_storesChanges?.cancel());
    unawaited(_stores?.dispose());
    index.dispose();
    super.dispose();
  }
}

/// What [areaId] gathers now: the open documents' items, the todo files'
/// and — when the area gathers every document — the device index's items of
/// the documents that are not open.
WebworkGathered webworkGather(WebworkAppState app, String areaId) {
  final gathering = app.gathering;
  final mode = gathering.modeOf(areaId);
  final open = app.workspace.documents.keys.toSet();
  final items = <WebworkGatheredItem>[
    for (final locator in open)
      for (final entry
          in app.itemIndexFor(locator)?.entries ??
              const <TomIndexEntry<TomItem>>[])
        WebworkGatheredItem(entry: entry, locator: locator),
  ];
  for (final entry in gathering.storeEntries) {
    if (entry.origin == WebworkIndexSource.todoFile) {
      items.add(WebworkGatheredItem(entry: entry, todoFile: entry.ownerId));
    } else if (entry.origin == WebworkIndexSource.deviceIndex &&
        mode == WebworkGatheringMode.everyDocument) {
      final locator = gathering.index.locatorOfItem(entry.id);
      if (locator == null || open.contains(locator)) continue;
      items.add(WebworkGatheredItem(entry: entry, locator: locator));
    }
  }
  final locked = gathering.index.locked.difference(open);
  final notShown = switch (mode) {
    WebworkGatheringMode.loaded => gathering.known.difference(open),
    WebworkGatheringMode.everyDocument =>
      gathering.known
          .difference(open)
          .difference(gathering.index.documents.keys.toSet())
          .difference(locked),
  };
  return WebworkGathered(
    mode: mode,
    items: items,
    notShown: notShown,
    locked: locked,
    reading: gathering.reading,
  );
}

/// The item types of [item], computed in their context: a document item's
/// by its document's item index, another store's by the gathering's.
List<String> webworkGatheredTypes(
  WebworkAppState app,
  WebworkGatheredItem item,
) {
  final locator = item.locator;
  if (locator != null && !item.fromDeviceIndex) {
    final types = app
        .itemIndexFor(locator)
        ?.valueOf(item.entry, WebworkMatchKey.type);
    return [for (final t in (types as List?) ?? const []) '$t'];
  }
  return app.gathering.storeTypesOf(item.entry);
}

/// [item]'s property [key] (a `match:` facet) as the index it is in
/// computes it: a document item's by its document's item index, another
/// store's by the gathering's.
Object? webworkGatheredValueOf(
  WebworkAppState app,
  WebworkGatheredItem item,
  String key,
) {
  final locator = item.locator;
  if (locator != null && !item.fromDeviceIndex) {
    return app.itemIndexFor(locator)?.valueOf(item.entry, key);
  }
  return app.gathering.storeValueOf(item.entry, key);
}

/// Opens [item]: its document loaded first when it is not open (an item of
/// the device index), then the item in Documents. Checked when it runs.
Future<bool> webworkOpenGatheredItem(
  BuildContext context,
  WebworkAppState app,
  WebworkGatheredItem item,
) async {
  final textScope = ForgeTextScope(webworkUiScope());
  if (!textScope.auth('gathering.openItemButton').isInteractive) return false;
  final locator = item.locator;
  if (locator == null) return false;
  if (!app.workspace.documents.containsKey(locator)) {
    await runWebworkOpen(context, pickLocator: (_) async => locator);
    if (!app.workspace.documents.containsKey(locator)) return false;
  }
  webworkOpenInDocuments(
    app,
    WebworkItemRef(locator: locator, itemId: item.entry.id),
  );
  return true;
}

/// The keys of the gathering notice, for tests and the goldens.
abstract final class WebworkGatheringKeys {
  static const notice = Key('webwork-gathering-notice');
  static const everyDocument = Key('webwork-gathering-every-document');
  static const reading = Key('webwork-gathering-reading');
}

/// What an item area says about what it does not show: the documents not
/// open (and the encrypted ones among them) with the loaded stores, with
/// *Gather from every document*; the reading and the locked documents with
/// every document. Nothing when everything shows.
class WebworkGatheringNotice extends StatelessWidget {
  const WebworkGatheringNotice({super.key, required this.areaId});

  final String areaId;

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.gathering, app.workspace]),
      builder: (context, _) {
        final textScope = ForgeTextScope(webworkUiScope());
        final gathered = webworkGather(app, areaId);
        final lines = <String>[
          if (gathered.mode == WebworkGatheringMode.loaded &&
              gathered.notShown.isNotEmpty)
            textScope.texts.count(
              'gathering.notOpenMessage',
              gathered.notShown.length,
              params: {'count': gathered.notShown.length},
            ),
          if (gathered.mode == WebworkGatheringMode.loaded &&
              gathered.encryptedNotShown.isNotEmpty)
            textScope.texts.count(
              'gathering.encryptedMessage',
              gathered.encryptedNotShown.length,
              params: {'count': gathered.encryptedNotShown.length},
            ),
          if (gathered.mode == WebworkGatheringMode.everyDocument &&
              gathered.locked.isNotEmpty)
            textScope.texts.count(
              'gathering.lockedMessage',
              gathered.locked.length,
              params: {'count': gathered.locked.length},
            ),
        ];
        if (lines.isEmpty && !gathered.reading) return const SizedBox.shrink();
        final grade = textScope.auth('gathering.everyDocumentButton');
        return Padding(
          key: WebworkGatheringKeys.notice,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (gathered.reading) ...[
                Text(
                  textScope.text('gathering.readingText.label'),
                  key: WebworkGatheringKeys.reading,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                const LinearProgressIndicator(),
                const SizedBox(height: 4),
              ],
              for (final line in lines)
                Text(line, style: Theme.of(context).textTheme.bodySmall),
              if (gathered.mode == WebworkGatheringMode.loaded &&
                  gathered.notShown.isNotEmpty &&
                  grade.isVisible)
                ForgeGraded(
                  grade: grade,
                  child: TextButton(
                    key: WebworkGatheringKeys.everyDocument,
                    onPressed: grade.isInteractive
                        ? () {
                            if (!ForgeTextScope(webworkUiScope())
                                .auth('gathering.everyDocumentButton')
                                .isInteractive) {
                              return;
                            }
                            unawaited(
                              app.gathering.setMode(
                                areaId,
                                WebworkGatheringMode.everyDocument,
                              ),
                            );
                          }
                        : null,
                    child: Text(
                      textScope.text('gathering.everyDocumentButton.label'),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
