# Changelog

## 0.1.0

- The analyzer-backed script editor (`openWebworkDartScriptEditor`, `WebworkDartScriptEditor`, `webworkScriptEditorScope`, `webworkScriptEditorImplicitImports`) moves to `tom_webwork_script_editor` (webwork 10_woneb1); this package no longer depends on `tom_dart_editor`, `tom_dart_analysis`, `tom_editors_shared` or the analyzer.
- Registers the contacts section's body (webwork 07_woneb10, D41 §7): `WebworkContactsSectionBody` from `tom_webwork_ui` under `application/vnd.tom.webwork.contacts+yaml`.
- Registers the Calendar area's view (webwork 07_woneb9): `tom_calendar_ui`'s `TomCalendarBrowser` over the area's entries (`WebworkContentViewRegistry.calendarArea`).
- The analyzer pin moves from 14.7.0 to 14.8.0, the version the summary bundler and the rest of the editor stack (`tom_specs_editor`, `tom_dart_analysis`) resolve, so the roots' script-editor bundles can be built again (webwork wwbundles1).
- Takes `tom_todo_model ^8.0.0`, so the Webwork applications resolve on todo model 8 again (webwork todomodel8). No code named the retired `TomTodoScope.project`.
- The editors are registered under their MIME types (webwork 05a_woneb14).
- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
