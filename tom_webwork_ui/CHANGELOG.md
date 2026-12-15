# Changelog

## 0.1.0

- D6 §4's formatting command set is `tom_rich_text_editor`'s (`TomRichTextCommand`, `TomRichTextCommandSink`, …, re-exported by `rich_text_commands.dart` beside `WebworkRichTextFocus`), and `WebworkFormattingGroup` draws the module's `TomRichTextToolbar` under the scope `tom_rich_text_editor`. `showWebworkLinkDialog` and `WebworkFormattingGroup.palette` are the module's `showTomRichTextLinkDialog` and `tomRichTextPalette`.
- `webworkAction` is a declared test seam (`@visibleForTesting`): the hosts read the table through `webworkActions` and `webworkActionsIn`, and the calendar draws its own add button since its view moved to `tom_calendar_ui`.
- `webworkInstallTextResources`: a root installs its assembled texts before
  the first widget (webwork 04e_woneb2).
- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
