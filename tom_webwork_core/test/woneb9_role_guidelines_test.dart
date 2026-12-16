/// 05a_woneb9: the uniform todo fields `role` and `guidelines` (D1 §3.5.7) —
/// carried on an item as the VS Code extension writes them, in every mode
/// (replace, add, remove), with one choice as a string and several as a list,
/// and accepted by the published section schema.
library;

import 'package:test/test.dart';
import 'package:tom_basics/utilities.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import 'support/published_schemas.dart';

final t0 = DateTime.utc(2026, 12, 16, 9);
const codec = WebworkSectionCodec();

WebworkSection _list() => WebworkSection(
  id: 'list1',
  headline: 'Errands',
  type: WebworkBodyKind.list,
  created: t0,
  updated: t0,
  children: [
    WebworkChild.inline(
      TomItem.fromMap({
        'id': 'i1',
        'title': 'Port the parser',
        'role': 'software_engineer',
        'guidelines': {
          'answer': 'brief',
          'dart': ['packages', 'flutter'],
          'js_ts': ['+react', '+node'],
          'night': 'remove',
        },
        'created': '2026-12-16T09:00:00Z',
        'updated': '2026-12-16T09:00:00Z',
      }),
    ),
  ],
);

void main() {
  test('WONEB9-1: an item\'s role and guidelines are written as the todo '
      'file writes them — one choice a string, several a list', () {
    final fragment = codec.encode(_list());
    expect(
      fragment,
      allOf(
        contains('role: software_engineer\n'),
        contains('answer: brief\n'),
        contains('night: remove\n'),
        contains('js_ts:\n'),
        contains('"+react"'),
      ),
    );
    expectMatchesSchema(sectionSchema, fragment, what: 'Item with guidelines');
  });

  test('WONEB9-2: they read back exactly, every mode kept', () {
    final fragment = codec.encode(_list());
    final back = codec.decode(fragment);
    final item = back.children.single.item!;
    expect(item.workflow?.role, 'software_engineer');
    expect(item.workflow?.guidelines, {
      'answer': ['brief'],
      'dart': ['packages', 'flutter'],
      'js_ts': ['+react', '+node'],
      'night': ['remove'],
    });
    expect(codec.encode(back), fragment);
  });

  test('WONEB9-3: a guidelines entry mixing the modes is refused, as the '
      'todo model refuses it', () {
    for (final bad in ['[brief, +terse]', '[remove, brief]']) {
      final mixed = codec
          .encode(_list())
          .replaceFirst('answer: brief', 'answer: $bad');
      expect(() => codec.decode(mixed), throwsA(anything), reason: bad);
      final instance = tomYamlToPlain(codec.decodeMap(mixed));
      expect(sectionSchema.validate(instance).isValid, isFalse, reason: bad);
    }
  });
}
