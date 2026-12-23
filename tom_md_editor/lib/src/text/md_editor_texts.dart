/// The Markdown editor's words and grades: read by id under the scope the editor
/// was constructed in (the workspace guidelines `i18n.md` and
/// `ui_authorization.md`).
///
/// [MdEditor] captures [TomScope.current] when it is constructed and
/// puts a [MdEditorTexts] above its tree; every widget below reads its
/// words with `MdEditorTexts.of(context).text('<id>.<key>')` and its grade
/// with `.auth('<id>')`. A host constructs the editor in the scope it mounts
/// `tom_md_editor` under: Tom Forge's adapter below its own scope
/// (`tom_forge_md_editor.tom_md_editor`), Webwork at the root. A dialog
/// or menu opened from the tree carries the holder along ([wrap]), since a
/// new route is not below the editor.
library;

import 'package:flutter/widgets.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';

/// The [TomTexts] the editor's widgets read their words and grades from.
class MdEditorTexts extends InheritedWidget {
  const MdEditorTexts({super.key, required this.texts, required super.child});

  /// The texts of the scope the editor was constructed in.
  final TomTexts texts;

  /// The editor's texts above [context]; without an editor above it (a
  /// widget of the package used on its own), the texts of the current scope.
  static TomTexts of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MdEditorTexts>()?.texts ??
      TomTexts(TomScope.current);

  /// [child] below the same texts as [context]: for a dialog, sheet or menu
  /// opened from the editor's tree.
  static Widget wrap(BuildContext context, Widget child) =>
      MdEditorTexts(texts: of(context), child: child);

  /// The texts of a plugin package (`tom_md_mermaid`, `tom_md_math`,
  /// `tom_md_docspecs`) shown in the editor above [context]: read under its
  /// package's scope below the editor's (`<editor scope>.<package>`), where a
  /// host that mounts a plugin mounts it. `tom_md_editor`'s own plugins read
  /// the editor's texts.
  static TomTexts forPackage(BuildContext context, String package) {
    final texts = of(context);
    if (package == 'tom_md_editor') return texts;
    return texts.scope.runInScope(
      () => TomScope.withScope(package, () => TomTexts(TomScope.current)),
    );
  }

  /// Runs [body] in the scope `tom_md_editor` is mounted under below the
  /// current one: a host that mounts the editor below its own scope (Tom
  /// Forge's adapter: `tom_forge_md_editor.tom_md_editor`) constructs it,
  /// and makes its actions, here.
  static T inPackageScope<T>(T Function() body) =>
      TomScope.withScope('tom_md_editor', body);

  @override
  bool updateShouldNotify(MdEditorTexts oldWidget) =>
      oldWidget.texts.scopePath != texts.scopePath;
}

/// A word read outside the editor's widgets.
extension MdEditorWords on TomTexts {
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
extension MdEditorGrades on TomTexts {
  /// The grade of the element [id] (an authorization path relative to the
  /// package) under this scope.
  TomAuthState auth(String id) => TomAuthorization.resolveAuth(path(id));
}

/// The words of an element graded below full: the editor's not-permitted
/// text.
extension MdEditorNotPermitted on TomTexts {
  /// What a disabled element says: the user may not change this.
  String get notPermitted => text('editor.notPermittedText.label');
}

/// How a graded element of the editor is drawn: [readOnly] (the editor is
/// read-only) and the element's own [grade] together.
extension MdEditorGradeUse on TomAuthState {
  /// Whether the element is drawn at all.
  bool get shown => isVisible;

  /// Whether the element may be used: its grade is full and the editor is
  /// not read-only.
  bool usable({required bool readOnly}) => isInteractive && !readOnly;
}
