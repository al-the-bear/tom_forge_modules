/// woneprpd81 — every registered body renders where nothing bounds its height.
///
/// The section frame (the Webwork strategy, section 3.7) lays a body out inside
/// a `Column`, which hands a non-flex child an unbounded height. A body built
/// around `Expanded` there does not look wrong — it asserts during layout, and
/// the section is a red box in every place it is embedded and in the board's
/// D8 §7.2 card overlay, which draws the card's section through the same frame.
/// The calendar and the script body decide this themselves (fill where there is
/// a bottom, take a slice where there is not); this file asserts the property
/// for **every** type the real registration serves, through the real shell,
/// embedding each in a text host. The stub bodies the content packages' own
/// overlay tests register cannot see it — which is how a checklist that had
/// never been drawn inside a frame passed every test it had.
library;

import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';
import 'package:tom_webwork_views/tom_webwork_views.dart';
import 'package:tom_webwork_structure/tom_webwork_structure.dart';

const locator = 'd81.webwork';
const idRoot = 'd8100000-0000-4000-8000-000000000001';
const idHost = 'd8100000-0000-4000-8000-000000000002';
const idPart = 'd8100000-0000-4000-8000-000000000003';
const idTodoForBoard = 'd8100000-0000-4000-8000-000000000004';
const idChild = 'd8100000-0000-4000-8000-000000000005';

/// Today at noon, in UTC, so the calendar's day list holds the appointment.
final DateTime noon = () {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, 12).toUtc();
}();

/// One section per type, each holding something visible, plus the marker text
/// the case looks for once the embed has rendered.
({Map<String, Object?> content, String marker}) fixture(
  WebworkBodyKind type,
) => switch (type) {
  WebworkBodyKind.richtext => (
    content: {
      'blocks': [
        {
          'id': 'blk-p',
          'type': 'paragraph',
          'data': {
            'delta': [
              {'insert': 'Part text'},
            ],
          },
        },
      ],
    },
    marker: 'Part text',
  ),
  WebworkBodyKind.spreadsheet => (
    content: {
      'columns': [
        {'key': 'A'},
      ],
      'cells': {
        'A1': {'value': 4242},
      },
    },
    marker: '4242',
  ),
  WebworkBodyKind.list => (
    content: {
      'items': [
        {'id': 'i1', 'title': 'Embedded item', 'status': 'not-started'},
      ],
    },
    marker: 'Embedded item',
  ),
  WebworkBodyKind.kanban => (
    content: {
      'columns': [
        {
          'name': 'Open column',
          'match': {'status': 'not-started'},
        },
      ],
    },
    marker: 'Open column',
  ),
  WebworkBodyKind.calendar => (
    content: {
      'appointments': [
        {
          'id': 'a1',
          'title': 'Embedded review',
          'start': CalendarAppointment.encodeTime(noon),
          'end': CalendarAppointment.encodeTime(
            noon.add(const Duration(hours: 1)),
          ),
        },
      ],
    },
    marker: 'Embedded review',
  ),
  WebworkBodyKind.dataset => (
    content: {
      'schema': [
        {'name': 'name', 'type': 'text'},
      ],
      'records': [
        {'id': '00000000-0000-4000-8000-0000000000e1', 'name': 'Acme Embedded'},
      ],
    },
    marker: 'Acme Embedded',
  ),
  WebworkBodyKind.script => (
    content: {'language': 'dart', 'source': 'void main() => print(4243);\n'},
    marker: '4243',
  ),
  WebworkBodyKind.container => (content: {}, marker: 'Child section'),
  WebworkBodyKind.password => (
    content: {
      'fields': {'UserName': 'alice'},
    },
    // The D10 projection (woneqr49): the headline, and where the fields are.
    marker: 'its fields are shown in its own tab',
  ),
  // The wave-1b bodies without an editor yet: each embeds as the fallback.
  WebworkBodyKind.md ||
  WebworkBodyKind.journal ||
  WebworkBodyKind.mindmap ||
  WebworkBodyKind.smartlist => (
    content: const {},
    marker: 'No editor registered for "${type.name}" sections.',
  ),
  // D41 §7 (07_woneb10): the contacts by name.
  WebworkBodyKind.contacts => (
    content: const {
      'contacts': [
        {'uid': 'urn:uuid:ada', 'fn': 'Ada Lovelace'},
      ],
    },
    marker: 'Ada Lovelace',
  ),
  // An opaque section (D6 §1) embeds as the attachment view (D2 §2.5).
  WebworkBodyKind.foreign => (
    content: WebworkOpaqueBody.of(
      'application/vnd.example.diagram+yaml',
      'id: $idPart\nheadline: Part\nbody_type: application/vnd.example.diagram+yaml\n',
    ),
    marker: 'application/vnd.example.diagram+yaml',
  ),
};

WebworkDocument doc(WebworkBodyKind type) {
  final part = fixture(type);
  final d = WebworkDocument.of(
    rootId: idRoot,
    sections: [
      WebworkSection(
        id: idRoot,
        headline: 'Root',
        type: WebworkBodyKind.container,
      ),
      WebworkSection(
        id: idHost,
        headline: 'Host',
        type: WebworkBodyKind.richtext,
        content: {
          'blocks': [
            {
              'id': 'blk-host',
              'type': 'paragraph',
              'data': {
                'delta': [
                  {'insert': 'Host text'},
                ],
              },
            },
          ],
        },
      ),
      WebworkSection(
        id: idPart,
        headline: 'Part',
        type: type,
        // A list's items are its inline children (D1 §7.3).
        content: type == WebworkBodyKind.list ? null : part.content,
        children: type == WebworkBodyKind.list
            ? webworkInlineItems(part.content['items']! as List)
            : type == WebworkBodyKind.container
            ? const [WebworkChild(ref: WebworkRef(sectionId: idChild))]
            : const [],
      ),
      WebworkSection(
        id: idChild,
        headline: 'Child section',
        type: WebworkBodyKind.richtext,
      ),
      WebworkSection(
        id: idTodoForBoard,
        headline: 'Sprint',
        type: WebworkBodyKind.list,
        children: webworkInlineItems([
          {'id': 'b1', 'title': 'Board card', 'status': 'not-started'},
        ]),
      ),
    ],
  );
  d.insertChild(idRoot, null, const WebworkRef(sectionId: idHost));
  d.insertChild(idRoot, null, const WebworkRef(sectionId: idPart));
  d.insertChild(idRoot, null, const WebworkRef(sectionId: idTodoForBoard));
  webworkInsertReference(
    host: d.sections[idHost]!,
    ref: WebworkRef.section(idPart),
    newId: () => 'blk-embed',
  );
  d.markClean();
  return d;
}

Future<WebworkAppState> open(WidgetTester tester, WebworkBodyKind type) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final state = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: const [TomLocalFileSystemStorage()],
    ),
    keys: keys,
  );
  addTearDown(state.dispose);
  registerWebworkContentViews(state);
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: state,
        child: const Scaffold(body: SafeArea(child: WebworkShell())),
      ),
    ),
  );
  state.workspace.openDocument(
    WebworkOpenDocument(locator: locator, document: doc(type)),
  );
  state.tabs.openSection(locator: locator, sectionId: idHost);
  await tester.pumpAndSettle();
  return state;
}

void main() {
  // Total over the enum: a tenth type is a case here on the day it is added,
  // because `fixture` is an exhaustive switch.
  for (final type in WebworkBodyKind.values) {
    testWidgets('D81-12/${type.name}: a ${type.name} section embedded in a '
        'text host renders without a layout assertion [0930]', (tester) async {
      await open(tester, type);
      expect(tester.takeException(), isNull);
      // One frame for the embedded part; a container part also frames each
      // of its children inside it (wonetestb1).
      expect(
        find.byType(WebworkSectionView),
        type == WebworkBodyKind.container ? findsNWidgets(2) : findsOneWidget,
      );
      expect(
        find.textContaining(fixture(type).marker),
        findsWidgets,
        reason: 'it has to actually render, not merely avoid throwing',
      );
    });
  }
}
