/// This package's text references, and those of the packages it renders
/// with, resolved in a test as a root resolves them: each package's English
/// file mounted under its name.
library;

import 'package:tom_webwork_testkit/tom_webwork_testkit.dart'
    show installWebworkTexts, webworkTestText;

bool _installed = false;

/// [text] in English: a reference of core, export, structure or this
/// package resolved with its parameters, a string as it is.
String scriptsText(Object? text) {
  if (!_installed) {
    installWebworkTexts([
      'tom_webwork_core',
      'tom_webwork_export',
      'tom_webwork_structure',
      'tom_webwork_scripts',
    ]);
    _installed = true;
  }
  return webworkTestText(text);
}
