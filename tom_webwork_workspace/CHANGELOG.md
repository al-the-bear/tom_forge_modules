# Changelog

## 0.1.0

- The Markdown file's rich view and its round trip are `tom_rich_text_editor`'s (`TomMarkdownWysiwyg`, `tomMarkdownRoundTrip`, `TomMarkdownRewriteText`), constructed under the scope `tom_rich_text_editor`; the package takes the module instead of `tom_webwork_documents`.
- The todo file's transfer bar is `tom_todo_ui`'s `TomTodoTransferBar`,
  constructed under the scope `tom_todo_ui` (webwork 04e_woneb3).
- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
