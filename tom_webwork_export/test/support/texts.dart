/// This package's text references, and core's, resolved in a test as a root
/// resolves them: each package's English file mounted under its name.
library;

import 'package:tom_webwork_testkit/tom_webwork_testkit.dart'
    show installWebworkTexts, webworkTestText;

bool _installed = false;

/// [text] in English: a reference of core or this package resolved with its
/// parameters, a string as it is. Pass it where a renderer takes `text:`.
String exportText(Object? text) {
  if (!_installed) {
    installWebworkTexts(['tom_webwork_core', 'tom_webwork_export']);
    _installed = true;
  }
  return webworkTestText(text);
}

/// [texts] in English, in order.
List<String> exportTexts(Iterable<Object?> texts) => [
  for (final text in texts) exportText(text),
];
