# Changelog

## Unreleased

- `ScriptedPdfJsPage` plays the bridge's read-only: `setReadOnly` refuses
  `add`, the new `fill` (a form field value, `fields`) and undo / redo; a
  page loaded with `readonly=1` takes no annotation until loaded again.
  `add` answers whether the page took the annotation.

## 0.1.0

- The pdf.js editor's undo subject, its skips and the scripted pdf.js page,
  from `tom_forge_pdf_editors_testing`, which is split by engine (CMP-9); the
  subject's host runs in a bare kit (`ForgePdfJsTestKit`), not a shell.
