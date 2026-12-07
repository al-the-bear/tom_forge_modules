# Changelog

## Unreleased

* A failed save's `HttpException` carries its user text as a `ForgeText`
  (`text`) of `lib/resources/tom_md_http_en.json`; `message` is the
  developer message. The package has an empty authorization file (it shows
  nothing) and its text and authorization coverage tests.
* A URL without a last path segment gives no title instead of the English
  `document`.

## 0.1.0

* First version: moved out of `tom_md_editor` as a plugin package.
