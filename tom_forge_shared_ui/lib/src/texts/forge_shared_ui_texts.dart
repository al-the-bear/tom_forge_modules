import 'package:tom_forge_core/tom_forge_core.dart' show ForgeText;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;

/// The package this widget library's texts are mounted and read under.
const forgeSharedUiPackage = 'tom_forge_shared_ui';

/// Where a widget of this library reads its texts and its grades: the
/// library's scope at the root (the workspace guideline `i18n.md` section
/// 4.5). Its fixed wordings ("Cancel", "No notifications") are the same
/// wherever a widget of it is shown; every application mounts
/// `lib/resources/tom_forge_shared_ui_en.json` there.
abstract final class ForgeSharedUiTexts {
  /// The library's text scope.
  static final ForgeTextScope textScope = ForgeTextScope.library(
    forgeSharedUiPackage,
  );
}

/// A text of this library as a [ForgeText.library], for a kit type that takes
/// a reference (an action's title): read at the root under
/// [forgeSharedUiPackage] wherever it is shown.
class ForgeSharedUiText extends ForgeText {
  /// The text [id] (`<section>.<element>.<key>`) with its parameters.
  const ForgeSharedUiText(String id, {super.params})
    : super.library(forgeSharedUiPackage, id);
}
