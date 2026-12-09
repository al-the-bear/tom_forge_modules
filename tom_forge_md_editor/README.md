# Tom Forge Markdown Editor

Forge's Markdown editor adapter. `ForgeMdEditor` makes the Markdown editor
(`tom_md_editor`) a Forge text editor (`ForgeTextEditor`) over the Forge kit:
document, cursor, selections, decorations, dirty state, the editing actions,
and the docspec validation as diagnostics.

It is a package of its own so an application takes the adapters it uses and
nothing of the others' editors.

## The Markdown plugins

The adapter runs the editor with all of its plugin packages, so Forge's
Markdown editor has every feature: Mermaid diagrams (`tom_md_mermaid`) and
math (`tom_md_math`) in the preview (`forgeMdContentPlugins()`, each used while
the editor settings `enableMermaid` / `enableMath` are on), DocSpecs schemas
(`tom_md_docspecs`) and reviews (`tom_md_review`) on the controller, whose
extensions (`MdDocSpecsEditing`, `MdReviewEditing`) the package exports.

## How it reaches the application

The adapter takes a `ForgeKitModule` and, optionally, the `ForgeKitApi` of the
application (`api:`). Without one it asks the module (`forgeKitApiOf`: a
module that implements `ForgeKitApiProvider`, as the panel shell's own module
does). With an API it routes the editing actions and key bindings through it
(`ShellEditorIntegration`), reads its editor settings
(`getEditorSpecificConfig('md')`) and reports diagnostics; without one the
editor works on its own.

## Registering

The package exports a function that makes its editor type, the kit's
`ForgeKitEditorType` (`forgeMarkdownEditorType()`: `.md`, `.markdown`), in the scope it is called
in. An application calls it in the scope it mounts the package under (its
package name) and takes the type with the other types it opens files with;
the panel shell:

```dart
final components = ForgeShellComponents(
  editorTypes: [forgeInScope('tom_forge_md_editor', forgeMarkdownEditorType)],
);
```

## The file kind

The package also exports a function that makes its file kind, the kit's
`ForgeKitFileKind` (`forgeMarkdownFileKind()`: `.md`, `.markdown`), made in the scope it is called
in; its editor `ForgeMarkdownFileEditor` reads and saves its file
through a `ForgeFileSession`: the controller keeps the one history, the
session the bytes (encoding, byte-order mark and line endings kept), the
editor saves its own file and a file changed on disk is not written over
(`ForgeSessionFileFrame` shows its state). An application registers the kind
with the module that opens its files; importing the package registers
nothing. Tom Forge:

```dart
ForgeFileEditorsModule(
  fileKinds: ForgeFileKindRegistry([
    forgeInScope('tom_forge_md_editor', forgeMarkdownFileKind),
  ]),
);
```

## Texts and authorization

The package's texts are in `lib/resources/tom_forge_md_editor_en.json` and its
authorization declarations in `lib/resources/tom_forge_md_editor_auth.json`: the editor
(`editors.mdEditor`: its name and purpose in **Open With**, the title of an
editor without a file), the file kind's name (the editor's) and the settings page
(`configuration.forgeEditorMdPanel`, its sections and settings). They are read, and the
editor and its settings are graded, in the scope the editor type, the file kind
and the editors are made in. An application mounts the package under its
package name (`buildkit.yaml`, `tom-resources`) and makes the type and the kind there,
as the package's tests do.

While the user's authorization grades the editor `read` (`authorizationReadOnly`), it takes
no edit: the source pane is read-only, the formatting tool bar and the source pane's undo and
redo are greyed out with the not-permitted tooltip, the preview offers no edit, undo, redo and
save are refused, and `insertText`, `replaceRange`, `deleteRange` and `replaceAll` change
nothing; `capabilities.isReadOnly` is true. The preview, selecting, copying, finding and
scrolling keep working, and editing works again once the grade is lifted
(`test/read_only_test.dart`).

## Testing

`ForgeMarkdownFileEditor` passes Forge's undo conformance harness with no check skipped
(`test/undo_conformance_test.dart`). The subject that drives it,
`ForgeMarkdownFileSubject`, is in the test-support package `tom_forge_md_editor_testing`
(a dev_dependency), so an application composing the kind runs the same
checks; the suites make the kind's editors with `tom_forge_ui_testing`'s
`ForgeFileKindTestBed`.

## Dependencies

`tom_md_editor`, `tom_forge_kit`, `tom_forge_shared_ui`, `tom_forge_core`,
`tom_editors_shared` —
never `tom_forge_shell` (`tom_forge_app/test/platform_layering_test.dart`
PL-8); test support only as dev_dependencies. The Markdown editor brings its preview's webview
(`flutter_inappwebview`), Mermaid (`tom_mermaid_view`) and math
(`flutter_math_fork`). Layer 3 of
`tom_ai/modules_forge/_agent_guidelines/platform_architecture.md`.

## License

BSD-3-Clause; see [LICENSE](LICENSE).
