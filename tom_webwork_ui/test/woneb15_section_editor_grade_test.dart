/// webwork 05d_woneb15 — the standalone shell grades a section tab by its
/// editor (`app_webwork/_agent_guidelines/ui_authorization.md` § The grades
/// of a Webwork editor).
///
/// Each body type's section editor is `tom_webwork_ui.editors.<type>Editor`.
/// Below `full` the tab holds its document read-only (`read`, `disabled`);
/// at `none` it shows the not-permitted text instead of the body. The hold
/// follows the grade while the tab is shown and goes when the tab closes.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _idRoot = 'b1500000-0000-4000-8000-000000000001';
const _idText = 'b1500000-0000-4000-8000-000000000002';
const _idSheet = 'b1500000-0000-4000-8000-000000000003';
const _locator = 'graded.webwork';
const _richtext = 'tom_webwork_ui.editors.richtextEditor';

WebworkDocument _document() {
  final d = WebworkDocument(rootId: _idRoot)
    ..attachSection(
      WebworkSection(
        id: _idRoot,
        headline: 'Root',
        type: WebworkBodyKind.container,
      ),
    )
    ..attachSection(
      WebworkSection(
        id: _idText,
        headline: 'Notes',
        type: WebworkBodyKind.richtext,
      ),
    )
    ..attachSection(
      WebworkSection(
        id: _idSheet,
        headline: 'Budget',
        type: WebworkBodyKind.spreadsheet,
      ),
    );
  d.insertChild(_idRoot, null, WebworkRef(sectionId: _idText));
  d.insertChild(_idRoot, null, WebworkRef(sectionId: _idSheet));
  d.markClean();
  return d;
}

/// A body that says whether it was built read-only.
Widget _body(BuildContext context, WebworkContentViewContext data) => Text(
  '${data.section.headline}: ${data.readOnly ? 'read-only' : 'editable'}',
);

WebworkAppState _state() {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final state = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(keys: keys, backends: const []),
    keys: keys,
  );
  state.registry
    ..register(WebworkBodyKind.richtext.bodyType, _body)
    ..register(WebworkBodyKind.spreadsheet.bodyType, _body);
  state.workspace.openDocument(
    WebworkOpenDocument(locator: _locator, document: _document()),
  );
  return state;
}

Future<WebworkAppState> _show(WidgetTester tester, String sectionId) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = _state();
  addTearDown(state.dispose);
  state.tabs.openSection(locator: _locator, sectionId: sectionId);
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: state,
        child: const Scaffold(
          body: WebworkResourcesScope(child: WebworkDocumentView(documentLocator: _locator)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return state;
}

void _grade(Map<String, TomAuthState> grades) =>
    TomAuthorization.adapter = GradesAuthorizationAdapter(grades);

void main() {
  tearDown(TomAuthorization.reset);

  test('WONEB15-1: each body type has its section editor element, named in '
      'the reader\'s words', () {
    expect(
      webworkSectionEditorAuthId(WebworkBodyKind.richtext),
      'editors.richtextEditor',
    );
    expect(
      webworkSectionEditorTitle(WebworkBodyKind.spreadsheet),
      'Spreadsheet editor',
    );
    for (final kind in WebworkBodyKind.values) {
      expect(webworkSectionEditorTitle(kind), isNot(contains('.')));
    }
  });

  testWidgets('WONEB15-2: at full the tab holds nothing and the body edits', (
    tester,
  ) async {
    final state = await _show(tester, _idText);
    expect(state.isReadOnly(_locator), isFalse);
    expect(find.text('Notes: editable'), findsOneWidget);
  });

  for (final grade in const [TomAuthState.read, TomAuthState.disabled]) {
    testWidgets('WONEB15-3: graded ${grade.name}, the tab holds its document '
        'read-only, and lets go at full', (tester) async {
      final state = await _show(tester, _idText);
      _grade({_richtext: grade});
      await tester.pumpAndSettle();
      expect(state.isReadOnly(_locator), isTrue);
      expect(find.text('Notes: read-only'), findsOneWidget);
      expect(
        webworkActions
            .firstWhere((a) => a.id == webworkNewSectionId)
            .unavailable(
              state,
              WebworkActionFocus.at(
                state,
                const WebworkSectionTarget(_locator, _idText),
              ),
            ),
        webworkReadOnlyReason(),
      );

      _grade({});
      await tester.pumpAndSettle();
      expect(state.isReadOnly(_locator), isFalse);
      expect(find.text('Notes: editable'), findsOneWidget);
    });
  }

  testWidgets('WONEB15-4: graded none, the tab shows the not-permitted text '
      'instead of the body and holds the document read-only', (tester) async {
    _grade({_richtext: TomAuthState.none});
    final state = await _show(tester, _idText);
    expect(find.textContaining('Notes:'), findsNothing);
    expect(
      find.text('You may not open sections in the Rich text editor.'),
      findsOneWidget,
    );
    expect(state.isReadOnly(_locator), isTrue);
  });

  testWidgets('WONEB15-5: another type\'s editor is graded on its own; the '
      'document stays read-only while a tab graded read is open, and is '
      'free once it closes', (tester) async {
    _grade({_richtext: TomAuthState.read});
    final state = await _show(tester, _idText);
    state.tabs.openSection(locator: _locator, sectionId: _idSheet);
    await tester.pumpAndSettle();
    // The spreadsheet tab is in front; the rich-text tab is still open.
    final tabs = state.tabs.panes.first.tabs;
    final text = tabs.indexWhere(
      (tab) => tab is WebworkTab && tab.sectionId == _idText,
    );
    expect(text, isNonNegative);
    expect(state.isReadOnly(_locator), isTrue);
    expect(find.text('Budget: read-only'), findsOneWidget);

    state.tabs.remove(state.tabs.panes[0].tabs[text]);
    await tester.pumpAndSettle();
    expect(state.isReadOnly(_locator), isFalse);
    expect(find.text('Budget: editable'), findsOneWidget);
  });
}
