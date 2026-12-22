# Changelog

## 0.1.0

- `ForgeWebworkEditor` honours Forge's `authorizationReadOnly` (webwork 05d_woneb6): it hands the grade to `WebworkAppState.setReadOnly`, reports `capabilities.isReadOnly`, names the changing `webwork.*` actions in `ownEditingActionIds`, refuses undo, redo, save, cut and paste, and its context-menu entries give `forgeNotPermittedTooltip()` as the reason. Copy, select all and search keep working.
- `WebworkForgeModule.fileDrop` (and `WebworkForgeHosting.fileDrop`): the host's drop target for files dragged in from the operating system, set on the session's state (webwork 05a_woneb16). The package itself takes no plugin.
- The shell actions implement `WebworkAttachmentActions` (webwork 05a_woneb14).
- The tests install the texts of `tom_rich_text_editor` and `tom_webwork_documents` beside the other modules'; the formatting actions send the module's command set.
- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
