/// doccheck1 — D2 §8.2's `itemChanged` and the event's `itemId`.
///
/// An inline item's fields changing is `itemChanged`, naming the item in
/// `itemId` and the section whose part holds it in `sectionId`; adding,
/// removing or moving one is `childrenChanged`, naming it too. The same
/// field change on a section stays `metaChanged`. The indexes that follow a
/// list's items (or a todo anywhere) converge on both kinds.
library;

import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const _root = '00000000-0000-4000-8000-000000000401';
const _list = '00000000-0000-4000-8000-000000000402';
const _notes = '00000000-0000-4000-8000-000000000403';

WebworkDocument _document() {
  final d = WebworkDocument(rootId: _root);
  d.attachSection(
    WebworkSection(
      id: _root,
      headline: 'Root',
      type: WebworkBodyKind.container,
    ),
  );
  d.attachSection(
    WebworkSection(
      id: _list,
      headline: 'Tasks',
      type: WebworkBodyKind.list,
      children: webworkInlineItems([
        {'id': '$_list-a', 'title': 'Alpha', 'status': 'not-started'},
      ]),
    ),
  );
  d.attachSection(
    WebworkSection(id: _notes, headline: 'Notes', type: WebworkBodyKind.md),
  );
  d.markClean();
  return d;
}

List<WebworkChangeEvent> _observe(WebworkDocument document) {
  final events = <WebworkChangeEvent>[];
  document.changes.listen(events.add);
  return events;
}

List<String> _shape(WebworkItemIndex index) =>
    index.entries.map((e) => '${e.ownerId}/${e.payload.headline}').toList();

List<String> _fromScratch(WebworkDocument document) =>
    _shape(WebworkItemIndex.build(sections: document.sections.values.toList()));

void main() {
  test('DOCCHECK1-1: an inline item\'s field edit is itemChanged, naming the '
      'item and its holder', () {
    final document = _document();
    final events = _observe(document);

    document.updateItem('$_list-a', (item) => item.headline = 'Renamed');

    final event = events.single;
    expect(event.kind, WebworkChangeKind.itemChanged);
    expect(event.itemId, '$_list-a');
    expect(event.sectionId, _list);
    expect(event.isSectionScoped, isTrue);
    expect(event.origin, WebworkChangeOrigin.user);
  });

  test('DOCCHECK1-2: adding and removing an inline item is childrenChanged, '
      'naming the item', () {
    final document = _document();
    final events = _observe(document);

    final id = document.createItem(_notes, headline: 'New');
    document.deleteItem(id);

    expect(
      [for (final e in events) e.kind],
      [WebworkChangeKind.childrenChanged, WebworkChangeKind.childrenChanged],
    );
    expect([for (final e in events) e.itemId], [id, id]);
    expect([for (final e in events) e.sectionId], [_notes, _notes]);
  });

  test('DOCCHECK1-3: the same edit on a section is metaChanged with no '
      'itemId; a slot edit names no item', () {
    final document = _document();
    final events = _observe(document);

    document.updateItem(_notes, (item) => item.summary = 'A summary');
    document.insertChild(_root, null, const WebworkRef(sectionId: _notes));

    expect(
      [for (final e in events) e.kind],
      [WebworkChangeKind.metaChanged, WebworkChangeKind.childrenChanged],
    );
    expect([for (final e in events) e.itemId], [null, null]);
  });

  test('DOCCHECK1-4: the todo index converges on an inline item\'s field '
      'edit, in a list and in a section that is not one', () async {
    final document = _document();
    final index = WebworkItemIndex.build(
      sections: document.sections.values.toList(),
    );
    document.changes.listen((event) => index.applyEvent(event, document));

    document.updateItem('$_list-a', (item) => item.headline = 'Renamed');
    final todo = document.createItem(_notes, headline: 'Call back');
    document.addItemType(todo, 'todo');
    document.updateItem(todo, (item) => item.headline = 'Call back today');
    await pumpEventQueue();

    expect(_shape(index), _fromScratch(document));
    expect(_shape(index), contains('$_list/Renamed'));
    expect(_shape(index), contains('$_notes/Call back today'));
  });
}
