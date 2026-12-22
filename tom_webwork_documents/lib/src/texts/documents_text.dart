/// A text of this package that leaves it as a reference: the undo label of
/// the editor's write, which the history resolves when it shows the entry.
///
/// A [ForgeText] whose key carries the package
/// (`tom_webwork_documents.<id>`), as the pure-Dart packages' are
/// (`WebworkCoreText`): the history resolves every label from the root scope,
/// where every root mounts this package under its name.
library;

import 'package:tom_webwork_core/tom_webwork_core.dart' show ForgeText;

/// The scope this package's texts are mounted and resolved under.
const webworkDocumentsPackage = 'tom_webwork_documents';

/// The text [id] of this package's resource file with its parameters, as a
/// reference that resolves from the root scope.
class WebworkDocumentsText extends ForgeText {
  const WebworkDocumentsText(String id, {super.params})
    : super.library(webworkDocumentsPackage, id);
}
