import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

import 'section_document.dart';

/// What a kind's editor is made from: the opened document, the module that
/// opens it, and the application when the module is activated.
class ForgeSectionEditorRequest {
  const ForgeSectionEditorRequest({
    required this.document,
    required this.module,
    required this.save,
    this.api,
  });

  final ForgeSectionDocument document;
  final ForgeKitModule module;
  final ForgeKitApi? api;

  /// Saves a new body (and, when given, the section's new children) into the
  /// document; answers whether it was written. A save that fails is said to
  /// the user (a container changed since it was read, a file that cannot be
  /// written) and answers false.
  final Future<bool> Function(Object? body, {List<Object?>? children}) save;
}

/// One kind of single-section document an adapter opens: the section's body
/// type it is for, the editor choice it is offered as, and the factory of its
/// editor — as an editor type is for a file extension.
///
/// An adapter package exports a function that makes its kind
/// (`forgeSheetSectionKind()`); the application calls it in the scope it
/// mounts the package under and hands the kinds to
/// `ForgeSectionDocumentsModule`. The choice is graded as
/// `editors.<name>Editor` (from [id]) in [textScope], the adapter's.
class ForgeSectionKind {
  ForgeSectionKind({
    required this.id,
    required this.bodyType,
    required this.label,
    required this.icon,
    required this.create,
    this.description,
    ForgeTextScope? textScope,
  }) : textScope = textScope ?? ForgeTextScope();

  /// The editor choice's id: the key a content type's default names.
  final String id;

  /// The section body type this kind opens (e.g.
  /// `application/vnd.tom.webwork.spreadsheet+yaml`).
  final String bodyType;

  final ForgeText label;
  final ForgeText? description;
  final IconData icon;

  /// The adapter's scope: the kind's texts are read, it is graded and its
  /// editors run there.
  final ForgeTextScope textScope;

  /// Makes the editor of an opened document of this kind.
  final ForgeEditor Function(ForgeSectionEditorRequest request) create;

  /// [label] as the user reads it.
  String get labelText => textScope.resolve(label);

  /// [description] as the user reads it; null when there is none.
  String? get descriptionText => switch (description) {
    final description? => textScope.resolve(description),
    null => null,
  };
}
