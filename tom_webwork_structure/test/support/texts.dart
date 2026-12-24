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
    installStructureTexts();
    _installed = true;
  }
  return webworkTestText(text);
}

/// Installs the texts this package's tests read: core's, this package's and
/// the calendar model's (an appointment's times and repeat rule), each
/// mounted under its name as a root mounts them.
void installStructureTexts() => installWebworkTexts([
  'tom_webwork_core',
  'tom_webwork_structure',
  'tom_calendar_model',
]);
