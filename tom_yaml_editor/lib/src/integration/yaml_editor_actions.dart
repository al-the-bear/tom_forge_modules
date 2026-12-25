import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_editors_shared/text_types.dart'
    show ActionContext, EditorActionDescriptor, ForgeAction, ForgeShortcutKey;

import '../text/yaml_editor_texts.dart';

/// Constants and factory methods for YAML editor-specific actions.
///
/// Provides consistent action IDs, keyboard shortcuts, and [ForgeAction]
/// instances for operations specific to a tree-based YAML editor
/// (as opposed to text-based editing actions like cut/copy/paste).
///
/// Action IDs follow the pattern `yaml.<operation>` for namespacing.
///
/// **Key difference from text editor actions:** These actions operate on the
/// tree structure (nodes, keys, values) rather than on text selections.
/// Tree navigation (arrow keys, Enter, Space, Escape, Tab) remains in
/// the `KeyboardListener`, not as ForgeActions.
class YamlEditorActions {
  YamlEditorActions._();

  // ── Action IDs ──────────────────────────────────────────────────────────

  /// Add a new key to the selected node or its parent map.
  static const String addKeyActionId = 'yaml.addKey';

  /// Remove the selected key from the tree.
  static const String removeKeyActionId = 'yaml.removeKey';

  /// Toggle between tree mode and raw text mode.
  static const String toggleTextModeActionId = 'yaml.toggleTextMode';

  /// Save the document.
  static const String saveActionId = 'yaml.save';

  /// Toggle the search panel.
  static const String searchActionId = 'yaml.search';

  // ── Keyboard shortcuts ─────────────────────────────────────────────────

  /// Add key: Cmd+N / Ctrl+N.
  static const ForgeShortcutKey addKeyShortcut = ForgeShortcutKey(
    key: LogicalKeyboardKey.keyN,
    primaryModifier: true,
  );

  /// Remove key: Cmd+Delete / Ctrl+Delete.
  static const ForgeShortcutKey removeKeyShortcut = ForgeShortcutKey(
    key: LogicalKeyboardKey.delete,
    primaryModifier: true,
  );

  /// Toggle text mode: Cmd+T / Ctrl+T.
  static const ForgeShortcutKey toggleTextModeShortcut = ForgeShortcutKey(
    key: LogicalKeyboardKey.keyT,
    primaryModifier: true,
  );

  /// Save: Cmd+S / Ctrl+S.
  static const ForgeShortcutKey saveShortcut = ForgeShortcutKey(
    key: LogicalKeyboardKey.keyS,
    primaryModifier: true,
  );

  /// Search: Cmd+F / Ctrl+F.
  static const ForgeShortcutKey searchShortcut = ForgeShortcutKey(
    key: LogicalKeyboardKey.keyF,
    primaryModifier: true,
  );

  // ── Factory methods ────────────────────────────────────────────────────

  // Each factory reads its title under [texts] when given, else under the
  // scope it is called in: the host calls it where it mounts the package.

  /// Creates an add key action.
  static ForgeAction addKey({
    TomTexts? texts,
    bool Function()? onExecute,
    bool Function()? isEnabled,
    bool showInContextMenu = true,
  }) {
    return ForgeAction.editing(
      id: addKeyActionId,
      label: (texts ?? TomTexts(TomScope.current)).word(
        'actions.addKeyAction.label',
      ),
      shortcut: addKeyShortcut,
      showInContextMenu: showInContextMenu,
      execute: onExecute ?? () => true,
      isEnabled: isEnabled ?? () => true,
    );
  }

  /// Creates a remove key action.
  static ForgeAction removeKey({
    TomTexts? texts,
    bool Function()? onExecute,
    bool Function()? isEnabled,
    bool showInContextMenu = true,
  }) {
    return ForgeAction.editing(
      id: removeKeyActionId,
      label: (texts ?? TomTexts(TomScope.current)).word(
        'actions.removeKeyAction.label',
      ),
      shortcut: removeKeyShortcut,
      showInContextMenu: showInContextMenu,
      execute: onExecute ?? () => true,
      isEnabled: isEnabled ?? () => true,
    );
  }

  /// Creates a toggle text mode action.
  static ForgeAction toggleTextMode({
    TomTexts? texts,
    bool Function()? onExecute,
    bool Function()? isEnabled,
    bool showInContextMenu = false,
  }) {
    return ForgeAction.editing(
      id: toggleTextModeActionId,
      label: (texts ?? TomTexts(TomScope.current)).word(
        'actions.toggleTextModeAction.label',
      ),
      shortcut: toggleTextModeShortcut,
      showInContextMenu: showInContextMenu,
      execute: onExecute ?? () => true,
      isEnabled: isEnabled ?? () => true,
    );
  }

  /// Creates a save action.
  static ForgeAction save({
    TomTexts? texts,
    bool Function()? onSave,
    bool Function()? isEnabled,
    bool showInContextMenu = false,
  }) {
    return ForgeAction.editing(
      id: saveActionId,
      label: (texts ?? TomTexts(TomScope.current)).word(
        'actions.saveAction.label',
      ),
      shortcut: saveShortcut,
      showInContextMenu: showInContextMenu,
      execute: onSave ?? () => true,
      isEnabled: isEnabled ?? () => true,
    );
  }

  /// Creates a search action.
  static ForgeAction search({
    TomTexts? texts,
    bool Function()? onSearch,
    bool Function()? isEnabled,
    bool showInContextMenu = false,
  }) {
    return ForgeAction.editing(
      id: searchActionId,
      label: (texts ?? TomTexts(TomScope.current)).word(
        'actions.findAction.label',
      ),
      shortcut: searchShortcut,
      showInContextMenu: showInContextMenu,
      execute: onSearch ?? () => true,
      isEnabled: isEnabled ?? () => true,
    );
  }

  // ── Shortcut map ───────────────────────────────────────────────────────

  /// Returns a map of primary shortcuts (action ID to shortcut key).
  static Map<String, ForgeShortcutKey> get primaryShortcuts => {
        addKeyActionId: addKeyShortcut,
        removeKeyActionId: removeKeyShortcut,
        toggleTextModeActionId: toggleTextModeShortcut,
        saveActionId: saveShortcut,
        searchActionId: searchShortcut,
      };

  /// Returns an empty map — no alternative shortcuts are defined for
  /// YAML actions at this time.
  static Map<String, List<ForgeShortcutKey>> get alternativeShortcuts =>
      const {};

  // ── Context menu helpers ───────────────────────────────────────────────

  /// Returns the list of default context menu actions.
  ///
  /// These are actions where `showInContextMenu` defaults to `true`.
  static List<ForgeAction> contextMenuActions() => [
        addKey(),
        removeKey(),
      ];

  /// Returns action descriptors for implemented YAML editor-specific actions.
  ///
  /// Only `toggleTextMode` is currently connected to the action system.
  /// `addKey` and `removeKey` work via context menu / toolbar only.
  /// Save and Find are handled by the shell-level `forge.saveAll` and
  /// `forge.focusSearch` actions.
  ///
  /// Read under the scope this getter is called in: a host calls it in the
  /// scope it mounts `tom_yaml_editor` under ([descriptorsFor] takes the
  /// texts explicitly).
  static List<EditorActionDescriptor> get descriptors =>
      descriptorsFor(TomTexts(TomScope.current));

  /// [descriptors] in the words of [texts].
  static List<EditorActionDescriptor> descriptorsFor(TomTexts texts) => [
        EditorActionDescriptor(
          id: toggleTextModeActionId,
          label: texts.word('actions.toggleTextModeAction.label'),
          icon: Icons.text_fields,
          category: texts.word('actions.categoryText.label'),
          description: texts.word(
            'actions.toggleTextModeAction.description',
          ),
          contextRule: ActionContext.editorFocused,
          suggestedShortcut: toggleTextModeShortcut,
        ),
      ];
}
