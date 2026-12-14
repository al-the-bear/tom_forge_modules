# Changelog

## 0.1.0

- The TomSpecs document editor taken out of `tom_specs_editor` into a package
  of its own (`tom_specs_editor_specification.md` §4.5, DE1): the document
  controller (undo, change log `SpecChangeLog`), the compact tree and field
  editors (`SpecDocumentPane`, `SpecDocumentTreeView`), the root navigator
  (`RootNavigatorList`), the YAML codec, Markdown import and export, search
  through `tom_spec_engine` (`SpecDocumentSearch`), and the bundled spec model
  (`loadSpecModelFromAsset`). Rich Markdown through the MD Browser component;
  no Forge shell; builds for desktop, web, iOS and Android; debug mode.
