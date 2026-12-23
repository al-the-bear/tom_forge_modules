/// The texts `tom_webwork_core` builds for the user, as text references.
///
/// `tom_webwork_core` is pure Dart and has no scope, so a sentence it builds
/// for the user is a reference: Forge's [ForgeText] (the webwork decision of
/// 05d_woneb1), made by [WebworkCoreText] from an id of this package's
/// `lib/resources/tom_webwork_core_en.json` and its parameters. Values a
/// sentence names (a headline, a file name, a count) are parameters, and a
/// part that is a sentence of its own (the reason a refusal gives) is a
/// parameter that is itself a reference.
///
/// **The key carries the package** (`tom_webwork_core.<id>`): a sentence of
/// this package is shown by another one (the shell shows a refusal of the
/// model, a structural operation names a refusal of the model as its
/// reason), and every Webwork root mounts each package once, at the top
/// level, under its package name, so the full path resolves from anywhere.
/// Whoever shows the text resolves it (`tom_webwork_ui`'s
/// `webworkResolveText`); a pure-Dart package never does.
///
/// An exception carries the reference **beside** an English developer
/// message, which goes to logs and `toString` and is never translated (the
/// workspace guideline `i18n.md` § 5).
library;

import 'package:tom_basics/diagnostics.dart';
import 'package:tom_forge_core/tom_forge_text.dart';
import 'package:tom_todo_model/tom_todo_model.dart' show TomItemMoveRefused;

export 'package:tom_forge_core/tom_forge_text.dart'
    show ForgeText, ForgeTextResolver;

/// The scope this package's texts are mounted and resolved under.
const webworkCorePackage = 'tom_webwork_core';

/// The text [id] (`<section>.<element>.<key>`, relative to this package's
/// resource file) with its parameters, as a reference that resolves anywhere
/// under the package's mount. Const, so a default parameter can be one
/// (`ForgeText label = const WebworkCoreText('undo.editContentText.label')`).
class WebworkCoreText extends ForgeText {
  const WebworkCoreText(String id, {super.params})
    : super.library(webworkCorePackage, id);
}

/// A text reference unresolved: what a caller without texts shows (a script
/// in its worker isolate, a tool run by hand, a test), and the default of
/// every resolver parameter the packages below the shell take.
///
/// A reference with English shows it filled; an id shows its key followed by
/// its parameters (`tom_webwork_core.refs.missingText.label (ref: #a1)`), so
/// a marker read without texts still names what is missing (D5 §7).
String webworkUnresolvedText(ForgeText text) {
  final shown = text.resolve();
  if (text.fallback != null || text.params.isEmpty) return shown;
  final params = [
    for (final MapEntry(:key, :value) in text.params.entries)
      '$key: ${_unresolvedValue(value)}',
  ];
  return '$shown (${params.join(', ')})';
}

String _unresolvedValue(Object? value) => switch (value) {
  final ForgeText text => webworkUnresolvedText(text),
  final Iterable<Object?> list => list.map(_unresolvedValue).join(', '),
  _ => '$value',
};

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

/// A [TomDiagnosticNotice] whose sentence is a text reference.
///
/// The notice and its log event stay one producer, as
/// [TomDiagnosticNotice] requires: the event is the operation, the level and
/// the fields, structural and English; the sentence is [userMessage], which
/// the showing package resolves (`tom_webwork_ui`'s `webworkNoticeText`).
/// [message] is the reference's unresolved form (its key with the
/// parameters), for a reader that resolves nothing, such as a test or a log
/// line printed by hand.
class WebworkDiagnosticNotice extends TomDiagnosticNotice
    implements WebworkUserFacing {
  WebworkDiagnosticNotice({
    required super.operation,
    required super.fields,
    required this.userMessage,
    super.level,
  }) : super(message: userMessage.resolve());

  @override
  final ForgeText userMessage;
}

/// A move between stores (D2 §2.3 `moveItem`) the document refuses, as the
/// todo model's [TomItemMoveRefused] with the user's words beside the
/// developer's: what a caller of the store API catches, and what the shell
/// shows resolved.
class WebworkItemMoveException extends TomItemMoveRefused
    implements WebworkUserFacing {
  const WebworkItemMoveException(this.userMessage, super.message);

  @override
  final ForgeText userMessage;
}
