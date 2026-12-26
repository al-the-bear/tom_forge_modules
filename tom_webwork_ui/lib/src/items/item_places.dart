/// Where an item appears, for the Links tab (D4 §2.1): its home, the lists,
/// journals and mindmaps it is a member of, the boards that show it, its
/// calendar days, the other places that embed it, its dependencies and
/// `blocked_by`, and the contacts it names. Read from the open documents;
/// plain values, so the tab and its tests read the same answer.
library;

import 'package:flutter/foundation.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import 'item_views.dart';

/// What a place is.
enum WebworkItemPlaceKind {
  /// The section or list it lives in.
  home,

  /// A list it is a member of.
  list,

  /// A journal it is an entry of.
  journal,

  /// A mindmap it is a node of.
  mindmap,

  /// A board that shows it as a card.
  board,

  /// A day of the calendar it shows on: its start, due day or a reminder.
  calendarDay,

  /// Another place that embeds it by reference.
  document,

  /// An item it depends on.
  dependency,

  /// An item it is blocked by.
  blocker,

  /// A contact it names.
  contact,
}

/// One place of an item.
@immutable
class WebworkItemPlace {
  const WebworkItemPlace({
    required this.kind,
    required this.label,
    this.where,
    this.target,
    this.day,
    this.missing = false,
  });

  final WebworkItemPlaceKind kind;

  /// What the entry shows: a section's headline, an item's, a contact's name.
  final String label;

  /// The document it is in, as a locator, when not the item's own.
  final String? where;

  /// What the entry opens; null for a contact or a day.
  final WebworkItemRef? target;

  /// The day, for a calendar day.
  final DateTime? day;

  /// A dependency or blocker that names no open item.
  final bool missing;

  @override
  bool operator ==(Object other) =>
      other is WebworkItemPlace &&
      other.kind == kind &&
      other.label == label &&
      other.where == where &&
      other.target == target &&
      other.day == day &&
      other.missing == missing;

  @override
  int get hashCode => Object.hash(kind, label, where, target, day, missing);

  @override
  String toString() =>
      'WebworkItemPlace(${kind.name} "$label"'
      '${target == null ? '' : ' → $target'}${day == null ? '' : ' $day'})';
}

/// Every place of [ref] among [documents] (locator → document), in the
/// order the tab shows them; empty when the item is not open.
List<WebworkItemPlace> webworkItemPlaces(
  Map<String, WebworkDocument> documents,
  WebworkItemRef ref, {
  DateTime? today,
}) {
  final document = documents[ref.locator];
  final item = document?.item(ref.itemId);
  if (document == null || item == null) return const [];
  String name(WebworkDocument d, String id) {
    final headline = d.item(id)?.headline ?? '';
    return headline.isEmpty ? id : headline;
  }

  final holder = document.holderOf(ref.itemId)!;
  final places = <WebworkItemPlace>[
    WebworkItemPlace(
      kind: WebworkItemPlaceKind.home,
      label: holder.id == ref.itemId
          ? name(document, document.slotOf(ref.itemId)?.parentId ?? ref.itemId)
          : name(document, holder.id),
      target: WebworkItemRef(
        locator: ref.locator,
        itemId: holder.id == ref.itemId
            ? document.slotOf(ref.itemId)?.parentId ?? ref.itemId
            : holder.id,
      ),
    ),
  ];

  // Memberships: the lists, journals and mindmaps it belongs to.
  for (final membership in item.memberships) {
    final section = webworkResolveSectionRef(
      documents,
      ref.locator,
      membership.ref,
    );
    if (section == null) continue;
    final locator = _locatorOf(documents, section);
    places.add(
      WebworkItemPlace(
        kind: section.type == WebworkBodyKind.journal
            ? WebworkItemPlaceKind.journal
            : section.type == WebworkBodyKind.mindmap
            ? WebworkItemPlaceKind.mindmap
            : WebworkItemPlaceKind.list,
        label: name(documents[locator]!, section.id),
        where: locator == ref.locator ? null : locator,
        target: WebworkItemRef(locator: locator, itemId: section.id),
      ),
    );
  }

  // Boards: every board of the open documents whose projection shows it.
  for (final MapEntry(key: locator, value: d) in documents.entries) {
    for (final section in d.sections.values) {
      if (section.type != WebworkBodyKind.kanban) continue;
      final bool shown;
      try {
        shown = _shows(d, section, ref.itemId, today);
      } on Object {
        // A board that cannot be projected shows nothing; Problems says why.
        continue;
      }
      if (!shown) continue;
      places.add(
        WebworkItemPlace(
          kind: WebworkItemPlaceKind.board,
          label: name(d, section.id),
          where: locator == ref.locator ? null : locator,
          target: WebworkItemRef(locator: locator, itemId: section.id),
        ),
      );
    }
  }

  // Calendar days: its start, its due day and the days its reminders ring.
  final days = <DateTime>{
    ?item.start,
    ?item.due,
    for (final reminder in item.reminders)
      if (reminder.at case final at? when DateTime.tryParse(at) != null)
        _dayOf(DateTime.parse(at)),
  };
  for (final day in days.toList()..sort()) {
    places.add(
      WebworkItemPlace(
        kind: WebworkItemPlaceKind.calendarDay,
        label: _isoDate(day),
        day: day,
      ),
    );
  }

  // Other places embedding it: a reference slot naming it anywhere but its
  // own parent.
  final ownParent = document.slotOf(ref.itemId)?.parentId;
  for (final MapEntry(key: locator, value: d) in documents.entries) {
    for (final section in d.sections.values) {
      if (locator == ref.locator && section.id == ownParent) continue;
      for (final child in section.children) {
        if (child.isInline || child.ref.sectionId != ref.itemId) continue;
        places.add(
          WebworkItemPlace(
            kind: WebworkItemPlaceKind.document,
            label: name(d, section.id),
            where: locator == ref.locator ? null : locator,
            target: WebworkItemRef(locator: locator, itemId: section.id),
          ),
        );
      }
    }
  }

  // Dependencies and blockers, each resolved among the open documents.
  void related(WebworkItemPlaceKind kind, Iterable<String> ids) {
    for (final id in ids) {
      if (id.isEmpty) continue;
      final found = _find(documents, ref.locator, id);
      places.add(
        found == null
            ? WebworkItemPlace(kind: kind, label: id, missing: true)
            : WebworkItemPlace(
                kind: kind,
                label: name(documents[found]!, id),
                where: found == ref.locator ? null : found,
                target: WebworkItemRef(locator: found, itemId: id),
              ),
      );
    }
  }

  related(WebworkItemPlaceKind.dependency, item.dependencies);
  related(WebworkItemPlaceKind.blocker, item.blockedBy);

  // The contacts it names: its assignees and the people of its mail.
  final people = item.people;
  final named = <TomItemAddress>[
    ...item.assignees,
    if (people != null) ...[
      ?people.from,
      ...people.to,
      ...people.cc,
      ...people.bcc,
    ],
  ];
  final seen = <String>{};
  for (final address in named) {
    if (address.contact == null) continue;
    if (!seen.add(address.contact!)) continue;
    places.add(
      WebworkItemPlace(
        kind: WebworkItemPlaceKind.contact,
        label: address.name ?? address.address,
        where: address.contact,
      ),
    );
  }
  return places;
}

String _locatorOf(Map<String, WebworkDocument> documents, WebworkSection s) {
  for (final MapEntry(:key, :value) in documents.entries) {
    if (identical(value.sections[s.id], s)) return key;
  }
  for (final MapEntry(:key, :value) in documents.entries) {
    if (value.sections.containsKey(s.id)) return key;
  }
  return documents.keys.first;
}

/// The open document holding the item [id], [home] first.
String? _find(Map<String, WebworkDocument> documents, String home, String id) {
  if (documents[home]?.item(id) != null) return home;
  for (final MapEntry(:key, :value) in documents.entries) {
    if (value.item(id) != null) return key;
  }
  return null;
}

/// Whether [board] shows [itemId] as a card: an item card naming it, or a
/// record card standing for it (a placeholder has no record).
bool _shows(
  WebworkDocument document,
  WebworkSection board,
  String itemId,
  DateTime? today,
) {
  final projection = webworkBoardProjection(
    document: document,
    boardSection: board,
    today: today,
  );
  for (final column in projection.columns) {
    for (final card in column.cards) {
      if (card.itemId == itemId) return true;
      if (card.itemId == null &&
          card.record != null &&
          card.recordId == itemId) {
        return true;
      }
    }
  }
  return false;
}

DateTime _dayOf(DateTime at) {
  final u = at.toUtc();
  return DateTime.utc(u.year, u.month, u.day);
}

String _isoDate(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';
