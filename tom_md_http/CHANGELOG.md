# Changelog

## Unreleased

* A save to a server that cannot be reached throws `HttpException` with
  `save.unreachableMessage.text` (it let the client's exception through,
  with no text for the user); `MdEditor` reports a failed save through
  `onSaveFailed`.
* A load that fails for any reason but 404 throws `HttpException` (texts
  `load.failedMessage.text` with `${status}`, `load.unreachableMessage.text`)
  instead of opening an empty document a save would write over the
  server's; a 404 still opens an empty new document.
* A failed save's `HttpException` carries its user text as a `ForgeText`
  (`text`) of `lib/resources/tom_md_http_en.json`; `message` is the
  developer message. The package has an empty authorization file (it shows
  nothing) and its text and authorization coverage tests.
* A URL without a last path segment gives no title instead of the English
  `document`.

## 0.1.0

* First version: moved out of `tom_md_editor` as a plugin package.
