/// The texts `tom_webwork_scripts` builds for the user, as text references:
/// the D35 §5.4 residual-risk statement, the DOM's refusals, the undo labels
/// of a script's and an agent's writes.
///
/// As `tom_webwork_core`'s (`WebworkCoreText`): a [ForgeText] whose key
/// carries the package (`tom_webwork_scripts.<id>`), resolved by whoever
/// shows it. This package resolves only inside a script's worker isolate,
/// with the root's texts the host hands over (`webworkInstalledText`).
library;

import 'package:tom_webwork_core/tom_webwork_core.dart';

/// The scope this package's texts are mounted and resolved under.
const webworkScriptsPackage = 'tom_webwork_scripts';

/// The text [id] of this package's resource file with its parameters.
class WebworkScriptsText extends ForgeText {
  const WebworkScriptsText(String id, {super.params})
    : super.library(webworkScriptsPackage, id);
}
