import 'package:tom_forge_core/tom_forge_core.dart'
    show ForgeNotificationManager, ForgeText;

import '../actions/forge_action_auth.dart' show TomAuthState;
import 'forge_text_scope.dart';

/// The authorization grade of a notification's [action] under [scope]: the
/// grade of its element (the id without its key) for an action worded by an
/// id; full for a literal or a key with a fallback, which nothing grades.
TomAuthState forgeNotificationActionAuth(
  ForgeTextScope scope,
  ForgeText action,
) {
  if (action.isLiteral || action.fallback != null) return TomAuthState.full;
  final dot = action.key.lastIndexOf('.');
  if (dot <= 0) return TomAuthState.full;
  // A library's text is graded where it is read: at the root.
  return (action.isLibrary ? ForgeTextScope.root : scope).auth(
    action.key.substring(0, dot),
  );
}

/// Notifications worded by text references: the message and the action
/// labels resolved under the owning component's [ForgeTextScope] when they
/// are shown, and the chosen action answered as its [ForgeText]. An action
/// the user may not run is not offered.
extension ForgeNotificationTexts on ForgeNotificationManager {
  /// [message] as an information, resolved under [scope], offering
  /// [actions]; answers the chosen action, or null.
  Future<ForgeText?> showInformationText(
    ForgeTextScope scope,
    ForgeText message, {
    List<ForgeText> actions = const [],
  }) => _show(showInformation, scope, message, actions);

  /// [message] as a warning ([showInformationText]).
  Future<ForgeText?> showWarningText(
    ForgeTextScope scope,
    ForgeText message, {
    List<ForgeText> actions = const [],
  }) => _show(showWarning, scope, message, actions);

  /// [message] as an error ([showInformationText]).
  Future<ForgeText?> showErrorText(
    ForgeTextScope scope,
    ForgeText message, {
    List<ForgeText> actions = const [],
  }) => _show(showError, scope, message, actions);

  Future<ForgeText?> _show(
    Future<String?> Function(String message, {List<String> actions}) show,
    ForgeTextScope scope,
    ForgeText message,
    List<ForgeText> actions,
  ) async {
    // An action the user may not run is not offered (UI authorization): an
    // action worded by an id is graded by its element, the id without its
    // key (`save.retryAction.label` by `save.retryAction`).
    final offered = [
      for (final action in actions)
        if (forgeNotificationActionAuth(scope, action).isInteractive) action,
    ];
    final labels = [for (final action in offered) scope.resolve(action)];
    final chosen = await show(scope.resolve(message), actions: labels);
    final index = chosen == null ? -1 : labels.indexOf(chosen);
    return index < 0 ? null : offered[index];
  }
}
