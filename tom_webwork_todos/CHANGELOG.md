# Changelog

## 0.1.0

- Takes `tom_todo_model ^8.0.0`, so the Webwork applications resolve on todo model 8 again (webwork todomodel8). No code named the retired `TomTodoScope.project`.
- The board asks `WebworkItemIndex` (`itemIndex`, webwork 05a_woneb13); `tom_query` from pub.dev.
- Format 2.0 (webwork 05a_woneb1): the checklist writes a list's items as its
  inline children; a board edit starts from the board with its pins resolved
  (`webworkResolvedBoard`), so moving or unpinning a card finds a pin stored
  as `#<item>`; the condition editor's `type` row offers item types; the
  delete warning finds `#<item>` pins.
- The annotation panel's todo slot is `tom_annotations_ui`'s
  (`TomAnnotationTodoContext`): `WebworkAnnotationTodoRow` reads the section
  from the context's `subject` (webwork 04e_woneb10).
- The checklist is `tom_todo_ui`'s `TomTodoChecklist` (webwork 04e_woneb3):
  `WebworkTodoChecklist` is now `WebworkTodoSectionView`
  (`todo_section_view.dart`), the binding that reads the list from a todo
  section and writes each `TomChecklistEdit` through the codec, keeping
  promotion, the places a delete lists, dependency candidates and moving and
  copying (as a `TomTodoChecklistTransfer`). `WebworkAnnotationTodoRow` wraps
  `TomTodoCopyRow`; `WebworkTodoTransferBar` is gone (`TomTodoTransferBar`);
  `webworkTodoItemReferences` answers `TomTodoReferrer`s.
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
