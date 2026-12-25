import 'package:tom_forge_core/tom_forge_core.dart' show ForgeText;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;

/// The package the layout's texts and grades are mounted and read under.
const areaLayoutPackage = 'tom_area_layout';

/// Where the layout reads its own texts and grades: the library's scope at
/// the root (the workspace guideline `i18n.md` section 4.5). Its wordings
/// (the action bar's pinned entries, the panel toggles, a tab's close
/// button) are the same whichever application shows the layout; every
/// application that shows it mounts `lib/resources/tom_area_layout_en.json`
/// and `tom_area_layout_auth.json` there.
abstract final class TomAreaLayoutTexts {
  /// The layout's text scope.
  static final ForgeTextScope textScope = ForgeTextScope.library(
    areaLayoutPackage,
  );
}

/// A text of the layout as a [ForgeText.library], for a kit type that takes
/// a reference (an action's title): read at the root under
/// [areaLayoutPackage] wherever it is shown.
class TomAreaLayoutText extends ForgeText {
  /// The text [id] (`<section>.<element>.<key>`) with its parameters.
  const TomAreaLayoutText(String id, {super.params})
    : super.library(areaLayoutPackage, id);
}
