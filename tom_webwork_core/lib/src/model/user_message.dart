/// A failure that reaches the user, as a text reference.
///
/// `tom_webwork_core` is pure Dart and has no scope, so a text it builds for
/// the user is a reference — Forge's [ForgeText] (`ForgeText.id(id, params:
/// ...)`, an id relative to the package and its parameters; the webwork
/// decision of 05d_woneb1) — that whoever shows it resolves under the owning
/// package's scope (`tom_forge_kit`'s `ForgeTextScope`). An exception carries
/// it **beside** an English developer message, which goes to logs and
/// `toString` and is never translated (the workspace guideline `i18n.md`
/// § 5).
library;

import 'package:tom_forge_core/tom_forge_text.dart';

/// Implemented by an exception (or a notice) whose words reach the user:
/// [userMessage] is what is shown, resolved by the showing widget; the
/// type's own English (`message`, `toString`) is for developers.
abstract interface class WebworkUserFacing {
  /// What the user is told: an id of the owning package with its parameters.
  ForgeText get userMessage;
}

/// An exception that reaches the user: [userMessage] for the user,
/// [developerMessage] for the log.
///
/// Thrown where no more specific type says what failed; a specific type
/// implements [WebworkUserFacing] itself.
class WebworkUserException implements Exception, WebworkUserFacing {
  const WebworkUserException(this.userMessage, this.developerMessage);

  @override
  final ForgeText userMessage;

  /// What happened, in English, for a developer reading the log.
  final String developerMessage;

  @override
  String toString() => 'WebworkUserException: $developerMessage';
}
