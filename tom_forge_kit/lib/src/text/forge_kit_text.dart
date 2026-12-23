import 'package:tom_forge_core/tom_forge_core.dart' show ForgeText;

import 'forge_text_scope.dart';

/// The package this library's texts are mounted and read under.
const forgeKitPackage = 'tom_forge_kit';

/// A text of `tom_forge_kit` (its `lib/resources/tom_forge_kit_en.json`) as a
/// [ForgeText.library]: the same wherever it is shown (a menu's title, the
/// Open With entries, the editors' shared text settings), read at the root
/// under [forgeKitPackage], where every application mounts the kit.
class ForgeKitText extends ForgeText {
  /// The text [id] (`<section>.<element>.<key>`) with its parameters.
  const ForgeKitText(String id, {super.params})
    : super.library(forgeKitPackage, id);
}

/// [text] in the installed texts' words, for a kit API that hands a string
/// on (a menu's title, a context menu entry's label, a decoration's
/// tooltip): resolved when the string is asked for.
String forgeKitWords(ForgeKitText text) => ForgeTextScope.root.resolve(text);
