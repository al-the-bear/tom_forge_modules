import 'forge_text.dart';

/// The package this library's texts are mounted and read under.
const forgeCorePackage = 'tom_forge_core';

/// A text of `tom_forge_core` (its `lib/resources/tom_forge_core_en.json`)
/// as a [ForgeText.library]: a configuration setting's validation and hook
/// messages, read at the root under [forgeCorePackage] by whichever
/// component shows them.
class ForgeCoreText extends ForgeText {
  /// The text [id] (`<section>.<element>.<key>`) with its parameters.
  const ForgeCoreText(String id, {super.params})
    : super.library(forgeCorePackage, id);
}
