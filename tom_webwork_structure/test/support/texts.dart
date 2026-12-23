/// This package's text references, and core's, resolved in a test as a root
/// resolves them: each package's English file mounted under its name.
library;

import 'package:tom_webwork_testkit/tom_webwork_testkit.dart'
    show installWebworkTexts, webworkTestText;

bool _installed = false;

/// [text] in English: a reference of core or this package resolved with its
/// parameters, a string as it is.
String structureText(Object? text) {
  if (!_installed) {
    installWebworkTexts(['tom_webwork_core', 'tom_webwork_structure']);
    _installed = true;
  }
  return webworkTestText(text);
}
