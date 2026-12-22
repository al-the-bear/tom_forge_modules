import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTextResourceProvider, TomTextTemplate, TomTexts;
import 'package:tom_forge_core/tom_forge_core.dart' show ForgeText;

/// The package this library's texts are mounted and read under.
const editorsSharedPackage = 'tom_editors_shared';

/// A text of `tom_editors_shared` (its
/// `lib/resources/tom_editors_shared_en.json`) as a [ForgeText.library]: the
/// standard editing actions' labels and descriptions, the same in every
/// editor, read at the root under [editorsSharedPackage], where every
/// application mounts the library.
class EditorsSharedText extends ForgeText {
  /// The text [id] (`<section>.<element>.<key>`) with its parameters.
  const EditorsSharedText(String id, {super.params})
      : super.library(editorsSharedPackage, id);
}

/// [text] in the installed texts' words, for an API that takes a string (an
/// action's label, an undo entry's description): resolved when the string is
/// asked for. Without installed texts its path is shown. This package is
/// below `tom_forge_kit`'s `ForgeTextScope`, so it reads Tom Core itself.
String editorsSharedWords(ForgeText text) {
  final params = {
    for (final MapEntry(:key, :value) in text.params.entries)
      key: value is ForgeText ? editorsSharedWords(value) : value,
  };
  if (!TomTextResourceProvider.isAppResourceProviderInstalled) {
    return TomTextTemplate.renderText(text.key, key: text.key, params: params);
  }
  return TomTexts(TomScope.defaultScope).text(text.key, params: params);
}
