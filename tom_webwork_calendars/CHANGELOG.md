# Changelog

## 0.2.0

- The calendar view, its theme and its event key moved to `tom_calendar_ui` (`TomCalendarView`, `tomCalendarStyle`, `tomCalendarEventKey`). This package keeps the section binding, renamed `WebworkCalendarSectionView` (state `WebworkCalendarSectionViewState`); `occurrence.key` stays as an extension on the index entry.

## 0.1.0

- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
