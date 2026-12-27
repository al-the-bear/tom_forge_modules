/// The device index of an item area that gathers every document of the
/// registered locations (D4 §2.1, DPAREAS-6): per document the headlines of
/// the sections holding items and the todo fields of those items — never a
/// password section's content — read in the background and kept on the
/// device.
///
/// It feeds the item index read-only ([WebworkDeviceIndexItemStore], origin
/// [WebworkIndexSource.deviceIndex]); an item is edited in its document,
/// which opening it loads.
///
/// **An encrypted document's entries stay in memory.** The index file is
/// plaintext on the device; a KDBX document's items are indexed once it is
/// unlocked, for the session, and never written to the file — the posture
/// the notification history takes for the same reason.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:tom_core_storage/tom_core_storage.dart' show TomBundleMedium;
import 'package:tom_todo_model/tom_todo_model.dart';

import '../storage/document_format.dart';
import 'document.dart';
import 'item_index.dart' show webworkSectionTodos;
import 'password_exclusion.dart';

/// One item of the device index, with the section it is held in.
class WebworkDeviceIndexItem {
  const WebworkDeviceIndexItem({required this.ownerId, required this.item});

  /// The section holding it.
  final String ownerId;

  /// The item, reduced to its headline and todo fields
  /// ([webworkDeviceIndexFields]).
  final TomItem item;

  Map<String, Object?> toJson() => {'owner': ownerId, 'item': item.toMap()};

  static WebworkDeviceIndexItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final owner = raw['owner'];
    final item = raw['item'];
    if (owner is! String || item is! Map) return null;
    try {
      return WebworkDeviceIndexItem(
        ownerId: owner,
        item: TomItem.fromMap(item),
      );
    } on Object {
      return null;
    }
  }
}

/// What the device index keeps of an item: the base fields — the headline,
/// the todo, planning, dependency and link fields — and none of the four
/// extensions.
final TomFieldSet webworkDeviceIndexFields = TomFieldSet.base;

/// One document of the device index.
class WebworkDeviceIndexDocument {
  WebworkDeviceIndexDocument({
    required this.locator,
    required this.title,
    required this.indexedAt,
    required this.items,
    this.sections = const {},
    this.encrypted = false,
  });

  /// What a document holds, as the index keeps it: every section's items by
  /// the item index's rule ([webworkSectionTodos]), a password section left
  /// out whole.
  factory WebworkDeviceIndexDocument.of(
    String locator,
    WebworkDocument document, {
    required DateTime indexedAt,
  }) {
    final items = <WebworkDeviceIndexItem>[];
    final sections = <String, String>{};
    for (final section in document.sections.values) {
      if (webworkWithholdsPasswordContent(section)) continue;
      final held = webworkSectionTodos(section);
      if (held.isEmpty) continue;
      sections[section.id] = section.headline;
      for (final item in held) {
        items.add(
          WebworkDeviceIndexItem(ownerId: section.id, item: _reduced(item)),
        );
      }
    }
    bool encrypted;
    try {
      encrypted = WebworkDocumentFormat.fromLocator(locator).isEncrypted;
    } on FormatException {
      encrypted = false;
    }
    return WebworkDeviceIndexDocument(
      locator: locator,
      title: document.sections[document.rootId]?.headline ?? '',
      indexedAt: indexedAt.toUtc(),
      items: List.unmodifiable(items),
      sections: Map.unmodifiable(sections),
      encrypted: encrypted,
    );
  }

  static TomItem _reduced(TomItem item) => TomItem.fromMap({
    for (final MapEntry(:key, :value) in item.toMap().entries)
      if (webworkDeviceIndexFields.holds(key)) key: value,
  });

  final String locator;

  /// The document's root headline.
  final String title;

  final DateTime indexedAt;
  final List<WebworkDeviceIndexItem> items;

  /// The headlines of the sections holding items, by id.
  final Map<String, String> sections;

  /// A KDBX document: kept in memory only.
  final bool encrypted;

  Map<String, Object?> toJson() => {
    'locator': locator,
    'title': title,
    'indexedAt': indexedAt.toIso8601String(),
    'sections': sections,
    'items': [for (final i in items) i.toJson()],
  };

  static WebworkDeviceIndexDocument? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final locator = raw['locator'];
    final at = DateTime.tryParse('${raw['indexedAt']}');
    final items = raw['items'];
    if (locator is! String || at == null || items is! List) return null;
    final sections = raw['sections'];
    return WebworkDeviceIndexDocument(
      locator: locator,
      title: raw['title'] is String ? raw['title'] as String : '',
      indexedAt: at,
      items: [for (final i in items) ?WebworkDeviceIndexItem.fromJson(i)],
      sections: {
        if (sections is Map)
          for (final MapEntry(:key, :value) in sections.entries)
            if (key is String && value is String) key: value,
      },
    );
  }
}

/// The device index: every indexed document by locator, and the documents
/// a background read found locked.
class WebworkDeviceItemRecords {
  final Map<String, WebworkDeviceIndexDocument> _documents = {};
  final Set<String> _locked = {};
  final _changes = StreamController<Set<String>>.broadcast(sync: true);

  /// The indexed documents, by locator.
  Map<String, WebworkDeviceIndexDocument> get documents =>
      Map.unmodifiable(_documents);

  /// The KDBX documents a read found locked: not indexed until unlocked.
  Set<String> get locked => Set.unmodifiable(_locked);

  /// The locators whose entries changed, each time some did.
  Stream<Set<String>> get changes => _changes.stream;

  /// How many items it holds.
  int get itemCount =>
      _documents.values.fold(0, (sum, d) => sum + d.items.length);

  /// Indexes [document] as [locator] holds it now.
  void put(String locator, WebworkDocument document, {DateTime? at}) {
    _documents[locator] = WebworkDeviceIndexDocument.of(
      locator,
      document,
      indexedAt: at ?? DateTime.now(),
    );
    _locked.remove(locator);
    _changes.add({locator});
  }

  /// Records that [locator] could not be read for want of its key; its
  /// entries go.
  void markLocked(String locator) {
    final had = _documents.remove(locator) != null;
    if (_locked.add(locator) || had) _changes.add({locator});
  }

  /// Drops [locator]'s entries (a document gone from the locations).
  bool remove(String locator) {
    final had = _documents.remove(locator) != null;
    final wasLocked = _locked.remove(locator);
    if (had || wasLocked) _changes.add({locator});
    return had;
  }

  /// Keeps only [locators]; answers what was dropped.
  Set<String> retainOnly(Set<String> locators) {
    final gone = {
      ..._documents.keys.where((l) => !locators.contains(l)),
      ..._locked.where((l) => !locators.contains(l)),
    };
    for (final locator in gone) {
      _documents.remove(locator);
      _locked.remove(locator);
    }
    if (gone.isNotEmpty) _changes.add(gone);
    return gone;
  }

  /// The document holding the item [id], or null.
  String? locatorOfItem(String id) {
    for (final document in _documents.values) {
      if (document.items.any((i) => i.item.id == id)) return document.locator;
    }
    return null;
  }

  /// The index as the device file keeps it: the plaintext documents only.
  String encode() => jsonEncode({
    'version': 1,
    'documents': [
      for (final d in _documents.values)
        if (!d.encrypted) d.toJson(),
    ],
  });

  /// Takes what [text] holds; an unreadable file holds nothing.
  void adopt(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return;
    }
    if (decoded is! Map || decoded['documents'] is! List) return;
    for (final raw in decoded['documents'] as List) {
      final document = WebworkDeviceIndexDocument.fromJson(raw);
      if (document != null) _documents[document.locator] = document;
    }
    _changes.add(_documents.keys.toSet());
  }

  /// The size of the device file it writes, in bytes.
  int get sizeInBytes => utf8.encode(encode()).length;

  void dispose() => unawaited(_changes.close());
}

/// The device index's file in a device medium (beside the device file).
class WebworkDeviceIndexFile {
  WebworkDeviceIndexFile(this.medium, {this.path = defaultPath});

  static const defaultPath = 'device-index.webwork.json';

  final TomBundleMedium medium;
  final String path;

  /// Reads the file into [index]; a missing or unreadable file adds nothing.
  Future<void> loadInto(WebworkDeviceItemRecords index) async {
    if (!await medium.exists(path)) return;
    try {
      index.adopt(utf8.decode(await medium.readBytes(path)));
    } on FormatException {
      return;
    }
  }

  /// Writes [index]'s plaintext documents.
  Future<void> save(WebworkDeviceItemRecords index) =>
      medium.writeBytes(path, Uint8List.fromList(utf8.encode(index.encode())));
}

/// The device index as an item store for the item index: read-only, the
/// items of every document [shown] answers true for (the gatherer leaves out
/// the open documents, whose items it reads live). Its [watch] names the
/// items a change of the index added, changed or removed.
class WebworkDeviceIndexItemStore implements TomItemStore {
  WebworkDeviceIndexItemStore(
    this.index, {
    bool Function(String locator)? shown,
  }) : _shown = shown ?? ((_) => true);

  final WebworkDeviceItemRecords index;
  final bool Function(String locator) _shown;

  static const id = 'webwork-device-index';

  @override
  String get storeId => id;

  @override
  bool get readOnly => true;

  @override
  TomFieldSet get heldFields => webworkDeviceIndexFields;

  /// The held items by id, as last read.
  Map<String, TomStoredItem> _byId = {};
  var _read = false;

  Map<String, TomStoredItem> _current() => {
    for (final document in index.documents.values)
      if (_shown(document.locator))
        for (final held in document.items)
          held.item.id: TomStoredItem(
            held.item,
            TomItemHome(store: document.locator, container: held.ownerId),
          ),
  };

  Map<String, TomStoredItem> get _items {
    if (!_read) {
      _byId = _current();
      _read = true;
    }
    return _byId;
  }

  @override
  Future<TomStoredItem?> read(String id) async => _items[id];

  @override
  Stream<TomItem> readAll() =>
      Stream.fromIterable([for (final s in _items.values) s.item]);

  @override
  Future<TomStoredItem> write(TomItem item, {String? container}) =>
      throw UnsupportedError('The device index is read-only');

  @override
  Future<bool> delete(String id) =>
      throw UnsupportedError('The device index is read-only');

  @override
  Stream<TomItemChange> watch() => index.changes.expand((_) {
    final before = _items;
    final after = _current();
    _byId = after;
    return [
      for (final id in before.keys)
        if (!after.containsKey(id))
          TomItemChange(TomItemChangeKind.removed, id, store: storeId),
      for (final MapEntry(:key, :value) in after.entries)
        if (before[key] == null)
          TomItemChange(TomItemChangeKind.added, key, store: storeId)
        else if (before[key]!.item != value.item ||
            before[key]!.home != value.home)
          TomItemChange(TomItemChangeKind.changed, key, store: storeId),
    ];
  });
}
