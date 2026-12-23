## 0.2.0

- **Texts and authorization** through Tom Core's text resources (`tom_md_math_en.json`, `tom_md_math_auth.json`), read below the editor's scope (`<editor scope>.tom_md_math`) where a host mounts the plugin: the plugin's name, the preview's edit button, the overlay and the renderer's messages; the math renderer's own message is shown as it comes, inside an entry (`renderer.mathErrorText`).
- **Elements and grades:** the preview's edit button and the overlay's Save are graded (left out for none, disabled under the editor's not-permitted text below full), both tagged `edit`.
- Follows `tom_md_editor` 0.2.0: `textPackage`, `displayName(TomTexts)`; the overlay carries the editor's texts into its dialog.

- Follows `tom_md_editor`'s `MdContentPlugin.buildPreview(..., {VoidCallback? onEdit})`:
  the math preview draws no edit button while the editor is read-only
  (`onEdit` is `null`).

## 0.1.0

- First version: moved out of `tom_md_editor` as a plugin package.
