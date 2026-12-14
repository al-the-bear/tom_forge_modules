# TomSpecs Document Editor

The model-driven editor of a TomSpecs specification (`*.tomspecs.yaml`), as a
Flutter package of its own (`tom_specs_editor_specification.md` §4.5, DE1). It
renders a document from the TomSpecs model and edits it: the document
controller with its undo stack and change log, the compact tree with chips for
empty subtrees and the field editors of every field kind, the root navigator,
the YAML codec, Markdown import and export, and search through
`tom_spec_engine`.

It has no Forge shell in it and builds for desktop, web, iOS and Android. Two
hosts use it: `tom_specs_editor` (its DocSpecs, CodeSpecs and Implementation
applications, which wrap it in a `ForgeEditor` and a `ForgeView` and bridge its
undo to the shell) and Webwork (its Documents and Review areas). License:
BSD-3-Clause.

## Usage

```dart
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';

final controller = SpecDocumentController(
  modelFuture: loadSpecModelFromAsset(), // the bundled spec model
  review: ReviewStore.inDocument(),
);
await controller.loadDocSpecsText(await file.readAsString());

// The root navigator beside the document pane.
Row(children: [
  SizedBox(width: 280, child: RootNavigatorList(controller: controller)),
  Expanded(child: SpecDocumentPane(controller: controller)),
]);

// Undo and redo are the controller's; a host binds its own buttons or
// shortcuts to them.
await controller.undo();

// Saving is the host's: the document as YAML, and the new save point.
await file.writeAsString(controller.encodeDocSpecs());
controller.save();

// Search through tom_spec_engine.
final page = await SpecDocumentSearch(controller).search(
  const SpecQuery(text: 'order'),
);
```

- **The model** is bundled (`assets/spec_model.json`, written by
  `tomspecs :model-json --target editor` or `tomspecs :editor-build`);
  `loadSpecModelFromAsset` reads it under the same key in every app.
- **Read-only** is the host's switch, `controller.readOnly`: while it is set
  the controller refuses every edit (`SpecDocumentReadOnlyError`), from the
  tree and from an agent's tools alike, the fields stay selectable and
  copyable, and the changing controls are disabled under the tooltip the host
  passes to `SpecDocumentPane` (`readOnlyTooltip`); reading, searching,
  validating and exporting keep working. Forge sets it from the user's
  authorization grade.
- **The change log** (`controller.changeLog`, `SpecChange`) records every edit
  with its turn and tool call, for a host's three-way review; the package
  names no agent.
- **Code fields** (`@ContentType('code*')`) use `tom_dart_editor` with
  summary-backed analysis once the host has registered its summary scopes
  (`tom_dart_analysis`), else a plain text field.
- **Rich Markdown** in labels and values (tables, math, mermaid, images) is
  rendered by the MD Browser component (`tom_md_browser_editor`), constructed
  under the scope `tom_md_browser_editor`; a host mounts that package's texts
  there.

The example (`example/`) shows the navigator and the pane over a new document
on every platform; `test/web_build_test.dart` builds it with dart2js.

## Dependencies

`tom_som_dart_runtime`, `tom_spec_engine` (its memory-free `scripting.dart`
door only), `tom_md_browser_editor`, `tom_dart_editor` and `tom_dart_analysis`,
`tom_editors_shared`, `tom_forge_core` (its platform-neutral
`tom_forge_undo.dart` door only), `tom_file_system` and Flutter. Not
`tom_forge_ui`, `tom_forge_shell`, `tom_forge_kit`, `tom_forge_agentic`, the
terminal, Forge's editor adapters or a webview.

## Debug mode

`kSpecsDocumentEditorDebug` (`lib/src/specs_document_editor_trail.dart`, off by
default, switchable at run time) prints the trail with the prefix `[SD`: edits
with their kind, path and turn, undo and redo, loads, saves, imports, root
switches, searches, a heartbeat and Flutter errors. The example switches it on
with `--trail=specs`.
