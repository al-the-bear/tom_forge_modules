# tom_webwork_file_drop

Webwork's **drop target for files dragged in from the operating system**
(D2 §2.5): a file dropped onto a section's tab becomes an item of its own MIME
type, one undo step for the whole drop.

## What is here

- **`webworkFileDrop`** — the shell's `WebworkFileDropSource`: it wraps a tab
  in `super_drag_and_drop`'s `DropRegion`, reads every dropped file (its name
  and exact bytes) and hands them to the shell, whose `runWebworkAddFiles`
  makes the sections and names the first in a notice with *Open*.

## Why a package of its own

The shell (`tom_webwork_ui`) declares the seam and holds no plugin: a
composition root decides whether it takes drops. All three roots do — the
standalone and browser roots set `WebworkAppState.fileDrop`, Webforge hands it
to `WebworkForgeModule` (`tom_webwork_forge`) as `fileDrop`.

`super_drag_and_drop` comes from the Tom fork of its 0.10.0-dev.2
pre-release, `al-the-bear/tom_super_native_extensions`, branch
`tom/0.10.0-dev.2-code-assets-2`: upstream's `irondash_engine_context`
0.6.0-dev.0 needs `code_assets` 1, which no graph holding Forge's PDFium
viewer (`code_assets` 2) resolves, so the fork takes `irondash_engine_context`
from `al-the-bear/tom_irondash` (on `code_assets` 2) and its own
`super_clipboard` and `super_native_extensions` beside it. The fork also gives
the Rust crate its `[lib] name`, which the build hook looks up. The stable
0.9.x is no way out: it pins `device_info_plus` below 12 and so `win32` 5,
which the rich-text editor's `appflowy_editor` fork cannot share. What the
forks carry is recorded in the opensource quest's fork registry.

## Entry point

`package:tom_webwork_file_drop/tom_webwork_file_drop.dart` — the only one. It
pulls in Flutter, the shell (`tom_webwork_ui`) and `super_drag_and_drop`.

## Example

```dart
import 'package:tom_webwork_file_drop/tom_webwork_file_drop.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// A composition root gives the shell its drop target once, after building
/// the app state; every section tab then takes dropped files.
void bindFileDrop(WebworkAppState app) {
  app.fileDrop = webworkFileDrop;
}
```

The compiled form of this section is
[`example/readme_example.dart`](example/readme_example.dart): the fence above
appears there verbatim, so a snippet that drifts from the API fails a test
rather than a reader.

License: BSD-3-Clause (see `LICENSE`).

Quest context: `_ai/quests/webwork/` (D2 §2.5; webwork 05a_woneb14).

Under `flutter test` no platform plugin is registered, so there
`webworkFileDrop` gives the tab back without a drop region (a test of the
region sets `debugWebworkFileDropEnabled`).

Status: 0.1.0 — green under `flutter test`; a real drop needs the platform and
is checked by hand.
