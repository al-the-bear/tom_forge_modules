# Changelog

## 0.1.0

- The board model is `tom_board`'s (webwork 04e_woneb2).
- The DOM's template instantiation and sheet row and column commands call
  `tom_webwork_structure` (W3; webwork 04d_woneb3).
- W4 of the Webwork modules (webwork 04d_woneb2): the script DOM, its
  content views, the splice, `WebworkScriptContext` and the D35 agent
  document tools moved here from `tom_webwork_core`. Two entry points: the
  default `tom_webwork_scripts.dart` is interpreter-free, and `d4rt.dart`
  holds the host, its worker, the bridges and the D4rt formula backend.
- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
