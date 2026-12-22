/// A text of this package that leaves it as a reference: the undo labels of
/// the grid's writes, which the history resolves when it shows the entry.
///
/// A [ForgeText] whose key carries the package
/// (`tom_webwork_spreadsheets.<id>`), as the pure-Dart packages' are
/// (`WebworkCoreText`): the history resolves every label from the root scope,
/// where every root mounts this package under its name.
library;

import 'package:tom_webwork_core/tom_webwork_core.dart' show ForgeText;

/// The scope this package's texts are mounted and resolved under.
const webworkSpreadsheetsPackage = 'tom_webwork_spreadsheets';

/// The text [id] of this package's resource file with its parameters, as a
/// reference that resolves from the root scope.
class WebworkSpreadsheetsText extends ForgeText {
  const WebworkSpreadsheetsText(String id, {super.params})
    : super.library(webworkSpreadsheetsPackage, id);
}
