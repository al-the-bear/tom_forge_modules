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

The shell (`tom_webwork_ui`) declares the seam and holds no plugin, because
`super_drag_and_drop` cannot be resolved in every application the shell is
part of: in Webforge its `irondash_engine_context` needs `code_assets` 1 while
Forge's PDF viewer needs 2. The standalone and browser roots depend on this
package and set the seam; Webforge has no drop target until that is resolved.
The pre-release 0.10.0-dev.2 is taken because the stable 0.9.x pins `win32` 5,
which the rich-text editor's `appflowy_editor` fork cannot share; its
native-assets hook logs a Rust error under `flutter test`, which does not
fail the run.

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
