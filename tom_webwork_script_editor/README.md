# tom_webwork_script_editor

D33 §3's **analyzer-backed script editor**, as the desktop, web and Webforge
roots supply it to the shell: `tom_dart_editor` over the root's summary scope,
with completion, diagnostics and the document's own history.

## What is here

- **`openWebworkDartScriptEditor`** — registers a root's summary scope and
  proves it analyses before the editor is offered. It runs two probes,
  because an analyzer that is not ready answers "no findings" exactly like a
  clean program: an undefined name must be flagged, and
  `document.require('x')` must be clean. It answers the editor, or the reason
  there is none (a root logs it to the D3 §7 log and keeps the §3.7 plain
  editor).
- **`WebworkDartScriptEditor`** — the implementation of the shell's
  `WebworkScriptSourceEditor` seam (`SummaryBackedDartCodeEditor` from
  `tom_dart_analysis`, the analysis plugin of `tom_dart_editor`), its
  sessions following the section's history.
- **`webworkScriptEditorScope`**, **`webworkScriptEditorImplicitImports`** —
  what each root's `buildkit.yaml` declares and its scope test holds its
  generated `SummaryScopes` helper to. The scope itself (bundles and helper)
  belongs to each root, because Flutter asset keys are package-relative.

## Why a package of its own

The editor carries the analyzer. In a package of its own, the content views
(`tom_webwork_views`) carry none, and a root that does not ship the analyzer —
the mobile root, where it would add megabytes for an editor a phone does not
offer — takes the views without it; its `script` sections keep D33 §3.7's
plain editor, which D33 is explicit is "part of C9, not an outage".

## Entry point

`package:tom_webwork_script_editor/tom_webwork_script_editor.dart` — the only
one. It pulls in Flutter, the shell (`tom_webwork_ui`), `tom_dart_editor`,
`tom_dart_analysis` and the pinned `analyzer`.

## Example

```dart
import 'package:tom_webwork_script_editor/tom_webwork_script_editor.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// A root opens the editor once at start-up, over its own generated summary
/// scopes, and supplies it to the shell; without it every `script` section
/// keeps the plain editor.
Future<void> supplyScriptEditor(
  WebworkAppState app,
  Future<void> Function() initializeScopes,
) async {
  final opening = await openWebworkDartScriptEditor(
    initializeScopes: initializeScopes,
  );
  app.scriptSourceEditor = opening.editor;
}
```

The compiled form is `example/readme_example.dart`.

License: BSD-3-Clause (see `LICENSE`).

Status: 0.1.0 — green under `flutter test`, with no network, credential or
device needed.
