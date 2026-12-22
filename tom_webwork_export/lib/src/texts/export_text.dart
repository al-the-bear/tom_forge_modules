/// The texts `tom_webwork_export` builds for the user, as text references:
/// the visitor's warnings, the markers the output carries in place of what it
/// could not render, the AI context's elision note, the refusals of an export
/// path.
///
/// As `tom_webwork_core`'s ([WebworkCoreText]): a [ForgeText] whose key
/// carries the package (`tom_webwork_export.<id>`), resolved by whoever shows
/// it — the warnings by the flow that surfaces them, the markers and notes
/// the output carries by the resolver the caller hands in
/// ([WebworkSerializeProfile.text], D5 §7). This package never resolves.
library;

import 'package:tom_webwork_core/tom_webwork_core.dart';

/// The scope this package's texts are mounted and resolved under.
const webworkExportPackage = 'tom_webwork_export';

/// The text [id] of this package's resource file with its parameters.
class WebworkExportText extends ForgeText {
  const WebworkExportText(String id, {super.params})
    : super.library(webworkExportPackage, id);
}
