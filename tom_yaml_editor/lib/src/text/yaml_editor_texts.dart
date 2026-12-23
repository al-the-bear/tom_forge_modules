/// The YAML editor's words and grades: read by id under the scope the editor
/// was constructed in (the workspace guidelines `i18n.md` and
/// `ui_authorization.md`).
///
/// [YamlSchemaEditor] captures [TomScope.current] when it is constructed and
/// puts a [YamlEditorTexts] above its tree; every widget below reads its
/// words with `YamlEditorTexts.of(context).text('<id>.<key>')` and its grade
/// with `.auth('<id>')`. A host constructs the editor in the scope it mounts
/// `tom_yaml_editor` under: Tom Forge's adapter below its own scope
/// (`tom_forge_yaml_editor.tom_yaml_editor`), Webwork at the root. A dialog
/// or menu opened from the tree carries the holder along ([wrap]), since a
/// new route is not below the editor.
library;

import 'package:flutter/widgets.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';

/// The [TomTexts] the editor's widgets read their words and grades from.
class YamlEditorTexts extends InheritedWidget {
  const YamlEditorTexts({super.key, required this.texts, required super.child});

  /// The texts of the scope the editor was constructed in.
  final TomTexts texts;

  /// The editor's texts above [context]; without an editor above it (a
  /// widget of the package used on its own), the texts of the current scope.
  static TomTexts of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<YamlEditorTexts>()?.texts ??
      TomTexts(TomScope.current);

  /// [child] below the same texts as [context]: for a dialog, sheet or menu
  /// opened from the editor's tree.
  static Widget wrap(BuildContext context, Widget child) =>
      YamlEditorTexts(texts: of(context), child: child);

  /// Runs [body] in the scope `tom_yaml_editor` is mounted under below the
  /// current one: a host that mounts the editor below its own scope (Tom
  /// Forge's adapter: `tom_forge_yaml_editor.tom_yaml_editor`) constructs it,
  /// and makes its actions, here.
  static T inPackageScope<T>(T Function() body) =>
      TomScope.withScope('tom_yaml_editor', body);

  @override
  bool updateShouldNotify(YamlEditorTexts oldWidget) =>
      oldWidget.texts.scopePath != texts.scopePath;
}

/// A word read outside the editor's widgets.
extension YamlEditorWords on TomTexts {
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
extension YamlEditorGrades on TomTexts {
  /// The grade of the element [id] (an authorization path relative to the
  /// package) under this scope.
  TomAuthState auth(String id) => TomAuthorization.resolveAuth(path(id));
}

/// How a graded element of the editor is drawn: [readOnly] (the editor is
/// read-only) and the element's own [grade] together.
extension YamlEditorGradeUse on TomAuthState {
  /// Whether the element is drawn at all.
  bool get shown => isVisible;

  /// Whether the element may be used: its grade is full and the editor is
  /// not read-only.
  bool usable({required bool readOnly}) => isInteractive && !readOnly;
}
