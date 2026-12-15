# Changelog

## 0.1.0

- The board widget is `tom_board_ui`'s `TomBoardView` (webwork 04e_woneb2):
  `WebworkBoardView` hosts it over a `kanban` section, constructed under the
  scope `tom_board_ui`, and keeps the projection, the body writes, the D8
  §3.3 drop write-through, the overlay, promotion, todo transfer and the D12
  card focus. The column dialogs (`board_column_dialogs.dart`) are the
  module's.
- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
