// Section references: tom_specs_editor_specification.md

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_agentic_ui/tom_agentic_ui.dart';

/// Hosts the [PromptQueueView] as a Forge **middle-panel** editor (§5 Col 2).
///
/// The shell's layout only places [ForgeEditor]s in the middle splits (side and
/// bottom panels take [ForgeView]s). The queue is a persistent tool surface,
/// not a document, so this wrapper is a non-closable editor that declines every
/// real file ([canHandle] → reject) and never reports a dirty state — it exists
/// purely to give the queue column its own column in the editor area instead of
/// being stacked inside the bottom chat view.
class PromptQueueEditor extends ForgeSurfaceEditor {
  ///
  /// Its texts are read and it is graded (`editors.promptQueueEditor`) in [textScope]:
  /// its module's, else the scope it is constructed in.
  PromptQueueEditor({required this.controller, ForgeTextScope? textScope})
    : textScope = textScope ?? ForgeTextScope(),
      _titleExtension = ValueNotifier<String?>(null) {
    _title = ValueNotifier<String>(
      this.textScope.text('editors.promptQueueEditor.title'),
    );
  }

  /// Where the editor reads its texts and is graded.
  final ForgeTextScope textScope;

  /// The queue controller the hosted [PromptQueueView] renders and drives.
  final PromptQueueController controller;

  late final ValueNotifier<String> _title;
  final ValueNotifier<String?> _titleExtension;

  @override
  IconData get icon => Icons.playlist_play_outlined;

  @override
  Uri get uri => Uri(scheme: 'agent', host: 'chat', path: '/queue');

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  Widget buildMain(BuildContext context) => forgeEditorBody(
    this,
    grade: textScope.auth('editors.promptQueueEditor'),
    // Below a grade the user may only read (his grade of the editor, or
    // authorizationReadOnly), the queue's items stay shown and scroll;
    // sending, retrying, reordering and removing are greyed out under
    // the not-permitted tooltip and do nothing.
    (context) {
      final readOnly = !ForgeAuthGrade.narrow(
        context,
        TomAuthState.full,
      ).isInteractive;
      return PromptQueueView(
        controller: controller,
        readOnly: readOnly,
        readOnlyTooltip: readOnly ? forgeNotPermittedTooltip() : null,
      );
    },
  );

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}
