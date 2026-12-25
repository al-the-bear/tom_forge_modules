/// 05a_woneb20: the details editor's Agent section reached from Webwork's
/// three hosts in this package — the checklist row, the §7.2 board card
/// overlay and the D11 annotation row — each offered the roles and choices
/// the section editor host answers for the document, and each writing the
/// role and guidelines back through its own write path.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';
import 'package:tom_webwork_todos/tom_webwork_todos.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';

import 'woneprpb3_todos_widget_test.dart' show testScope;

const _idRoot = '00000000-0000-4000-8000-000000000001';
const _idTodos = '11111111-1111-4111-8111-111111111111';
const _idBoard = '22222222-2222-4222-8222-222222222222';

const _offers = TomTodoAgentOffers(
  roles: ['code_reviewer'],
  aspects: {
    'answer': ['brief'],
  },
);

/// A section editor host that answers only what these paths ask: the offers
/// for a document. Anything else is not called here.
class _OffersHost extends ChangeNotifier implements WebworkSectionEditorHost {
  final asked = <WebworkDocument>[];

  @override
  Future<TomTodoAgentOffers?> todoAgentOffersFor(
    WebworkDocument document,
  ) async {
    asked.add(document);
    return _offers;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

WebworkDocument _document({Map<String, Object?> extra = const {}}) {
  final d = WebworkDocument.of(
    rootId: _idRoot,
    sections: [
      WebworkSection(
        id: _idRoot,
        headline: 'Root',
        type: WebworkBodyKind.container,
      ),
    ],
  );
  for (final s in [
    WebworkSection(
      id: _idTodos,
      headline: 'Sprint items',
      type: WebworkBodyKind.list,
      children: webworkInlineItems([
        {
          'id': 'body-1',
          'title': 'From the body',
          'status': 'not-started',
          ...extra,
        },
      ]),
    ),
    WebworkSection(
      id: _idBoard,
      headline: 'Sprint board',
      type: WebworkBodyKind.kanban,
      content: {
        'columns': [
          {
            'name': 'Open',
            'match': {'status': 'not-started'},
          },
        ],
      },
    ),
  ]) {
    d
      ..attachSection(s)
      ..insertChild(_idRoot, null, WebworkRef(sectionId: s.id));
  }
  return d;
}

Widget _app(_OffersHost host, Widget child) => MaterialApp(
  home: Scaffold(
    body: WebworkSectionEditorScope(
      host: host,
      child: SizedBox(width: 1200, height: 1300, child: child),
    ),
  ),
);

Finder _key(String key) => find.byKey(Key(key));

/// In an open details editor: the offered role, the offered aspect in
/// Add mode with its offered choice, then Save.
Future<void> _setAgentFields(WidgetTester t) async {
  await t.ensureVisible(_key('tom-todo-details-agent'));
  await t.tap(find.text('Agent'));
  await t.pumpAndSettle();
  await t.tap(_key('tom-todo-details-role-offers'));
  await t.pumpAndSettle();
  await t.tap(find.text('code_reviewer').last);
  await t.pumpAndSettle();
  await t.ensureVisible(_key('tom-todo-details-aspect-offers'));
  await t.tap(_key('tom-todo-details-aspect-offers'));
  await t.pumpAndSettle();
  await t.tap(find.text('answer').last);
  await t.pumpAndSettle();
  await t.ensureVisible(_key('tom-todo-details-mode-answer'));
  await t.tap(
    find.descendant(
      of: _key('tom-todo-details-mode-answer'),
      matching: find.text('Add'),
    ),
  );
  await t.pumpAndSettle();
  await t.tap(_key('tom-todo-details-choice-offers-answer'));
  await t.pumpAndSettle();
  await t.tap(find.text('brief').last);
  await t.pumpAndSettle();
  await t.tap(_key('tom-todo-details-save'));
  await t.pumpAndSettle();
}

void _expectSet(TomItem item) {
  expect(item.workflow!.role, 'code_reviewer');
  expect(item.workflow!.guidelines, {
    'answer': ['+brief'],
  });
}

TomItem _bodyItem(WebworkDocument document) =>
    document.sections[_idTodos]!.children.single.item!;

void main() {
  testWidgets('WONEB20-1: the checklist row', (t) async {
    t.view.physicalSize = const Size(1200, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final document = _document();
    final host = _OffersHost();
    await t.pumpWidget(
      _app(host, WebworkTodoSectionView(section: document.sections[_idTodos]!)),
    );
    await t.tap(find.byTooltip('Todo options').first);
    await t.pumpAndSettle();
    await t.tap(_key('tom-todo-details'));
    await t.pumpAndSettle();
    await _setAgentFields(t);
    expect(host.asked, [document]);
    _expectSet(_bodyItem(document));
  });

  testWidgets('WONEB20-2: the board card overlay', (t) async {
    t.view.physicalSize = const Size(1200, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final document = _document();
    final host = _OffersHost();
    await t.pumpWidget(
      _app(
        host,
        WebworkBoardView(
          document: document,
          section: document.sections[_idBoard]!,
          scope: testScope((ref) => document.resolveRef(ref)),
        ),
      ),
    );
    await t.tap(find.text('From the body'));
    await t.pumpAndSettle();
    await t.tap(_key('webwork-board-details'));
    await t.pumpAndSettle();
    await _setAgentFields(t);
    expect(host.asked, [document]);
    _expectSet(_bodyItem(document));
  });

  testWidgets('WONEB20-3: the annotation row reports the fields in its copy', (
    t,
  ) async {
    t.view.physicalSize = const Size(1200, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final document = _document();
    final host = _OffersHost();
    final todo = TomItem(id: 'anch-1', headline: 'Anchored');
    TomItem? reported;
    await t.pumpWidget(
      _app(
        host,
        WebworkAnnotationTodoRow(
          data: TomAnnotationTodoContext(
            todo: todo,
            readOnly: false,
            onChanged: (item) => reported = item,
            anchor: 'anchor',
            subject: document.sections[_idTodos],
          ),
        ),
      ),
    );
    await t.tap(find.byTooltip('Todo options').first);
    await t.pumpAndSettle();
    await t.tap(_key('tom-todo-details'));
    await t.pumpAndSettle();
    await _setAgentFields(t);
    expect(host.asked, [document]);
    _expectSet(reported!);
    expect(todo.workflow?.role, isNull);
  });

  testWidgets('WONEB20-4: the role and the aspect count show as badges on '
      'the checklist row', (t) async {
    final document = _document(
      extra: {
        'role': 'code_reviewer',
        'guidelines': {'night': 'remove'},
      },
    );
    await t.pumpWidget(
      _app(
        _OffersHost(),
        WebworkTodoSectionView(section: document.sections[_idTodos]!),
      ),
    );
    expect(_key('tom-todo-role-body-1'), findsOneWidget);
    expect(_key('tom-todo-guidelines-body-1'), findsOneWidget);
  });
}
