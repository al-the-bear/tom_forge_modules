# Changelog

## 0.1.0

- A jump to a cell (`takeBlockReveal`, the Problems list's jump to a formula) selects it in the sheet's tab once the grid has loaded (webwork 06_woneb7, D4 §2.11).
- The grid's two undo labels are `WebworkSpreadsheetsText` references in `lib/resources/` (webwork 05d_woneb3); the coverage test checks the whole package.

- The grid is `tom_sheet_ui`'s and the sheet `tom_sheet`'s (webwork
  04e_woneb6): `WebworkSheetGrid` is now `WebworkSheetSectionView`, the
  section binding and the grid's `TomSheetEditor`; `WebworkSheetCellView`,
  `WebworkFormulaBar`, `WebworkSheetClipboard`, `webworkSheetGridStyle` and
  `showWebworkFormulaAsDart` are the module's `TomSheetCellView`,
  `TomSheetFormulaBar`, `TomSheetClipboard`, `tomSheetGridStyle` and
  `showTomSheetFormulaAsDart`. `webworkFormulaReferenceHeadlines` takes the
  text of a reference that resolves to nothing. The binding's own texts and
  elements are in `lib/resources/`. The section format is unchanged.
- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
