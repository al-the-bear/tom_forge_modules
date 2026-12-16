# Changelog

## Unreleased

- Moved from `app_webwork` into `tom_forge_modules`, beside the libraries, so
  a library can take it as a dev dependency without reaching an application
  repository (LAYERS-2).
- `text_coverage.dart`: the text and authorization coverage every Webwork
  package's tests run, with the carriers and the non-user calls defined once
  (webwork 05d_woneb1). Takes `tom_resource_testing` by path.
- `resource_mounts.dart`: a composition root's `tom-resources:` mounts
  against the packages of its graph with and without a resource file
  (webwork 05d_woneb2). Takes `yaml`.

## 0.1.0

- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
