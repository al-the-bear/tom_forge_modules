/// webwork 05a_woneb1 — D1 §8.3, the merge per item id (format 2.0).
///
///  1. The unit is the item: sections and the light items inline in them.
///     An edit to a light item is not an edit to its list, and reordering a
///     list is not an edit to its items.
///  2. Field by field, inside the groups key by key; `body`, `children`,
///     `memberships` and `presentation` whole.
///  3. A field both sides changed differently is a conflict: the newer side
///     wins it, the other side's version is retained; a light item's on its
///     holder. A deletion never outranks an edit, and a kept light item goes
///     back at the end of its holder.
///  5. Derived fields are never merged.
library;

import 'package:test/test.dart';
import 'package:tom_core_sync/tom_core_sync.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

final t0 = DateTime.utc(2026, 12, 15, 9);
final tOurs = DateTime.utc(2026, 12, 15, 10);
final tTheirs = DateTime.utc(2026, 12, 15, 11);

const idRoot = 'b2000000-0000-4000-8000-000000000001';
const idList = 'b2000000-0000-4000-8000-000000000002';
const idNote = 'b2000000-0000-4000-8000-000000000003';

TomItem item(
  String id,
  String headline, {
  DateTime? due,
  TomTodoStatus status = TomTodoStatus.notStarted,
  DateTime? updated,
}) => TomItem(
  id: id,
  headline: headline,
  status: status,
  due: due,
  created: t0,
  updated: updated ?? t0,
);

WebworkDocument base() => WebworkDocument(rootId: idRoot)
  ..attachSection(
    WebworkSection(
      id: idRoot,
      headline: 'Root',
      type: WebworkBodyKind.container,
      created: t0,
      updated: t0,
      children: [
        WebworkChild(ref: WebworkRef.section(idList)),
        WebworkChild(ref: WebworkRef.section(idNote)),
      ],
    ),
  )
  ..attachSection(
    WebworkSection(
      id: idList,
      headline: 'Errands',
      type: WebworkBodyKind.list,
      created: t0,
      updated: t0,
      children: webworkInlineItems([
        item('a', 'Stamps'),
        item('b', 'Bread'),
        item('c', 'Milk'),
      ]),
    ),
  )
  ..attachSection(
    WebworkSection(
      id: idNote,
      headline: 'Note',
      type: WebworkBodyKind.md,
      created: t0,
      updated: t0,
      content: WebworkTextBody.of('Hello\n'),
    ),
  )
  ..markClean();

List<TomItem> items(WebworkDocument doc) =>
    const WebworkTodoCodec().listFromSection(doc.sections[idList]!).items;

/// [doc] with the list's items replaced by [next].
void setItems(WebworkDocument doc, List<TomItem> next, DateTime at) {
  final list = doc.sections[idList]!;
  doc.setChildren(
    idList,
    const WebworkTodoCodec().childrenFromList(
      WebworkTodoList(items: next),
      existing: list.children,
    ),
  );
}

/// One edited item [id] of [doc]'s list, the rest unchanged.
List<TomItem> edit(
  WebworkDocument doc,
  String id,
  TomItem Function(TomItem) change,
) => [for (final i in items(doc)) i.id == id ? change(i) : i];

TomItem changed(TomItem i, {String? headline, DateTime? due, DateTime? at}) {
  final copy = i.copy();
  if (headline != null) copy.headline = headline;
  if (due != null) copy.due = due;
  copy.updated = at ?? copy.updated;
  return copy;
}

void main() {
  test('WONEBF1-M1: one side edits a light item\'s due date, the other its '
      'headline — both are kept, no conflict, the list is not conflicted',
      () {
    final b = base();
    final ours = b.clone();
    final theirs = b.clone();
    setItems(
      ours,
      edit(ours, 'a', (i) => changed(i, due: DateTime.utc(2026, 12, 20), at: tOurs)),
      tOurs,
    );
    setItems(
      theirs,
      edit(theirs, 'a', (i) => changed(i, headline: 'Stamps x10', at: tTheirs)),
      tTheirs,
    );
    final result = webworkMergeDocuments(ours, theirs, base: b);
    final a = items(result.merged).firstWhere((i) => i.id == 'a');
    expect(a.headline, 'Stamps x10');
    expect(a.due, DateTime.utc(2026, 12, 20));
    expect(a.updated, tTheirs, reason: 'the newer side\'s stamp');
    expect(result.conflicts, isEmpty);
  });

  test('WONEBF1-M2: one side reorders the list, the other edits an item in '
      'it — the order and the edit are both kept', () {
    final b = base();
    final ours = b.clone();
    final theirs = b.clone();
    final current = items(ours);
    setItems(ours, [current[2], current[0], current[1]], tOurs);
    setItems(
      theirs,
      edit(theirs, 'b', (i) => changed(i, headline: 'Rye bread', at: tTheirs)),
      tTheirs,
    );
    final result = webworkMergeDocuments(ours, theirs, base: b);
    expect([for (final i in items(result.merged)) i.id], ['c', 'a', 'b']);
    expect(items(result.merged)[2].headline, 'Rye bread');
    expect(result.conflicts, isEmpty);
  });

  test('WONEBF1-M3: both sides change one field of a light item differently — '
      'a conflict on its holder, the newer side wins, the loser retained', () {
    final b = base();
    final ours = b.clone();
    final theirs = b.clone();
    setItems(
      ours,
      edit(ours, 'c', (i) => changed(i, headline: 'Oat milk', at: tOurs)),
      tOurs,
    );
    setItems(
      theirs,
      edit(theirs, 'c', (i) => changed(i, headline: 'Soy milk', at: tTheirs)),
      tTheirs,
    );
    final result = webworkMergeDocuments(ours, theirs, base: b);
    expect(items(result.merged).firstWhere((i) => i.id == 'c').headline,
        'Soy milk');
    expect(result.conflicts.single.key, idList);
    final loser = result.conflicts.single.loser!;
    expect(
      const WebworkTodoCodec()
          .listFromSection(loser)
          .items
          .firstWhere((i) => i.id == 'c')
          .headline,
      'Oat milk',
    );
    expect(result.merged.conflictFor(idList), isNotNull);
  });

  test('WONEBF1-M4: one side deletes a light item the other edits — the edit '
      'is kept silently, back at the end of the list', () {
    final b = base();
    final ours = b.clone();
    final theirs = b.clone();
    setItems(ours, [for (final i in items(ours)) if (i.id != 'a') i], tOurs);
    setItems(
      theirs,
      edit(theirs, 'a', (i) => changed(i, headline: 'Stamps!', at: tTheirs)),
      tTheirs,
    );
    final result = webworkMergeDocuments(ours, theirs, base: b);
    expect([for (final i in items(result.merged)) i.id], ['b', 'c', 'a']);
    expect(items(result.merged).last.headline, 'Stamps!');
    expect(result.conflicts, isEmpty);
  });

  test('WONEBF1-M5: two sections edited in different fields merge without a '
      'conflict; the same field differently conflicts', () {
    final b = base();
    final ours = b.clone()..updateHeadline(idNote, 'Note (ours)');
    final theirs = b.clone()..updateContent(idNote, WebworkTextBody.of('Bye\n'));
    final merged = webworkMergeDocuments(ours, theirs, base: b);
    expect(merged.merged.sections[idNote]!.headline, 'Note (ours)');
    expect(merged.merged.sections[idNote]!.content, WebworkTextBody.of('Bye\n'));
    expect(merged.conflicts, isEmpty);

    final ours2 = b.clone()..updateHeadline(idNote, 'Mine');
    final theirs2 = b.clone()..updateHeadline(idNote, 'Yours');
    final conflicting = webworkMergeDocuments(ours2, theirs2, base: b);
    expect(conflicting.conflicts.single.key, idNote);
  });

  test('WONEBF1-M6: a derived field never reaches the merged records — '
      '`blocking` is not written whatever a side held', () {
    final b = base();
    final ours = b.clone();
    final theirs = b.clone();
    final blocking = items(ours).first.copy()..blocking = ['b'];
    setItems(ours, [blocking, ...items(ours).skip(1)], tOurs);
    final result = webworkMergeDocuments(ours, theirs, base: b);
    final fragment = const WebworkSectionCodec().encode(
      result.merged.sections[idList]!,
    );
    expect(fragment, isNot(contains('blocking')));
  });

  test('WONEBF1-M7: copies of different majors are refused before any item is '
      'compared', () {
    final b = base();
    final theirs = b.clone()..formatVersion = '3.0';
    expect(
      () => webworkMergeDocuments(b.clone(), theirs, base: b),
      throwsA(isA<TomMergeRefusedException>()),
    );
  });
}
