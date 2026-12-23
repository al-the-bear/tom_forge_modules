# Changelog

## 0.2.1

- The source view's find bar (`tom_file_editors`' `TomTextSource`) is made in `tom_file_editors`' scope at the root (`TomFileEditorTexts.atRoot`), where the hosts mount its words.

## 0.2.0

- **Texts and authorization** through Tom Core's text resources (`tom_yaml_editor_en.json`, `tom_yaml_editor_auth.json`): `YamlSchemaEditor` captures the scope it is constructed in (`constructionScope`) and puts `YamlEditorTexts` above its tree; the tool bar, the source view's parse error, the problems pane, the row buttons, both context menus, the add-key dialog, the null value's conversions, the pop-out and the inspector read their words there. A host constructs the editor in the scope it mounts the package under (Tom Forge's adapter below its own scope, Webwork at the root). Validation and parser messages stay as they come.
- **Elements and grades:** the row buttons, the context-menu entries, the mode switch, the conversion menu, the pop-out button and the inspector's Apply are elements with their own grades (left out for none, disabled under the not-permitted text below full), the changing ones tagged `edit` (`destructive` on Remove). The editor's own element `editor.yamlEditor` honours the read grade: none draws nothing, below full the editor opens read-only, navigating, searching, selecting and copying keep working.
- `YamlEditorActions`' factories and `descriptors` read their words under the scope they are called in (`descriptorsFor(texts)` takes them explicitly); `YamlStandaloneIntegration` takes the editor's texts; `AddKeyType.label` takes the texts. `YamlSchemaEditor` is no longer `const`.
- `YamlEditorTexts.inPackageScope` runs a body in the scope the package is mounted under below the current one (Tom Forge's adapter constructs the editor there); the mode label is cut rather than overflowing.

- **Read-only:** `YamlSchemaEditor.readOnlyTooltip` shows the node actions and
  context menu items that change the document disabled with that tooltip
  instead of hiding them. Read-only, undo and redo (their keys and actions,
  and the value popout's) change nothing, the context menu still opens with
  expanding, collapsing and the inspector, and the node actions keep the
  inspector (which is read-only too). Before, the history changed a
  read-only document and the menu did not open at all.
- `YamlEditorActions` (the YAML editor's own actions) moved here from
  `tom_editors_shared`; exported by `tom_yaml_editor.dart`.
- **Breaking:** text mode and the subtree inspector draw through
  `tom_file_editors`' `TomTextSource` instead of `tom_editors_shared`'s
  removed `TextEditorCore`. `SchemaMarkerGenerator.generate` answers
  `TomTextMarker`s (`severity` instead of `type`). Look, highlighting,
  markers, line numbers and the editing actions stay; the source view gains
  find (Cmd/Ctrl+F). The clipboard and line-editing actions of the action
  integration run on the source only while text mode shows it.
- `YamlSyntaxHighlighter` is the shared `YamlHighlighter` of
  `tom_text_highlight` (the one YAML tokenizer of the Forge editors and
  `tom_file_editors`) in the editor's `YamlHighlightColors`. The colours are
  unchanged; trailing comments on list items, a lone `-`, nested dashes and
  `|+` / `>2` block indicators are now coloured as such. The spans' `type`
  labels are the shared token classes (`attr`, `punctuation.colon`,
  `bullet`, `meta`, ...).

## 0.1.0

- Initial project structure
- Core architecture: non-destructive YAML model, schema walker, editor registry
- Convention-based embedded editor system (`key-<type>:` pattern)
- Customizable theming system
