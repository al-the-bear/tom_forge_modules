/// The words and grades of `tom_md_docspecs` outside its widgets.
///
/// The package's resource file is mounted under its name below the editor's
/// scope (`<editor scope>.tom_md_docspecs`), where a host that offers the
/// plugin mounts it. A widget reads it with
/// `MdEditorTexts.forPackage(context, 'tom_md_docspecs')`; code that is no
/// widget (the schema support, the validator, the template helper) holds a
/// [TomTexts] made here.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_forge_core/tom_forge_core.dart' show ForgeText;
import 'package:tom_md_editor/tom_md_editor.dart';

/// The texts of `tom_md_docspecs` below the editor's scope, made in the
/// scope current now: the editor's own (`<host>.tom_md_editor`), or the
/// host's, below which the editor is mounted (`<host>`).
TomTexts mdDocSpecsTexts() {
  TomTexts below() =>
      TomScope.withScope('tom_md_docspecs', () => TomTexts(TomScope.current));
  return TomScope.current.id == 'tom_md_editor'
      ? below()
      : MdEditorTexts.inPackageScope(below);
}

/// [ref] in the words of [texts]: a [ForgeText.id] of this package read
/// under them, a [ForgeText.literal] (a schema's own message) as it is.
String mdDocSpecsResolve(TomTexts texts, ForgeText ref) =>
    ref.isLiteral ? ref.resolve() : texts.word(ref.key, params: ref.params);
