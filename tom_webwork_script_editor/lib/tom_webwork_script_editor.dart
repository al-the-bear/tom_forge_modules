/// D33 §3's analyzer-backed script editor (`tom_dart_editor` with its
/// summary-backed analysis), as the desktop, web and Webforge roots mount it:
/// [openWebworkDartScriptEditor] proves the root's summary scope analyses and
/// answers the editor to supply, or why there is none. A root without it —
/// the mobile root, where the analyzer is not shipped — keeps D33 §3.7's
/// plain editor for every `script` section.
library;

export 'src/script_editor.dart';
