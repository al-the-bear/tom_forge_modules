// Read-only by authorization (`ui_authorization.md` section 3; Forge's page,
// "Read-only editors"): while `ForgeEditor.authorizationReadOnly` is set, the
// TomSpecs editor's editors take no edit. The document editor refuses every
// change — typed into a content value, a form field or a question's answer,
// or made through its controller's API — while search and copy keep working,
// and takes edits again once the value is false; its own changing actions are
// disabled and its capabilities report the grade. A configuration editor's
// changing controls and a phase surface's body follow the grade too.

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_agentic/tom_core_agentic.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';
import 'package:tom_specs_editor/src/apps/phase_surfaces.dart';
import 'package:tom_specs_editor/src/apps/spec_phase.dart';
import 'package:tom_specs_editor/src/config/config_editors.dart';
import 'package:tom_specs_editor/src/config/config_specs.dart';
import 'package:tom_specs_editor/src/document/spec_document_editor.dart';

import 'support/review_store_support.dart';

import 'package:tom_specs_editor/src/document/document_editor_texts.dart';

const _tooltip = 'Not permitted here';

/// A document with a prose value, a value holding an open question, and a
/// form with one field.
Map<String, dynamic> _model() => {
  'roots': [
    {'type': 'DemoDoc', 'title': 'Demo', 'sectionId': 'D00'},
  ],
  'classes': {
    'DemoDoc': {
      'name': 'DemoDoc',
      'sectionId': 'D00',
      'fields': [
        {'name': 'overview', 'kind': 'content', 'sectionId': 'D00-OVR'},
        {'name': 'questions', 'kind': 'content', 'sectionId': 'D00-QST'},
        {
          'name': 'details',
          'kind': 'form',
          'sectionId': 'D00-DET',
          'formFields': [
            {'name': 'owner', 'label': 'Owner', 'type': 'String'},
          ],
        },
      ],
    },
  },
};

const _question =
    '> **❓ Q-1 — Timeout:** kiosks only?\n'
    '> - (a) kiosks only\n'
    '> - (b) every device\n'
    '>\n'
    '> **Answer:**';

/// The text field inside the value field keyed [key].
Finder _field(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(TextField),
);

EditableText _editable(WidgetTester tester, String key) => tester.widget(
  find.descendant(of: _field(key), matching: find.byType(EditableText)),
);

void main() {
  setUp(() => forgeNotPermittedTooltipText = () => _tooltip);
  tearDown(() => forgeNotPermittedTooltipText = null);

  testWidgets('the document editor takes no edit while read-only by '
      'authorization, and takes them again after', (tester) async {
    final controller = SpecDocumentController(
      texts: specDocumentEditorTexts(),
      modelFuture: Future<SpecModel>.value(SpecModel.fromJson(_model())),
      review: memoryReviewStore(),
    );
    await controller.ensureLoaded();
    controller
      ..setContent('D00/D00-OVR', 'Sessions expire after 30 minutes.')
      ..setContent('D00/D00-QST', _question)
      ..setFormField('D00/D00-DET', 'owner', 'Bob');
    final before = controller.document.captureState().fingerprint;

    final editor = SpecDocumentEditor(controller: controller);
    editor.authorizationReadOnly.value = true;
    expect(controller.isReadOnly, isTrue);
    expect(editor.capabilities.isReadOnly, isTrue);
    expect(
      editor.isActionEnabled(StandardEditingActions.undoActionId),
      isFalse,
    );
    expect(editor.executeAction(StandardEditingActions.undoActionId), isFalse);

    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: editor.buildMain)),
      ),
    );
    await tester.pump();
    await tester.pump();

    // The content value, the answer field (inside its value) and the form
    // field are read-only, still selectable.
    for (final key in [
      'content:D00/D00-OVR',
      'content:D00/D00-QST',
      'form:D00/D00-DET/owner',
    ]) {
      final editable = _editable(tester, key);
      expect(editable.readOnly, isTrue, reason: key);
      expect(editable.selectionEnabled, isTrue, reason: key);
    }

    // Typing into each changes nothing.
    for (final key in [
      'content:D00/D00-OVR',
      'content:D00/D00-QST',
      'form:D00/D00-DET/owner',
    ]) {
      await tester.tap(_field(key));
      await tester.pump();
      tester.testTextInput.enterText('typed while read-only');
      await tester.pump();
    }
    expect(controller.document.captureState().fingerprint, before);

    // The API refuses too: a content value, an answer, a form field.
    expect(
      () => controller.setContent('D00/D00-OVR', 'changed'),
      throwsA(isA<SpecDocumentReadOnlyError>()),
    );
    expect(
      () => controller.typeContent(
        'D00/D00-QST',
        _question.replaceFirst('**Answer:**', '**Answer:** (a)'),
      ),
      throwsA(isA<SpecDocumentReadOnlyError>()),
    );
    expect(
      () => controller.setFormField('D00/D00-DET', 'owner', 'Ann'),
      throwsA(isA<SpecDocumentReadOnlyError>()),
    );
    expect(controller.document.captureState().fingerprint, before);

    // Its own changing action is disabled under the not-permitted tooltip;
    // exporting still works.
    final import = tester.widget<TextButton>(
      find.byKey(const ValueKey('spec-import-md')),
    );
    expect(import.onPressed, isNull);
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey('spec-import-md')),
        matching: find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == _tooltip,
        ),
      ),
      findsOneWidget,
    );
    expect(controller.exportMarkdown('D00'), contains('30 minutes'));

    // Copying a read-only value works.
    final state = tester.state<EditableTextState>(
      find.descendant(
        of: _field('content:D00/D00-OVR'),
        matching: find.byType(EditableText),
      ),
    );
    state.selectAll(SelectionChangedCause.keyboard);
    state.copySelection(SelectionChangedCause.keyboard);
    await tester.pump();
    expect(copied, 'Sessions expire after 30 minutes.');

    // Searching works.
    final page = await tester.runAsync(
      () =>
          SpecDocumentSearch(controller)
              .search(const SpecQuery(text: 'kiosks only')),
    );
    expect([for (final m in page!.matches) m.path], ['D00/D00-QST']);

    // The grade lifted, the document takes edits again.
    editor.authorizationReadOnly.value = false;
    await tester.pump();
    expect(controller.isReadOnly, isFalse);
    expect(editor.capabilities.isReadOnly, isFalse);
    expect(_editable(tester, 'content:D00/D00-OVR').readOnly, isFalse);
    await tester.enterText(_field('form:D00/D00-DET/owner'), 'Ann');
    await tester.pump();
    expect(controller.formField('D00/D00-DET', 'owner'), 'Ann');
    controller.setContent(
      'D00/D00-QST',
      _question.replaceFirst('**Answer:**', '**Answer:** (a)'),
    );
    expect(controller.content('D00/D00-QST'), contains('**Answer:** (a)'));
    expect(
      tester
          .widget<TextButton>(find.byKey(const ValueKey('spec-import-md')))
          .onPressed,
      isNotNull,
    );
    controller.endTyping();
  });

  testWidgets('a configuration editor read-only by authorization adds, '
      'removes and edits nothing', (tester) async {
    final specs = SpecsConfigSpecs(fileSystem: TomMemoryFileSystem());
    final spec = specs.queueSpec();
    final editor = ConfigListEditor<QueuedPrompt>(
      spec: spec,
      onOpenRawFile: (_) async {},
    );
    editor.authorizationReadOnly.value = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: editor.buildMain)),
      ),
    );
    await tester.pump();

    final add = tester.widget<IconButton>(find.byKey(const Key('config-add')));
    expect(add.onPressed, isNull);
    expect(add.tooltip, _tooltip);
    final remove = tester.widget<IconButton>(
      find.byKey(const Key('config-remove')),
    );
    expect(remove.onPressed, isNull);
    expect(remove.tooltip, _tooltip);
    await tester.tap(find.byKey(const Key('config-add')));
    await tester.pump();
    expect(find.text('No entries'), findsOneWidget);
    expect(
      ForgeAuthGrade.of(tester.element(find.text(spec.title))),
      TomAuthState.read,
    );

    // The grade lifted, adding works again.
    editor.authorizationReadOnly.value = false;
    await tester.pump();
    expect(
      tester.widget<IconButton>(find.byKey(const Key('config-add'))).onPressed,
      isNotNull,
    );
  });

  testWidgets('a phase surface read-only by authorization builds its body '
      'below the read grade', (tester) async {
    final editor = PhaseSurfaceEditor(
      phase: SpecPhase.codeSpecs,
      surface: PhaseSurface.queue,
    );
    editor.authorizationReadOnly.value = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: editor.buildMain)),
      ),
    );
    await tester.pump();
    final body = tester.element(find.byType(PhaseSurfaceBody));
    expect(ForgeAuthGrade.of(body), TomAuthState.read);
    // A control drawn in it narrows its own grade by it: nothing above read.
    expect(ForgeAuthGrade.narrow(body, TomAuthState.full), TomAuthState.read);

    editor.authorizationReadOnly.value = false;
    await tester.pump();
    expect(
      ForgeAuthGrade.of(tester.element(find.byType(PhaseSurfaceBody))),
      TomAuthState.full,
    );
  });
}
