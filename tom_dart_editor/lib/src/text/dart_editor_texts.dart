/// The Dart editor's words and grades: read by id under the scope the editor
/// was constructed in (the workspace guidelines `i18n.md` and
/// `ui_authorization.md`).
///
/// [DartCodeEditor] captures [TomScope.current] when it is constructed and
/// reads its words with `texts.text('<id>.<key>')` and its grades with
/// `.auth('<id>')` under it. A host constructs the editor in the scope it
/// mounts `tom_dart_editor` under: Tom Forge's adapter below its own scope
/// (`tom_forge_dart_editor.tom_dart_editor`, [DartEditorTexts.inPackageScope]),
/// Webwork at the root.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';

import '../dart_code_editor.dart' show DartCodeEditor;

/// Where `tom_dart_editor`'s words are read.
abstract final class DartEditorTexts {
  /// Runs [body] in the scope `tom_dart_editor` is mounted under below the
  /// current one: a host that mounts the editor below its own scope (Tom
  /// Forge's adapter: `tom_forge_dart_editor.tom_dart_editor`) constructs it,
  /// and makes its actions, here.
  static T inPackageScope<T>(T Function() body) =>
      TomScope.withScope('tom_dart_editor', body);
}

/// A word read outside the editor's widgets.
extension DartEditorWords on TomTexts {
  /// The text of [id] (with its key), or its full path while no text
  /// resources are installed: an action or a descriptor may be made before
  /// a host installs its texts (a suite's test configuration), and must not
  /// fail then. A host that installs its texts first reads the words.
  String word(String id, {Map<String, Object?> params = const {}}) =>
      TomTextResourceProvider.isAppResourceProviderInstalled
          ? text(id, params: params)
          : path(id);
}

/// The grade of an element of the editor.
extension DartEditorGrades on TomTexts {
  /// The grade of the element [id] (an authorization path relative to the
  /// package) under this scope.
  TomAuthState auth(String id) => TomAuthorization.resolveAuth(path(id));
}
