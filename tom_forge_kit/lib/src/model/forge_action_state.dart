import 'package:flutter/widgets.dart' show IconData;
import 'package:tom_editors_shared/text_types.dart' show StandardEditingActions;

import '../actions/forge_action.dart';
import '../actions/forge_action_auth.dart';
import '../actions/forge_element_auth.dart';
import '../kit/forge_kit_api.dart';

/// One action as an element shows it now: its label, icon and key, and
/// whether it can run and is shown — read from the kit's action registry and
/// shortcut table ([ForgeActionState.of]). Pure data; running it is
/// `api.executeAction(id)`.
class ForgeActionState {
  const ForgeActionState({
    required this.id,
    required this.label,
    this.icon,
    this.shortcut,
    this.group,
    this.enabled = true,
    this.visible = true,
    this.auth = TomAuthState.full,
  });

  /// The action's id, what `api.executeAction` runs.
  final String id;

  final String label;

  /// The action's icon; null when it has none (an element draws its own
  /// placeholder).
  final IconData? icon;

  /// The bound key as the user reads it (`⌘C`, `Ctrl+K Ctrl+C`), or null.
  final String? shortcut;

  /// The action's group within its menu, or null.
  final String? group;

  /// Whether the action can run now: [forgeActionEnabled], and the user
  /// may run it ([auth] is full).
  final bool enabled;

  /// Whether the action is shown now: `ForgeAction.isVisible`, and its
  /// [auth] is not [TomAuthState.none].
  final bool visible;

  /// The action's authorization grade in the kit now ([forgeActionAuthIn]).
  final TomAuthState auth;

  /// Whether the action is shown but the user may not run it: an element
  /// draws it greyed out with the not-permitted tooltip
  /// ([forgeNotPermittedTooltip]).
  bool get notPermitted => auth.isVisible && !auth.isInteractive;

  /// The state of the action [actionId] in [api] now; null when no such
  /// action is registered.
  static ForgeActionState? of(ForgeKitApi api, String actionId) {
    final action = api.actionRegistry.getAction(actionId);
    return action == null ? null : ofAction(api, action);
  }

  /// The state of [action] in [api] now.
  static ForgeActionState ofAction(ForgeKitApi api, ForgeAction action) {
    final auth = forgeActionAuthIn(api, action);
    return ForgeActionState(
      id: action.id,
      label: action.label,
      icon: action.icon,
      shortcut: api.shortcuts.getBinding(action.id)?.displayString,
      group: action.group,
      enabled: auth.isInteractive && forgeActionEnabled(api, action),
      visible: auth.isVisible && action.isVisible(),
      auth: auth,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ForgeActionState &&
      other.id == id &&
      other.label == label &&
      other.icon == icon &&
      other.shortcut == shortcut &&
      other.group == group &&
      other.enabled == enabled &&
      other.visible == visible &&
      other.auth == auth;

  @override
  int get hashCode =>
      Object.hash(id, label, icon, shortcut, group, enabled, visible, auth);

  @override
  String toString() =>
      'ForgeActionState($id, enabled: $enabled, visible: $visible)';
}

/// The grade [action] is shown with in [api] now: its own
/// ([forgeActionAuth]), narrowed to `read` for a standard editing action the
/// active editor refuses because authorization lets the user only read it
/// ([ForgeEditor.authorizationReadOnly], [forgeEditorRefuses]), so the action
/// is drawn greyed out under the not-permitted tooltip. An editor that is
/// read-only by itself (a file over the size limit) only disables its
/// changing actions: the user is not refused anything there.
TomAuthState forgeActionAuthIn(ForgeKitApi api, ForgeAction action) {
  final grade = forgeActionAuth(action);
  if (!grade.isInteractive) return grade;
  final editor = api.state.activeEditor;
  if (editor != null &&
      editor.authorizationReadOnly.value &&
      forgeEditorRefuses(editor, action.id)) {
    return TomAuthState.read;
  }
  return grade;
}

/// Whether [action] can run now in [api]: a standard editing action
/// (`StandardEditingActions`: cut, copy, paste, undo, redo, ...) follows the
/// active editor's state snapshot through its enablement rule; any other
/// action — and a standard one while no editor is active — its own
/// `isEnabled`.
bool forgeActionEnabled(ForgeKitApi api, ForgeAction action) {
  if (StandardEditingActions.standardActionIds.contains(action.id)) {
    final snapshot = api.state.activeEditor?.stateSnapshot;
    if (snapshot != null) {
      return StandardEditingActions.enablementRule(action.id)(snapshot);
    }
  }
  return action.isEnabled();
}
