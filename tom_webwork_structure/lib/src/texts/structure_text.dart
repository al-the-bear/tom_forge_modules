/// The texts `tom_webwork_structure` builds for the user, as text
/// references: the refusals of the structural operations and their reasons,
/// the undo labels of the steps they record, the annotation-follow notice.
///
/// As `tom_webwork_core`'s (`WebworkCoreText`): a [ForgeText] whose key
/// carries the package (`tom_webwork_structure.<id>`), resolved by whoever
/// shows it. This package never resolves.
library;

import 'package:tom_webwork_core/tom_webwork_core.dart';

/// The scope this package's texts are mounted and resolved under.
const webworkStructurePackage = 'tom_webwork_structure';

/// The text [id] of this package's resource file with its parameters.
class WebworkStructureText extends ForgeText {
  const WebworkStructureText(String id, {super.params})
    : super.library(webworkStructurePackage, id);
}
