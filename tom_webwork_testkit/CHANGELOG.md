# Changelog

## Unreleased

- `installWebworkTexts` finds a package outside the repository folder (the
  calendar model) through the package configuration of the
  package under test (webwork 05d_woneb17).
- Moved from `app_webwork` into `tom_forge_modules`, beside the libraries, so
  a library can take it as a dev dependency without reaching an application
  repository (LAYERS-2).
- `text_coverage.dart`: the text and authorization coverage every Webwork
  package's tests run, with the carriers and the non-user calls defined once
  (webwork 05d_woneb1). Takes `tom_resource_testing` by path.
- `resource_mounts.dart`: a composition root's `tom-resources:` mounts
  against the packages of its graph with and without a resource file
  (webwork 05d_woneb2). Takes `yaml`.
- `webwork_texts.dart`: `installWebworkTexts` and `webworkTestText`, the
  Webwork packages' texts resolved in a test as a root resolves them; and
  `bin/webwork_coverage.dart`, the coverage checks run as a process for a
  package whose test graph cannot take the testkit (`tom_webwork_core`)
  (webwork 05d_woneb3). The carriers include the pure-Dart packages' and the
  spreadsheets' reference types; `resource_mounts.dart` counts a pure-Dart
  package with a resource file as one to mount. Takes `tom_forge_core` and
  `tom_core_kernel` by path.

## 0.1.0

- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
