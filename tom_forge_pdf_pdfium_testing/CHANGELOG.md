# Changelog

## Unreleased

- `forgePdfTestStorageOf` gives the POSIX path on every host, as the
  in-memory files and the fake engine key them (the editors failed to open
  in the tests on Windows).

## 0.1.0

- The PDFium editor's undo subject, its skips and the test decoder, from
  `tom_forge_pdf_editors_testing`, which is split by engine (CMP-9); the
  subject's host runs in a bare kit (`ForgePdfTestKit`), not a shell.
