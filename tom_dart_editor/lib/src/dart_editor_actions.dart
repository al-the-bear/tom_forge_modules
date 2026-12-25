import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';

import 'text/dart_editor_texts.dart';
import 'package:tom_editors_shared/text_types.dart'
    show ActionContext, EditorActionDescriptor, ForgeAction, ForgeShortcutKey;

/// Constants and factory methods for Dart editor-specific actions.
///
/// Provides consistent action IDs, keyboard shortcuts, and [ForgeAction]
/// instances for operations that are specific to a Dart/code editor
/// (as opposed to the standard editing actions like cut/copy/paste).
///
/// Action IDs follow the pattern `dart.<operation>` for namespacing.
///
/// Line-editing actions (delete line, duplicate line, move line, toggle comment)
/// are defined in [StandardEditingActions] and shared across all editors.
class DartEditorActions {
  DartEditorActions._();

  // ── Action IDs ──────────────────────────────────────────────────────────

  /// Trigger code completion at the current cursor position.
  static const String triggerCompletionActionId = 'dart.triggerCompletion';

  /// Open the API reference dialog.
  static const String openReferenceActionId = 'dart.openReference';

  // ── Keyboard shortcuts ─────────────────────────────────────────────────

  /// Primary shortcut for trigger completion: Ctrl+Space.
  static const ForgeShortcutKey triggerCompletionShortcut = ForgeShortcutKey(
    key: LogicalKeyboardKey.space,
    primaryModifier: true,
  );

  /// Alternative: Alt+Space (common on Linux/Windows).
  static const ForgeShortcutKey triggerCompletionAltShortcut1 =
      ForgeShortcutKey(
    key: LogicalKeyboardKey.space,
    alt: true,
  );

  /// Alternative: Ctrl+I (IntelliJ-style).
  static const ForgeShortcutKey triggerCompletionAltShortcut2 =
      ForgeShortcutKey(
    key: LogicalKeyboardKey.keyI,
    primaryModifier: true,
  );

  /// All alternative shortcuts for trigger completion.
  static final List<ForgeShortcutKey> triggerCompletionAltShortcuts = [
    triggerCompletionAltShortcut1,
    triggerCompletionAltShortcut2,
  ];

  // ── Factory methods ────────────────────────────────────────────────────

  /// Creates a trigger completion action.
  ///
  /// [onTrigger] is called when completion should be shown.
  /// [isEnabled] controls when auto-completion is available.
  static ForgeAction triggerCompletion({
    TomTexts? texts,
    bool Function()? onTrigger,
    bool Function()? isEnabled,
  }) {
    return ForgeAction.editing(
      id: triggerCompletionActionId,
      label: (texts ?? TomTexts(TomScope.current)).word(
        'actions.triggerCompletionAction.label',
      ),
      shortcut: triggerCompletionShortcut,
      execute: onTrigger ?? () => true,
      isEnabled: isEnabled ?? () => true,
    );
  }

  /// Creates an open reference action.
  static ForgeAction openReference({
    TomTexts? texts,
    bool Function()? onOpen,
    bool Function()? isEnabled,
  }) {
    return ForgeAction.editing(
      id: openReferenceActionId,
      label: (texts ?? TomTexts(TomScope.current)).word(
        'actions.openReferenceAction.label',
      ),
      execute: onOpen ?? () => true,
      isEnabled: isEnabled ?? () => true,
    );
  }

  /// Returns a map of all Dart-specific action IDs to their default shortcuts.
  static Map<String, ForgeShortcutKey> get defaultShortcuts => {
        triggerCompletionActionId: triggerCompletionShortcut,
      };

  /// Returns a map of alternative shortcuts (action ID to list of alternatives).
  static Map<String, List<ForgeShortcutKey>> get alternativeShortcuts => {
        triggerCompletionActionId: triggerCompletionAltShortcuts,
      };

  /// Returns action descriptors for all Dart editor-specific actions, in the
  /// words of the scope they are read in: a host reads them in the scope it
  /// mounts `tom_dart_editor` under ([descriptorsFor] takes the texts
  /// explicitly).
  static List<EditorActionDescriptor> get descriptors =>
      descriptorsFor(TomTexts(TomScope.current));

  /// [descriptors] in the words of [texts].
  static List<EditorActionDescriptor> descriptorsFor(TomTexts texts) => [
        EditorActionDescriptor(
          id: triggerCompletionActionId,
          label: texts.word('actions.triggerCompletionAction.label'),
          icon: Icons.auto_awesome,
          category: texts.word('actions.categoryText.label'),
          description: texts.word(
            'actions.triggerCompletionAction.description',
          ),
          contextRule: ActionContext.editorFocused,
          suggestedShortcut: triggerCompletionShortcut,
          suggestedAlternatives: triggerCompletionAltShortcuts,
        ),
        EditorActionDescriptor(
          id: openReferenceActionId,
          label: texts.word('actions.openReferenceAction.label'),
          icon: Icons.menu_book,
          category: texts.word('actions.categoryText.label'),
          description: texts.word('actions.openReferenceAction.description'),
          contextRule: ActionContext.editorFocused,
        ),
      ];
}
