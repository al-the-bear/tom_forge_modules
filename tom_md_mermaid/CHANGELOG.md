## 0.2.0

- **Texts and authorization** through Tom Core's text resources (`tom_md_mermaid_en.json`, `tom_md_mermaid_auth.json`), read below the editor's scope (`<editor scope>.tom_md_mermaid`) where a host mounts the plugin: the plugin's name, the preview's edit button, the overlay and the renderer's header and fallback. Mermaid's own error output is shown as it comes.
- **Elements and grades:** the preview's edit button, the renderer's source toggle and edit button and the overlay's Save are graded (left out for none, disabled under the editor's not-permitted text below full), the changing ones tagged `edit`.
- Follows `tom_md_editor` 0.2.0: `textPackage`, `displayName(TomTexts)`; the overlay carries the editor's texts into its dialog.

- Follows `tom_md_editor`'s `MdContentPlugin.buildPreview(..., {VoidCallback? onEdit})`:
  the diagram preview draws no edit button while the editor is read-only
  (`onEdit` is `null`).

## 0.1.0

- First version: moved out of `tom_md_editor` as a plugin package.
