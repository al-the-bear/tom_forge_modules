# Changelog

## 0.2.0

* Texts and authorization through the resource files: every user-visible
  word is an entry of `lib/resources/tom_md_docspecs_en.json`, every
  interactive element (quick-fix menu entries, the for-each banner's
  create and remove buttons, the schema picker's buttons and filter field,
  the form fields, the info panel's toggles, the notation's collapsed
  blocks) is declared in `lib/resources/tom_md_docspecs_auth.json` and
  follows its grade: not built when hidden, disabled with the editor's
  not-permitted tooltip when below full. Both are read below the editor's
  scope (`<editor scope>.tom_md_docspecs`, `MdEditorTexts.forPackage`), where
  a host that offers the plugin mounts the package.
* The words the schema support hands the editor (a type's tooltip, the
  quick fixes' captions, the validator's own message, the words a template
  inserts) come from the package's texts below the editor's scope;
  `MdDocSpecsSupport`, `MdSchemaValidator`, `SchemaTemplateHelper` and
  `setSchema` take them as `texts` (default: those of the scope they are
  made in).
* Messages as text references: `DropTargetInfo.reason` and
  `QuickFixAction.label` are `ForgeText`s (`tom_forge_core`), resolved where
  they are shown; the form editor's field errors likewise.
* `MdNotationPlugin`: `textPackage` is `tom_md_docspecs`, and
  `displayName(TomTexts)` reads its name from the package's texts.
* `MdNotationPlugin`: the reading notation in the preview — fenced divs as a
  block syntax, bracketed spans and citation shapes as inline syntaxes, each
  element in the mode its kind has in `NotationReadingModes`, extents and
  kinds from `tom_som_dart_runtime`'s scanner.

## 0.1.0

* First version: moved out of `tom_md_editor` as a plugin package.
