/// The item operations of D2 §2.3 (format 2.0): an item — a section or a
/// light item inline in a holder — read, created, deleted and edited by id,
/// its stored types, extensions and memberships, its form (grown into a
/// section, shrunk back), and its move between stores.
///
/// **No new mutation kind.** Every operation here is built from the two
/// inverses the document already has: [WebworkDocument.updateRecord] for a
/// section's record and [WebworkDocument.setChildren] for the holder of an
/// inline item. So each is one undo step with its §8.2 event, and the S8
/// single write path holds by construction.
library;

import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:uuid/uuid.dart';

import 'change_event.dart';
import 'document.dart';
import 'ref.dart';
import 'rich_text.dart';
import 'rich_text_sets.dart';
import 'section.dart';
import 'store_edit.dart';
import 'user_message.dart';

const _uuid = Uuid();

/// Where an item's record is (format spec §3.7): the section [sectionId]
/// itself when [path] is empty, else the light item reached from that
/// section's `children` by [path] — an index into the section's children,
/// then into each light item's own `children`.
class _ItemPlace {
  /// The section whose part holds the record.
  final String sectionId;

  /// The way down to a light item; empty for the section itself.
  final List<int> path;

  const _ItemPlace(this.sectionId, this.path);

  /// Whether the item is the section, not a light item in it.
  bool get isSection => path.isEmpty;
}

/// The D2 §2.3 item operations.
extension WebworkItemOperations on WebworkDocument {
  // ── reading ─────────────────────────────────────────────────────────────

  /// Where the item [id] is, or null when the document has none.
  _ItemPlace? _placeOf(String id) {
    if (sections.containsKey(id)) return _ItemPlace(id, const []);
    for (final section in sections.values) {
      final path = _findInline(section.children, id);
      if (path != null) return _ItemPlace(section.id, path);
    }
    return null;
  }

  /// The item [id] — a section, or a copy of a light item — or null.
  TomItem? item(String id) {
    final place = _placeOf(id);
    if (place == null) return null;
    final section = sections[place.sectionId]!;
    if (place.isSection) return section;
    return _inlineAt(section.children, place.path);
  }

  /// The section whose part holds the item [id] — the section itself for a
  /// section — or null.
  WebworkSection? holderOf(String id) {
    final place = _placeOf(id);
    return place == null ? null : sections[place.sectionId];
  }

  // ── creating and deleting ───────────────────────────────────────────────

  /// §2.3 `createItem`: a new light item inline in [holderId]'s `children`
  /// at [index] (null appends) — [holderId] a section or a light item.
  /// Returns its id, a new UUID unless [id] names one the document does not
  /// hold.
  String createItem(
    String holderId, {
    int? index,
    String? id,
    String headline = '',
    List<String> itemTypes = const [],
    ForgeText label = const WebworkCoreText('undo.createItemText.label'),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) {
    final newId = id ?? _uuid.v4();
    if (_placeOf(newId) != null) {
      throw ArgumentError.value(
        newId,
        'id',
        'The document already has an item with this id',
      );
    }
    final created = TomItem(
      id: newId,
      headline: headline,
      itemTypes: [for (final t in itemTypes) _storedType(t)],
    );
    _insertInline(holderId, index, created, label, origin);
    return newId;
  }

  /// §2.3 `deleteItem`: removes the item [id] — a light item from its
  /// holder, a section as [WebworkDocument.deleteSection] does — and with it
  /// its memberships, which are recorded on the item (format spec §3.8). A
  /// container that lists it in its body's `members` keeps the entry, which
  /// then shows as missing.
  void deleteItem(
    String id, {
    ForgeText label = const WebworkCoreText('undo.deleteItemText.label'),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) {
    final place = _requirePlace(id);
    if (place.isSection) {
      deleteSection(id, label: label, origin: origin);
      return;
    }
    _editInline(
      place,
      label,
      origin,
      (_) => null,
      itemId: id,
      kind: WebworkChangeKind.childrenChanged,
    );
  }

  // ── editing ─────────────────────────────────────────────────────────────

  /// §2.3 `updateItem`: applies [change] to a copy of the item [id] and
  /// writes it back — the record of a section, the inline entry of a light
  /// item. One undo step; nothing is recorded when nothing changed.
  void updateItem(
    String id,
    void Function(TomItem item) change, {
    ForgeText label = const WebworkCoreText('undo.editItemText.label'),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) {
    final place = _requirePlace(id);
    if (place.isSection) {
      final record = sections[id]!.copy();
      change(record);
      updateRecord(id, record, label: label, origin: origin);
      return;
    }
    _editInline(
      place,
      label,
      origin,
      (item) {
        change(item);
        return item;
      },
      itemId: id,
      kind: WebworkChangeKind.itemChanged,
    );
  }

  /// §2.3 `addItemType`: adds the **stored** type [type] (`todo`,
  /// `reminder`, …). A computed type is refused with an [ArgumentError]
  /// naming what it is computed from. Adding `todo` sets no todo field.
  void addItemType(
    String id,
    String type, {
    ForgeText label = const WebworkCoreText('undo.addTypeText.label'),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) {
    final wire = _storedType(type);
    updateItem(
      id,
      (item) {
        if (item.itemTypes.contains(wire)) return;
        item.itemTypes = _ordered([...item.itemTypes, wire]);
      },
      label: label,
      origin: origin,
    );
  }

  /// §2.3 `removeItemType`: removes the stored type [type]; a computed type
  /// is refused as in [addItemType].
  void removeItemType(
    String id,
    String type, {
    ForgeText label = const WebworkCoreText('undo.removeTypeText.label'),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) {
    final wire = _storedType(type);
    updateItem(
      id,
      (item) {
        item.itemTypes = [
          for (final t in item.itemTypes)
            if (t != wire) t,
        ];
      },
      label: label,
      origin: origin,
    );
  }

  /// §2.3 `addExtension`: adds the facet [extension] to the item [id] in
  /// place, its id kept (DPITEMMODEL-1), holding [value] — a
  /// [TomItemContainer], [TomItemPeople], [TomItemMail] or
  /// [TomItemWorkflow], an empty one when null. An extension the item has is
  /// replaced.
  ///
  /// A section's `container` is its `children`, which every section has, so
  /// adding it to a section changes nothing.
  void addExtension(
    String id,
    TomItemExtension extension, {
    Object? value,
    ForgeText label = const WebworkCoreText('undo.addExtensionText.label'),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) {
    final place = _requirePlace(id);
    if (extension == TomItemExtension.container && place.isSection) return;
    updateItem(
      id,
      (item) {
        switch (extension) {
          case TomItemExtension.container:
            item.container = _typed<TomItemContainer>(
              value,
              extension,
              TomItemContainer.new,
            );
          case TomItemExtension.people:
            item.people = _typed<TomItemPeople>(
              value,
              extension,
              TomItemPeople.new,
            );
          case TomItemExtension.mail:
            item.mail = _typed<TomItemMail>(value, extension, TomItemMail.new);
          case TomItemExtension.workflow:
            item.workflow = _typed<TomItemWorkflow>(
              value,
              extension,
              TomItemWorkflow.new,
            );
        }
      },
      label: label,
      origin: origin,
    );
  }

  /// §2.3 `removeExtension`: removes the facet [extension], its id kept.
  /// Removing `container` from an item with children is refused (a
  /// [StateError]); removing `mail` drops the computed `email` type with it.
  void removeExtension(
    String id,
    TomItemExtension extension, {
    ForgeText label = const WebworkCoreText('undo.removeExtensionText.label'),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) {
    final place = _requirePlace(id);
    if (extension == TomItemExtension.container) {
      final children = place.isSection
          ? sections[id]!.children.length
          : _inlineAt(
                  sections[place.sectionId]!.children,
                  place.path,
                ).container?.children.length ??
                0;
      if (children > 0) {
        throw StateError(
          'Item "${_headline(id)}" holds $children children; remove or move '
          'them before removing its container',
        );
      }
      if (place.isSection) return;
    }
    updateItem(
      id,
      (item) {
        switch (extension) {
          case TomItemExtension.container:
            item.container = null;
          case TomItemExtension.people:
            item.people = null;
          case TomItemExtension.mail:
            item.mail = null;
          case TomItemExtension.workflow:
            item.workflow = null;
        }
      },
      label: label,
      origin: origin,
    );
  }

  // ── memberships (format spec §3.8) ──────────────────────────────────────

  /// §2.3 `addMembership`: makes the item [id] a member of the list,
  /// journal or mindmap [container], with the order key [order]. A
  /// membership the item has is given [order]. A container of this document
  /// must be a list, a journal or a mindmap, and a membership that would make
  /// an item contain itself is refused (D5 §6), naming the cycle.
  void addMembership(
    String id,
    WebworkRef container, {
    String? order,
    ForgeText label = const WebworkCoreText('undo.addToContainerText.label'),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) {
    _requirePlace(id);
    if (container.isInternal) {
      final target = sections[container.sectionId];
      if (target == null ||
          !const {
            WebworkBodyKind.list,
            WebworkBodyKind.journal,
            WebworkBodyKind.mindmap,
          }.contains(target.type)) {
        throw ArgumentError.value(
          container.encode(),
          'container',
          'A membership is in a list, a journal or a mindmap of the document',
        );
      }
      webworkRefuseContainmentCycle(this, container.sectionId, id);
    }
    final ref = container.encode();
    updateItem(
      id,
      (item) {
        final i = item.memberships.indexWhere((m) => m.ref == ref);
        final membership = TomItemMembership(ref: ref, order: order);
        if (i < 0) {
          item.memberships = [...item.memberships, membership];
        } else {
          item.memberships = [...item.memberships]..[i] = membership;
        }
      },
      label: label,
      origin: origin,
    );
  }

  /// §2.3 `removeMembership`: the item leaves [container]; the item itself
  /// stays (a membership is not structure).
  void removeMembership(
    String id,
    WebworkRef container, {
    ForgeText label = const WebworkCoreText(
      'undo.removeFromContainerText.label',
    ),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) {
    final ref = container.encode();
    updateItem(
      id,
      (item) {
        item.memberships = [
          for (final m in item.memberships)
            if (m.ref != ref) m,
        ];
      },
      label: label,
      origin: origin,
    );
  }

  /// §2.3 `updateMembershipOrder`: the item's order key in [container]; a
  /// container the item is no member of is an [ArgumentError].
  void updateMembershipOrder(
    String id,
    WebworkRef container,
    String? order, {
    ForgeText label = const WebworkCoreText('undo.reorderText.label'),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) {
    final ref = container.encode();
    final current = item(id);
    if (current == null || !current.memberships.any((m) => m.ref == ref)) {
      throw ArgumentError.value(ref, 'container', 'is not a container of $id');
    }
    updateItem(
      id,
      (item) {
        item.memberships = [
          for (final m in item.memberships)
            m.ref == ref ? TomItemMembership(ref: ref, order: order) : m,
        ];
      },
      label: label,
      origin: origin,
    );
  }

  // ── form (format spec §3.7) ─────────────────────────────────────────────

  /// §2.3 `growItem`: moves the light item [id] into a part of its own, id
  /// kept, and puts a reference slot `#<id>` where its inline entry was. The
  /// description becomes the body — `text/markdown` ([WebworkBodyKind.md]),
  /// or rich text one paragraph per line ([WebworkBodyKind.richtext]) — and
  /// is left empty; the item's own children move with it. One group.
  void growItem(
    String id, {
    WebworkBodyKind kind = WebworkBodyKind.md,
    ForgeText label = const WebworkCoreText('undo.growItemText.label'),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) {
    if (kind != WebworkBodyKind.md && kind != WebworkBodyKind.richtext) {
      throw ArgumentError.value(
        kind,
        'kind',
        'A grown item takes a Markdown or a rich-text body',
      );
    }
    final place = _requirePlace(id);
    if (place.isSection) {
      throw ArgumentError.value(id, 'id', 'is a section already');
    }
    final light = _inlineAt(sections[place.sectionId]!.children, place.path);
    final text = light.description ?? '';
    final children = [
      for (final child in light.container?.children ?? const <TomItemChild>[])
        webworkChildFromItemChild(child),
    ];
    final record = light.copy()
      ..description = null
      ..container = null;
    final section = WebworkSection(
      id: id,
      headline: light.headline,
      type: kind,
      categories: light.categories,
      record: record,
      content: kind == WebworkBodyKind.md
          ? WebworkTextBody.of(text)
          : webworkRichTextBodyOf(text),
      children: children,
      created: light.created,
    );
    runGroup(label, () {
      _replaceInline(
        place,
        label,
        origin,
        (_) => null,
        slot: id,
        itemId: id,
        kind: WebworkChangeKind.childrenChanged,
      );
      attachSection(section, label: label, origin: origin);
    });
  }

  /// §2.3 `shrinkItem`: the reverse of [growItem] — the section [id] becomes
  /// a light item in place of the one slot that references it, its children
  /// with it. Offered only where format spec §3.7 allows it: a section that
  /// is not the root, has no body, and is referenced by exactly one slot of
  /// this document; anything else is a [StateError]. One group.
  void shrinkItem(
    String id, {
    ForgeText label = const WebworkCoreText('undo.shrinkItemText.label'),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) {
    final section = sections[id];
    if (section == null) {
      throw ArgumentError.value(id, 'id', 'is no section of the document');
    }
    if (id == rootId) {
      throw StateError('The root section cannot become a light item');
    }
    if (section.body != null && !_isEmptyBody(section.body)) {
      throw StateError(
        'Section "${section.headline}" has a body; a light item has none',
      );
    }
    final slots = <(String, int)>[];
    for (final parent in sections.values) {
      for (var i = 0; i < parent.children.length; i++) {
        final child = parent.children[i];
        if (!child.isInline &&
            child.ref.isInternal &&
            child.ref.sectionId == id) {
          slots.add((parent.id, i));
        }
      }
    }
    if (slots.length != 1) {
      throw StateError(
        'Section "${section.headline}" is referenced by ${slots.length} '
        'slots; only a section referenced by exactly one can become a light '
        'item',
      );
    }
    final (parentId, index) = slots.single;
    final light = webworkLightItem(section.copy());
    light.container = section.children.isEmpty
        ? null
        : TomItemContainer(
            children: [for (final c in section.children) c.toItemChild()],
          );
    runGroup(label, () {
      detachSection(id, label: label, origin: origin);
      final parent = sections[parentId]!;
      final next = [...parent.children]..[index] = WebworkChild.inline(light);
      setItemChildren(
        parentId,
        next,
        itemId: id,
        kind: WebworkChangeKind.childrenChanged,
        label: label,
        origin: origin,
      );
    });
  }

  // ── moving between stores (D2 §2.4) ─────────────────────────────────────

  /// The fields of the item [id] that [target] cannot hold, as flat keys.
  List<String> fieldsLostMovingTo(String id, TomItemStore target) =>
      target.heldFields.lacking(_storeRecord(id));

  /// §2.3 `moveItem`: moves the item [id] out of this document into
  /// [target] (in [container] when it has containers), its id kept. Refused
  /// unless [confirmLost] names exactly [fieldsLostMovingTo] — so the caller
  /// has shown the user what is lost — and refused outright when the item
  /// has a body the target cannot hold. The item is written to the target
  /// first and removed from the document after. One step on the history:
  /// the document's deletion and the store's write together.
  Future<TomStoredItem> moveItem(
    String id,
    TomItemStore target, {
    String? container,
    Iterable<String> confirmLost = const [],
    ForgeText label = const WebworkCoreText('undo.moveItemText.label'),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) async {
    if (id == rootId) {
      throw const WebworkItemMoveException(
        WebworkCoreText('items.rootCannotLeaveMessage.text'),
        'the root section cannot leave its document',
      );
    }
    if (target.readOnly) throw TomStoreReadOnlyException(target.storeId);
    final record = _storeRecord(id);
    final lost = target.heldFields.lacking(record);
    if (lost.contains('body') || lost.contains('body_type')) {
      throw WebworkItemMoveException(
        WebworkCoreText(
          'items.bodyNotHeldMessage.text',
          params: {'item': id, 'store': target.storeId},
        ),
        'item $id has a body, which ${target.storeId} cannot hold',
      );
    }
    final confirmed = confirmLost.toSet();
    if (confirmed.length != lost.length || !confirmed.containsAll(lost)) {
      throw lost.isEmpty
          ? WebworkItemMoveException(
              WebworkCoreText(
                'items.confirmNothingLostMessage.text',
                params: {'item': id},
              ),
              'nothing is lost moving item $id; confirm no fields',
            )
          : WebworkItemMoveException(
              WebworkCoreText(
                'items.confirmFieldsLostMessage.text',
                params: {
                  'item': id,
                  'store': target.storeId,
                  'fields': lost.toList(),
                },
              ),
              'moving item $id to ${target.storeId} drops ${lost.join(', ')}',
            );
    }
    if (await target.read(id) != null) {
      throw WebworkItemMoveException(
        WebworkCoreText(
          'items.storeHoldsItemMessage.text',
          params: {'item': id, 'store': target.storeId},
        ),
        '${target.storeId} already holds an item $id',
      );
    }
    final map = record.toMap()..removeWhere((key, _) => lost.contains(key));
    return _inHistoryGroup(label, () async {
      final stored = await target.write(
        TomItem.fromMap(map),
        container: container,
      );
      try {
        deleteItem(id, label: label, origin: origin);
      } catch (_) {
        await target.delete(id);
        rethrow;
      }
      recorder?.recordStoreEdit(
        WebworkStoreEdit(
          store: target,
          id: id,
          before: null,
          after: stored,
          label: label,
        ),
      );
      return stored;
    });
  }

  /// The reverse direction of [moveItem]: the item [id] of [source] comes
  /// into this document, its id kept, inline in [holderId] at [index] — or,
  /// when it has a body, as a section in a slot there — and is removed from
  /// [source]. A document holds every field, so nothing is lost. One step on
  /// the history.
  Future<void> moveItemFrom(
    TomItemStore source,
    String id, {
    required String holderId,
    int? index,
    ForgeText label = const WebworkCoreText('undo.moveItemText.label'),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) async {
    if (source.readOnly) throw TomStoreReadOnlyException(source.storeId);
    final stored = await source.read(id);
    if (stored == null) {
      throw WebworkItemMoveException(
        WebworkCoreText(
          'items.storeLacksItemMessage.text',
          params: {'item': id, 'store': source.storeId},
        ),
        '${source.storeId} has no item $id',
      );
    }
    if (_placeOf(id) != null) {
      throw WebworkItemMoveException(
        WebworkCoreText(
          'items.documentHoldsItemMessage.text',
          params: {'item': id},
        ),
        'the document already holds an item $id',
      );
    }
    final incoming = stored.item;
    await _inHistoryGroup(label, () async {
      final inverse = captureInverses(
        label,
        () => _insertRecord(incoming, holderId, index, label, origin),
      );
      try {
        await source.delete(id);
      } catch (_) {
        inverse.undo(this);
        rethrow;
      }
      recorder?.record(inverse);
      recorder?.recordStoreEdit(
        WebworkStoreEdit(
          store: source,
          id: id,
          before: stored,
          after: null,
          label: label,
        ),
      );
    });
  }

  // ── whole records ───────────────────────────────────────────────────────

  /// Every item id of the document: each section, then its light items at
  /// every depth, in section-map order.
  Iterable<String> get itemIds => _allItemIds();

  /// The container the item [id] is in: the holder of a light item (its
  /// section, or the light item whose `children` hold it), the parent of a
  /// section's slot (D2 §2.3 `slotOf`), null for the root or an unknown id.
  String? containerOf(String id) {
    final place = _placeOf(id);
    if (place == null) return null;
    if (place.isSection) return slotOf(id)?.parentId;
    if (place.path.length == 1) return place.sectionId;
    final section = sections[place.sectionId]!;
    return _inlineAt(
      section.children,
      place.path.sublist(0, place.path.length - 1),
    ).id;
  }

  /// Writes the whole record [record] (D2 §2.4, the document as an item
  /// store): an item the document holds is replaced in place — a section's
  /// headline, categories and record, a light item's inline entry — and a
  /// new one is put into [holderId] at [index], inline, or as a section in a
  /// slot when it has a body. One undo step either way.
  void writeItem(
    TomItem record, {
    String? holderId,
    int? index,
    ForgeText label = const WebworkCoreText('undo.writeItemText.label'),
    WebworkChangeOrigin origin = WebworkChangeOrigin.user,
  }) {
    final place = _placeOf(record.id);
    if (place == null) {
      runGroup(
        label,
        () => _insertRecord(record, holderId ?? rootId, index, label, origin),
      );
      return;
    }
    if (place.isSection) {
      runGroup(label, () {
        updateHeadline(
          record.id,
          record.headline,
          label: label,
          origin: origin,
        );
        updateCategories(
          record.id,
          record.categories,
          label: label,
          origin: origin,
        );
        updateRecord(record.id, record, label: label, origin: origin);
      });
      return;
    }
    _editInline(
      place,
      label,
      origin,
      (current) {
        final light = webworkLightItem(record);
        light.container = record.container ?? current.container;
        return light;
      },
      itemId: record.id,
      kind: WebworkChangeKind.itemChanged,
    );
  }

  void _insertRecord(
    TomItem incoming,
    String holderId,
    int? index,
    ForgeText label,
    WebworkChangeOrigin origin,
  ) {
    final bodyType = incoming.bodyType;
    if (bodyType == null) {
      _insertInline(holderId, index, webworkLightItem(incoming), label, origin);
      return;
    }
    final body = incoming.body;
    attachSection(
      WebworkSection(
        id: incoming.id,
        headline: incoming.headline,
        type: WebworkBodyKind.ofBodyType(bodyType),
        categories: incoming.categories,
        record: incoming,
        content: body is Map
            ? Map<String, Object?>.from(body)
            : body is String
            ? WebworkTextBody.of(body)
            : null,
      ),
      label: label,
      origin: origin,
    );
    _insertSlot(holderId, index, incoming.id, label, origin);
  }

  // ── dependency cycles ───────────────────────────────────────────────────

  /// The cycles of the dependency fields — `dependencies`, `blockedBy`,
  /// `comprisedOf` — among the document's items, each as the ids of one
  /// strongly connected set (a self-dependency is a set of one). They are
  /// accepted (D2 §2.3: dependencies need not be acyclic) and reported for
  /// the problems view.
  List<List<String>> dependencyCycles() {
    final edges = <String, List<String>>{};
    for (final id in _allItemIds()) {
      final it = item(id)!;
      edges[id] = [
        ...it.dependencies,
        ...it.blockedBy,
        ...it.comprisedOf,
      ].where((d) => d.isNotEmpty).toList();
    }
    return _stronglyConnected(edges);
  }

  /// The dependency entries — `dependencies`, `blockedBy` — that name no
  /// item of the document, each with the item that holds it, for the
  /// problems view (D4 §2.11's Items source). A `<quest>/<id>` entry names
  /// another quest's todo and is not judged here.
  List<({String itemId, String missing})> missingDependencies() {
    final ids = _allItemIds().toSet();
    return [
      for (final id in ids)
        for (final dependency in {
          ...item(id)!.dependencies,
          ...item(id)!.blockedBy,
        })
          if (dependency.isNotEmpty &&
              !dependency.contains('/') &&
              !ids.contains(dependency))
            (itemId: id, missing: dependency),
    ];
  }

  /// The finished items (completed or cancelled) that still ring: a
  /// reminder not acknowledged, or a `remind` rule with a next reminder —
  /// fields that contradict each other, for the problems view (D4 §2.11's
  /// Items source).
  List<String> ringingWhenDone() => [
    for (final id in _allItemIds())
      if (item(id)! case final it
          when it.isDone &&
              (it.nextRemind != null ||
                  it.reminders.any((r) => r.acknowledged == null)))
        id,
  ];

  // ── private ─────────────────────────────────────────────────────────────

  _ItemPlace _requirePlace(String id) =>
      _placeOf(id) ??
      (throw ArgumentError.value(id, 'id', 'The document has no such item'));

  String _headline(String id) {
    final it = item(id);
    final text = it?.headline ?? '';
    return text.isEmpty ? id : text;
  }

  /// The item as a store holds it: a light item, or a section's record with
  /// its body and children.
  TomItem _storeRecord(String id) {
    final place = _requirePlace(id);
    final section = sections[place.sectionId]!;
    if (!place.isSection) return _inlineAt(section.children, place.path);
    final record = section.copy();
    record.container = section.children.isEmpty
        ? null
        : TomItemContainer(
            children: [for (final c in section.children) c.toItemChild()],
          );
    return record;
  }

  /// Runs [body] as one history entry when the document has a history.
  Future<T> _inHistoryGroup<T>(ForgeText label, Future<T> Function() body) {
    final history = recorder;
    return history == null ? body() : history.group(label, body);
  }

  void _insertInline(
    String holderId,
    int? index,
    TomItem light,
    ForgeText label,
    WebworkChangeOrigin origin,
  ) {
    final holder =
        _placeOf(holderId) ??
        (throw ArgumentError.value(holderId, 'holderId', 'no such item'));
    if (holder.isSection) {
      final section = sections[holderId]!;
      final next = [...section.children];
      next.insert(_at(index, next.length), WebworkChild.inline(light));
      setItemChildren(
        holderId,
        next,
        itemId: light.id,
        kind: WebworkChangeKind.childrenChanged,
        label: label,
        origin: origin,
      );
      return;
    }
    _editInline(
      holder,
      label,
      origin,
      (parent) {
        final children = [...?parent.container?.children];
        children.insert(_at(index, children.length), TomItemInline(light));
        parent.container = TomItemContainer(children: children);
        return parent;
      },
      itemId: light.id,
      kind: WebworkChangeKind.childrenChanged,
    );
  }

  void _insertSlot(
    String holderId,
    int? index,
    String id,
    ForgeText label,
    WebworkChangeOrigin origin,
  ) {
    final holder =
        _placeOf(holderId) ??
        (throw ArgumentError.value(holderId, 'holderId', 'no such item'));
    if (holder.isSection) {
      insertChild(
        holderId,
        index,
        WebworkRef.section(id),
        label: label,
        origin: origin,
      );
      return;
    }
    webworkRefuseContainmentCycle(this, holderId, id);
    _editInline(
      holder,
      label,
      origin,
      (parent) {
        final children = [...?parent.container?.children];
        children.insert(_at(index, children.length), TomItemSlot(ref: '#$id'));
        parent.container = TomItemContainer(children: children);
        return parent;
      },
      itemId: holderId,
      kind: WebworkChangeKind.childrenChanged,
    );
  }

  /// Replaces the light item at [place] with [change]'s result (null removes
  /// it), writing the holder section's children.
  void _editInline(
    _ItemPlace place,
    ForgeText label,
    WebworkChangeOrigin origin,
    TomItem? Function(TomItem item) change, {
    required String itemId,
    required WebworkChangeKind kind,
  }) =>
      _replaceInline(place, label, origin, change, itemId: itemId, kind: kind);

  /// As [_editInline]; with [slot], the item is replaced by a reference slot
  /// to [slot] in its place.
  void _replaceInline(
    _ItemPlace place,
    ForgeText label,
    WebworkChangeOrigin origin,
    TomItem? Function(TomItem item) change, {
    String? slot,
    required String itemId,
    required WebworkChangeKind kind,
  }) {
    final section = sections[place.sectionId]!;
    final next = _rewriteSection(section.children, place.path, change, slot);
    setItemChildren(
      section.id,
      next,
      itemId: itemId,
      kind: kind,
      label: label,
      origin: origin,
    );
  }
}

/// Throws a [StateError] when making [containerId] contain [containedId]
/// would make an item contain itself through `children` or memberships
/// (D5 §6), naming the cycle by its headlines.
void webworkRefuseContainmentCycle(
  WebworkDocument document,
  String containerId,
  String containedId,
) {
  final path = containedId == containerId
      ? [containedId]
      : _containmentPath(document, containedId, containerId);
  if (path == null) return;
  final names = [
    for (final id in [containerId, ...path]) _headlineOf(document, id),
  ];
  throw StateError(
    'This would make "${_headlineOf(document, containerId)}" contain itself: '
    '${names.join(' → ')}',
  );
}

/// A [WebworkChild] for an item-model child: an inline item, or a slot.
WebworkChild webworkChildFromItemChild(TomItemChild child) => switch (child) {
  TomItemInline(:final item) => WebworkChild.inline(item),
  TomItemSlot(:final ref, :final embedded, :final alias) => WebworkChild(
    ref: WebworkRef.parse(ref),
    embedded: embedded,
    alias: alias,
  ),
};

/// A rich-text body holding [text], one paragraph per non-empty line, in the
/// stored `appflowy-doc/1` shape.
Map<String, Object?> webworkRichTextBodyOf(String text) => {
  'format': webworkDocFormat,
  'blocks': [
    for (final line in text.split('\n'))
      if (line.trim().isNotEmpty)
        {
          'id': _uuid.v4(),
          'type': WebworkBlockType.paragraph.wire,
          'data': {
            'delta': [
              {'insert': line.trim()},
            ],
          },
        },
  ],
};

String _headlineOf(WebworkDocument document, String id) {
  final headline = document.item(id)?.headline ?? '';
  return headline.isEmpty ? id : headline;
}

/// The containment edges of [document]: container → contained, through
/// `children` (slots and inline items, at every depth) and memberships
/// (container → member).
Map<String, Set<String>> _containment(WebworkDocument document) {
  final edges = <String, Set<String>>{};
  void add(String from, String to) => (edges[from] ??= {}).add(to);
  void memberships(TomItem item) {
    for (final m in item.memberships) {
      final WebworkRef ref;
      try {
        ref = WebworkRef.parse(m.ref);
      } on FormatException {
        continue;
      }
      if (ref.isInternal) add(ref.sectionId, item.id);
    }
  }

  void walkItem(TomItem item) {
    memberships(item);
    for (final child in item.container?.children ?? const <TomItemChild>[]) {
      switch (child) {
        case TomItemInline(item: final inner):
          add(item.id, inner.id);
          walkItem(inner);
        case TomItemSlot(:final ref):
          final WebworkRef parsed;
          try {
            parsed = WebworkRef.parse(ref);
          } on FormatException {
            continue;
          }
          if (parsed.isInternal) add(item.id, parsed.sectionId);
      }
    }
  }

  for (final section in document.sections.values) {
    memberships(section);
    for (final child in section.children) {
      if (child.isInline) {
        add(section.id, child.ref.sectionId);
        walkItem(child.item!);
      } else if (child.ref.isInternal) {
        add(section.id, child.ref.sectionId);
      }
    }
  }
  return edges;
}

/// A containment path from [from] down to [to] (ids, [from] first), or null.
List<String>? _containmentPath(
  WebworkDocument document,
  String from,
  String to,
) {
  final edges = _containment(document);
  final previous = <String, String>{};
  final queue = [from];
  final seen = {from};
  while (queue.isNotEmpty) {
    final at = queue.removeAt(0);
    if (at == to) {
      final path = [to];
      while (path.first != from) {
        path.insert(0, previous[path.first]!);
      }
      return path;
    }
    for (final next in edges[at] ?? const <String>{}) {
      if (seen.add(next)) {
        previous[next] = at;
        queue.add(next);
      }
    }
  }
  return null;
}

/// Every strongly connected set of [edges] that is a cycle: more than one
/// node, or one node with an edge to itself (Tarjan).
List<List<String>> _stronglyConnected(Map<String, List<String>> edges) {
  var counter = 0;
  final index = <String, int>{};
  final low = <String, int>{};
  final stack = <String>[];
  final onStack = <String>{};
  final cycles = <List<String>>[];

  void visit(String v) {
    index[v] = low[v] = counter++;
    stack.add(v);
    onStack.add(v);
    for (final w in edges[v] ?? const <String>[]) {
      if (!edges.containsKey(w)) continue;
      if (!index.containsKey(w)) {
        visit(w);
        low[v] = low[v]! < low[w]! ? low[v]! : low[w]!;
      } else if (onStack.contains(w)) {
        low[v] = low[v]! < index[w]! ? low[v]! : index[w]!;
      }
    }
    if (low[v] == index[v]) {
      final set = <String>[];
      String w;
      do {
        w = stack.removeLast();
        onStack.remove(w);
        set.add(w);
      } while (w != v);
      if (set.length > 1 || (edges[v] ?? const []).contains(v)) {
        cycles.add(set.reversed.toList());
      }
    }
  }

  for (final v in edges.keys) {
    if (!index.containsKey(v)) visit(v);
  }
  return cycles;
}

extension on WebworkDocument {
  Iterable<String> _allItemIds() sync* {
    for (final section in sections.values) {
      yield section.id;
      for (final child in section.children) {
        if (child.isInline) yield* _inlineIds(child.item!);
      }
    }
  }
}

Iterable<String> _inlineIds(TomItem item) sync* {
  yield item.id;
  for (final child in item.container?.children ?? const <TomItemChild>[]) {
    if (child is TomItemInline) yield* _inlineIds(child.item);
  }
}

/// The path to the light item [id] in [children], or null.
List<int>? _findInline(List<WebworkChild> children, String id) {
  for (var i = 0; i < children.length; i++) {
    final child = children[i];
    if (!child.isInline) continue;
    final item = child.item!;
    if (item.id == id) return [i];
    final below = _findInItem(item, id);
    if (below != null) return [i, ...below];
  }
  return null;
}

List<int>? _findInItem(TomItem item, String id) {
  final children = item.container?.children ?? const <TomItemChild>[];
  for (var i = 0; i < children.length; i++) {
    final child = children[i];
    if (child is! TomItemInline) continue;
    if (child.item.id == id) return [i];
    final below = _findInItem(child.item, id);
    if (below != null) return [i, ...below];
  }
  return null;
}

/// A copy of the light item at [path] of [children].
TomItem _inlineAt(List<WebworkChild> children, List<int> path) {
  var item = children[path.first].item!;
  for (final i in path.skip(1)) {
    item = (item.container!.children[i] as TomItemInline).item.copy();
  }
  return item;
}

/// [children] with the light item at [path] replaced by [change]'s result
/// (removed for null), or by a slot to [slot].
List<WebworkChild> _rewriteSection(
  List<WebworkChild> children,
  List<int> path,
  TomItem? Function(TomItem) change,
  String? slot,
) {
  final next = [...children];
  final at = path.first;
  final item = next[at].item!;
  if (path.length == 1) {
    if (slot != null) {
      next[at] = WebworkChild(ref: WebworkRef.section(slot));
      return next;
    }
    final changed = change(item);
    if (changed == null) {
      next.removeAt(at);
    } else {
      next[at] = WebworkChild.inline(changed);
    }
    return next;
  }
  next[at] = WebworkChild.inline(
    _rewriteItem(item, path.sublist(1), change, slot),
  );
  return next;
}

TomItem _rewriteItem(
  TomItem holder,
  List<int> path,
  TomItem? Function(TomItem) change,
  String? slot,
) {
  final children = [...holder.container!.children];
  final at = path.first;
  final item = (children[at] as TomItemInline).item.copy();
  if (path.length == 1) {
    if (slot != null) {
      children[at] = TomItemSlot(ref: '#$slot');
    } else {
      final changed = change(item);
      if (changed == null) {
        children.removeAt(at);
      } else {
        children[at] = TomItemInline(changed);
      }
    }
  } else {
    children[at] = TomItemInline(
      _rewriteItem(item, path.sublist(1), change, slot),
    );
  }
  return holder.copy()..container = TomItemContainer(children: children);
}

int _at(int? index, int length) =>
    index == null || index > length ? length : (index < 0 ? 0 : index);

bool _isEmptyBody(Object? body) => switch (body) {
  null => true,
  final String text => text.trim().isEmpty,
  final Map<Object?, Object?> map => map.isEmpty,
  _ => false,
};

/// [type] as a stored type's wire name; a computed type is refused with an
/// [ArgumentError] naming what it is computed from.
String _storedType(String type) {
  final known = TomItemType.tryWire(type);
  if (known == null || known.stored) return type;
  // Developer English: this refusal is a programming error (D2 §8.3).
  final from = switch (known) {
    TomItemType.journalEntry => 'journal membership',
    TomItemType.mindmapNode => 'mindmap home or membership',
    TomItemType.email => 'mail extension',
    _ => 'other fields',
  };
  throw ArgumentError.value(
    type,
    'type',
    'is computed from $from and is never stored',
  );
}

/// [types] in the stored order — the known types in their declared order,
/// unknown (later) ones after, as they were.
List<String> _ordered(List<String> types) {
  int rank(String t) {
    final known = TomItemType.tryWire(t);
    return known == null ? TomItemType.values.length : known.index;
  }

  final indexed = [for (var i = 0; i < types.length; i++) (i, types[i])];
  indexed.sort((a, b) {
    final r = rank(a.$2).compareTo(rank(b.$2));
    return r != 0 ? r : a.$1.compareTo(b.$1);
  });
  return [for (final (_, t) in indexed) t];
}

T _typed<T>(Object? value, TomItemExtension extension, T Function() empty) {
  if (value == null) return empty();
  if (value is T) return value as T;
  throw ArgumentError.value(
    value,
    'value',
    'is no value of the ${extension.name} extension',
  );
}
