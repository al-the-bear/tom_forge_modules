// Section references: tom_specs_editor_specification.md

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_agentic_ui/tom_agentic_ui.dart';

/// Hosts the [PromptTrailView] as a Forge **middle-panel** editor (§5 Col 3).
///
/// Like [PromptQueueEditor], the trail is a persistent tool surface rather than
/// a document, so this wrapper is a non-closable editor that declines every
/// real file ([canHandle] → reject) and never reports a dirty state. It gives
/// the request/answer trail its own editor column instead of being stacked
/// inside the bottom chat view.
class PromptTrailEditor extends ForgeSurfaceEditor {
  ///
  /// Its texts are read and it is graded (`editors.promptTrailEditor`) in [textScope]:
  /// its module's, else the scope it is constructed in.
  PromptTrailEditor({required this.controller, ForgeTextScope? textScope})
    : textScope = textScope ?? ForgeTextScope(),
      _titleExtension = ValueNotifier<String?>(null) {
    _title = ValueNotifier<String>(
      this.textScope.text('editors.promptTrailEditor.title'),
    );
  }

  /// Where the editor reads its texts and is graded.
  final ForgeTextScope textScope;

  /// The trail controller the hosted [PromptTrailView] renders.
  final PromptTrailController controller;

  late final ValueNotifier<String> _title;
  final ValueNotifier<String?> _titleExtension;

  @override
  IconData get icon => Icons.history_outlined;

  @override
  Uri get uri => Uri(scheme: 'agent', host: 'chat', path: '/trail');

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  Widget buildMain(BuildContext context) => forgeEditorBody(
    this,
    grade: textScope.auth('editors.promptTrailEditor'),
    // The trail view has no control that changes the trail (its pairs
    // are written by the send coordinator only): below a grade the user
    // may only read (his grade of the editor, or authorizationReadOnly)
    // it stays as it is, so the pairs scroll and an exchange still opens
    // with its selectable request and answer.
    (context) => PromptTrailView(controller: controller),
  );

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}
