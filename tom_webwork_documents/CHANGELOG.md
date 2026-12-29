# Changelog

## 0.2.0

- `webworkMarkdownOfSection` and `webworkMarkdownFileName`: a text section as Markdown, the `.md` export (webwork 07_woneb12).
- The document body opens on `focusBlockId` (the block a restored tab was left at, an item focused from a card) through the editor's `initialBlockId` (webwork 06_woneb4).
- The read-only text body resolves the projection's markers with `webworkResolveText`, and the undo label of an edit is a `WebworkDocumentsText` reference (webwork 05d_woneb3); the coverage test checks the whole package.

- The editor, its state and style, the `code` and page-break blocks, the block codec's id keeping, the formatting sink and the Markdown file editor moved to the new module `tom_rich_text_editor` (`tom_ai/modules`), which also pins the `appflowy_editor` fork. This package keeps the section binding: `WebworkBlocksCodec` over the module's codec, `WebworkDocumentEditor` over `TomRichTextEditor`, the read-only `WebworkTextSectionBody`, and the `webwork-embed` block as the editor's plugin (`webworkEmbedPlugin`). The embed entry's name is a text in `lib/resources`.

## 0.1.0

- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
- swb2 validation experiment (SP-DOC): `appflowy_editor` over Webwork's own
  persistence — lossless JSON↔YAML blocks codec (`content.blocks`), the
  `webwork-embed` custom block (builder + selection menu item) rendering
  referenced sections of any type inline, scope-aware headline/indent
  rebasing (§3.7), nested embed composition, and a no-Rust/cloud-coupling
  dependency check.
