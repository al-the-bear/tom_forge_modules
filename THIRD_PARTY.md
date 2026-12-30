# Third-party software — Webwork's libraries

Webwork is licensed under the BSD 3-Clause License; the text is in
[`LICENSE`](LICENSE) and in each package's folder. That licence covers
Webwork's own code. This file lists the work of others that **Webwork's
libraries** — the `tom_webwork_*` packages of this repository — are built on,
and the terms each of them set. Forge's own packages beside them are covered
by their own licence files; the applications that ship Webwork
(`app_webwork`: `tom_webwork_app`, `tom_webwork_web`, `tom_webwork_webforge`)
list what they add in `app_webwork/THIRD_PARTY.md`.

It lists the **direct** dependencies of every `tom_webwork_*` package of this
repository. Development-only dependencies are not conveyed with the product
and are not listed. Transitive packages are not listed here: a Flutter build
collects the licence text of every package it links, transitive ones
included, into the application it produces.

The list is maintained by hand and checked by
`tom_webwork_core/test/wonecodeprpd10_third_party_test.dart`, which fails when a
package declares a dependency that has no row here, or a row names a dependency
nothing declares.

## Modified third-party work

Webwork consumes six packages in a form that differs from what their
original authors published.

### `kpasslib` — MIT

- **Upstream:** <https://github.com/korovan-software/kpasslib>, by Vladimir
  Skorokhodov. Version 1.1.2.
- **Modified.** `tom_kdbx_store` uses the fork, published on pub.dev as
  [`tom_kpasslib`](https://pub.dev/packages/tom_kpasslib) `1.1.2+tom.4` from
  <https://github.com/al-the-bear/tom_kpasslib>, branch `tom/1.1.2-patches`.
  The branch is upstream 1.1.2 plus these changes:
  - 2026-11-12 — runs on the web (no `dart:io` in the library), the KDF
    parameters of a new database can be set, and `xml` 7 is allowed; published
    as `tom_kpasslib`.
  - 2026-11-12 — a KDBX 4 binary's protected flag is read the right way round
    (upstream read it inverted, so every save flipped it).
  - 2026-11-12 — KDBX 3: the XML is built in document order, so a protected
    binary keeps the protected values readable.
  - 2026-11-19 — the auto-type types are exported.
- **Where the changes are:** the commits on that branch after upstream's
  1.1.2. Each is a single-purpose commit.
- **Used by:** no `tom_webwork_*` package directly. `tom_kdbx_store` (in the
  Tom workspace at `tom_ai/core_extension/tom_kdbx_store`) is the one package that declares
  `tom_kpasslib`, under KDBX types of its own, and Webwork reaches KDBX only
  through that package — `tom_webwork_core` behind its `tom_webwork_kdbx.dart`
  entry point, and the desktop roots.

### `appflowy_editor` — used under MPL-2.0

- **Upstream:** <https://github.com/AppFlowy-IO/appflowy-editor>, by AppFlowy
  and its contributors. Version 6.2.0. Upstream releases all of its code under
  both the GNU Affero General Public License version 3 and the Mozilla Public
  License 2.0.
- **Used under MPL-2.0.** Of the two licences upstream offers, Webwork takes
  the editor under the Mozilla Public License 2.0, in Webwork and in
  Webforge. Webwork's own licence is BSD-3-Clause, and the AGPL would
  extend its copyleft — network-use clause (AGPL §13) included — over the
  whole application. The MPL is file-level: the editor's files, those the
  fork modified included, stay under MPL-2.0 and their source must stay
  available, while the application they are built into, a Larger Work (MPL
  §3.3), is conveyed under BSD-3-Clause.
- **With every release:** the fork's `LICENSE`, which carries the MPL-2.0 text
  beside the AGPL's and which a Flutter build collects into the application's
  licence page; and the Source Code Form of the editor as built (MPL §3.2) —
  the fork's branch below at the commit the release's lockfiles resolve (the
  `resolved-ref` of `appflowy_editor`), which is public on GitHub.
- **Modified.** Webwork uses the fork
  <https://github.com/al-the-bear/tom_appflowy_editor>, branch
  `tom/6.2.0-flutter-3.44`. The branch is the published 6.2.0 plus three
  changes:
  - 2026-07-20 — `TextInputClient.onFocusReceived` implemented, which
    Flutter 3.44 and later require.
  - 2026-10-02 — the `device_info_plus` constraint widened to `<14`.
  - 2026-10-05 — `file_picker` raised to `^12`, and the editor's internal
    picker service adapted to its API.
- **Where the changes are:** the commits on that branch after the 6.2.0
  import. The modified source files remain under MPL-2.0; its text is at
  <https://mozilla.org/MPL/2.0/> and in the fork's `LICENSE`.
- **Used by:** no `tom_webwork_*` package directly. `tom_rich_text_editor`
  (in the Tom workspace at `tom_ai/modules/tom_rich_text_editor`) is the one
  package that declares the fork, as the rich-text editor it wraps, and
  Webwork reaches it through that module — `tom_webwork_documents` writes its
  embed block against the editor's types through the module's `appflowy.dart`
  entry point, and `tom_webwork_ui` and `tom_webwork_workspace` use the
  module's editor and tool bar.

### `pluto_grid` — MIT

- **Upstream:** <https://github.com/bosskmk/pluto_grid>, by PlutoGrid
  (bosskmk). Version 8.1.0. Copyright (c) 2020 PlutoGrid.
- **Modified.** Webwork uses the fork
  <https://github.com/al-the-bear/tom_pluto_grid>, branch
  `tom/8.1.0-row-heights`. The branch is upstream's `8.1.0` tag plus two
  changes:
  - per-row heights: a `PlutoRow.height`, the body and frozen-column lists
    laid out by each row's own extent, and scrolling, paging and pointer
    selection following those extents;
  - an always-shown scrollbar paints its horizontal thumb before the first
    sideways scroll.
  Both are generic grid features, offered upstream as pull requests; nothing
  in them is specific to Webwork.
- **Where the changes are:** the commits on that branch after the `8.1.0`
  tag, recorded in `tom_sheet_ui/pluto_grid_fork.yaml` (in the Tom workspace
  at `tom_ai/modules/tom_sheet_ui`) and held by its
  `test/woneqrb11_fork_conformance_test.dart`. The modified files remain
  under upstream's MIT terms.
- **Used by:** `tom_sheet_ui`, the grid, which declares the fork; and
  `tom_webwork_spreadsheets`, which declares the same pin for the grid's
  state manager its test hook hands out.

### `super_drag_and_drop` and `irondash_engine_context` — MIT

- **Upstream:** <https://github.com/superlistapp/super_native_extensions>
  (`super_drag_and_drop`, `super_clipboard`, `super_native_extensions`), by
  Superlist / Matej Knopp, version 0.10.0-dev.2; and
  <https://github.com/irondash/irondash> (`irondash_engine_context`), by
  Matej Knopp, version 0.6.0-dev.0.
- **Modified.** Webwork uses the forks
  <https://github.com/al-the-bear/tom_super_native_extensions>, branch
  `tom/0.10.0-dev.2-code-assets-2`, and
  <https://github.com/al-the-bear/tom_irondash>, branch
  `tom/0.6.0-dev.0-code-assets-2`. The changes are dependency constraints
  and the build hook's crate name: `irondash_engine_context` on `code_assets`
  ^2.2.0 and `native_toolchain_rust` ^1.1.0, the three superlist packages
  taking each other and `irondash_engine_context` from the forks, and the Rust
  crate's `[lib] name`. No code of either package is changed.
- **Where the changes are:** the commits on those branches after upstream's
  `super_native_extensions-v0.10.0-dev.2` tag and `main` at `4dcb310`,
  recorded in the opensource quest's fork registry. The modified files remain
  under upstream's MIT terms.
- **Used by:** `tom_webwork_file_drop`, which declares the fork of
  `super_drag_and_drop` (the drop target for files dragged in from the
  operating system, D2 §2.5).

### `tom_d4rt` — MIT

- **Upstream:** d4rt, by Moustapha Kodjo Amadou, first published in 2025.
  Copyright (c) 2025 Moustapha Kodjo Amadou.
- **Modified.** `tom_d4rt` is an extended clone of d4rt, published on pub.dev
  and developed at <https://github.com/al-the-bear/tom_d4rt>, whose history
  holds the changes.
- **Used by:** `tom_webwork_scripts`.

### `dcli` — MIT

- **Upstream:** <https://github.com/onepub-dev/dcli>, by S. Brett Sutton and
  contributors. Version 10.4.7.
- **Modified.** Published on pub.dev as
  [`tom_dcli`](https://pub.dev/packages/tom_dcli) `10.4.7+tom.1` from
  <https://github.com/al-the-bear/tom_dcli>, branch `tom/10.4.7-no-ini`:
  upstream 10.4.7 plus two commits — `Parser.iniDecode()` reads INI files with
  dcli's own `IniConfig` instead of the `ini` package, which is LGPL-3.0
  (offered upstream from the branch `pr/drop-ini`), and the package renamed to
  `tom_dcli`, its libraries `package:tom_dcli/...`.
- **Used by:** no `tom_webwork_*` package directly. `tom_d4rt_dcli` 2.0.0, the
  bridge corpus `tom_webwork_scripts` grants a `full`-profile script, is built
  on it; a script imports it as `package:tom_dcli/dcli.dart`.

### `flutter_inappwebview` — Apache-2.0

- **Upstream:** <https://github.com/pichillilorenzo/flutter_inappwebview>, by
  Lorenzo Pichilli. Version 6.2.0-beta.3. Copyright 2023 Lorenzo Pichilli.
  The package is federated: `flutter_inappwebview` and its seven companions
  `flutter_inappwebview_platform_interface`, `flutter_inappwebview_android`,
  `flutter_inappwebview_ios`, `flutter_inappwebview_macos`,
  `flutter_inappwebview_linux`, `flutter_inappwebview_windows` and
  `flutter_inappwebview_web`, each under Apache-2.0.
- **Modified.** Webwork's path to it is the fork
  <https://github.com/al-the-bear/flutter_inappwebview>, branch `main`, checked
  out in the Tom workspace at `tom_ai/xternal/tom_flutter_inappwebview`. The
  branch is upstream 6.2.0-beta.3 plus these changes:
  - 2026-03-28 — the federated packages depend on each other by path rather
    than by published version;
  - 2026-04-12 — the Linux implementation's texture and software-rendering
    path (`flutter_inappwebview_linux/linux/`);
  - 2026-06-30 — a build-tool marker file; no change to the library;
  - 2026-11-17 — the Linux implementation bundles the WPE libraries under
    their SONAMEs (`flutter_inappwebview_linux/linux/CMakeLists.txt`), with
    the notes in `flutter_inappwebview_linux/WPE_BACKEND.md`.
  The other commits after upstream's only re-resolve the example
  applications' lockfiles.
- **Where the changes are:** the commits on that branch by `al-the-bear` after
  upstream's 2026-02-10 commit. The modified files remain under Apache-2.0.
- **Used by:** no `tom_webwork_*` package directly. The Tom UI module
  `tom_mermaid_view` (`tom_ai/modules`) depends on it: the Markdown editor's Mermaid diagrams
  (`tom_md_editor`, linked through `tom_webwork_workspace` by `tom_webwork_app`
  and `tom_webwork_webforge`, and through Forge's shell by
  `tom_webwork_forge`). The D33 script editor (`tom_dart_editor`, `tom_dart_analysis`) does not
  reach it, and neither does the browser root (`tom_webwork_web`; seam
  BROWSER-REACH).

## Dart and Flutter packages

| Package | Upstream | Licence | Used by |
| --- | --- | --- | --- |
| `flutter` | The Flutter SDK — <https://github.com/flutter/flutter>, the Flutter Authors | BSD-3-Clause | `tom_webwork_calendars`, `tom_webwork_desktop`, `tom_webwork_documents`, `tom_webwork_forge`, `tom_webwork_passwords`, `tom_webwork_spreadsheets`, `tom_webwork_todos`, `tom_webwork_ui`, `tom_webwork_views`, `tom_webwork_workspace` |
| `material_ui` | <https://pub.dev/packages/material_ui> (<https://github.com/flutter/packages/tree/main/packages/material_ui>), the Flutter Authors | BSD-3-Clause | `tom_webwork_calendars`, `tom_webwork_documents`, `tom_webwork_forge`, `tom_webwork_passwords`, `tom_webwork_spreadsheets`, `tom_webwork_todos`, `tom_webwork_ui`, `tom_webwork_views`, `tom_webwork_workspace` — Flutter's Material library, a package of its own since Flutter 3.50 |
| `tom_d4rt` | see *Modified third-party work* | MIT | `tom_webwork_scripts` |
| `analyzer` | <https://pub.dev/packages/analyzer>, the Dart project authors | BSD-3-Clause | `tom_webwork_script_editor`, `tom_webwork_scripts` |
| `archive` | <https://pub.dev/packages/archive>, Brendan Duncan | MIT | `tom_webwork_core` |
| `file_picker` | <https://pub.dev/packages/file_picker>, Miguel Ruivo | MIT | `tom_webwork_forge` |
| `flutter_local_notifications` | <https://pub.dev/packages/flutter_local_notifications> (<https://github.com/MaikuB/flutter_local_notifications>), Michael Bui | BSD-3-Clause | `tom_webwork_desktop` — the system notifications reminders and appointments ring through (D4 §2.10): the operating system's on macOS, Windows and Linux, the browser's Notification API on the web; its platform packages (`_platform_interface`, `_linux`, `_windows`, `_web`) are BSD-3-Clause too, `timezone` BSD-2-Clause, `clock` Apache-2.0 |
| `file_selector` | <https://pub.dev/packages/file_selector>, the Flutter Authors | BSD-3-Clause | `tom_webwork_forge` |
| `http` | <https://pub.dev/packages/http>, the Dart project authors | BSD-3-Clause | `tom_webwork_desktop` — the client the git tier reaches servers through |
| `meta` | <https://pub.dev/packages/meta>, the Dart project authors | BSD-3-Clause | `tom_webwork_core`, `tom_webwork_export`, `tom_webwork_scripts`, `tom_webwork_structure` |
| `path` | <https://pub.dev/packages/path>, the Dart project authors | BSD-3-Clause | `tom_webwork_core`, `tom_webwork_desktop`, `tom_webwork_workspace` |
| `pluto_grid` | see *Modified third-party work* | MIT | `tom_webwork_spreadsheets` — the grid's state manager, which the view's test hook hands out (the grid itself is `tom_sheet_ui`'s) |
| `url_launcher` | <https://pub.dev/packages/url_launcher>, the Flutter Authors | BSD-3-Clause | `tom_webwork_passwords` — the D10 §5 open-in-browser affordance on a password section's URL field |
| `super_drag_and_drop` | see *Modified third-party work* | MIT | `tom_webwork_file_drop` — the drop target for files dragged in from the operating system (D2 §2.5) |
| `uuid` | <https://pub.dev/packages/uuid>, Yulian Kuncheff | MIT | `tom_webwork_core`, `tom_webwork_forge`, `tom_webwork_scripts`, `tom_webwork_todos`, `tom_webwork_ui` |
| `yaml` | <https://pub.dev/packages/yaml>, the Dart project authors and Kirill Simonov | MIT | `tom_webwork_core`, `tom_webwork_testkit` |
| `tom_d4rt_dcli` | <https://github.com/al-the-bear/tom_d4rt>, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_scripts` |
| `tom_d4rt_host` | Tom workspace, `tom_ai/d4rt/tom_d4rt_host`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_scripts` — the resident worker isolate a script runs in, one interpreter per bridge set, the parsed-program cache and the capture of what a run prints |
| `tom_basics` | <https://pub.dev/packages/tom_basics>, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ai`, `tom_webwork_core`, `tom_webwork_desktop`, `tom_webwork_documents`, `tom_webwork_forge`, `tom_webwork_passwords`, `tom_webwork_scripts`, `tom_webwork_structure`, `tom_webwork_ui`, `tom_webwork_workspace` — the structured diagnostics port and its file sink, and the small utilities (cancellation, hashing, YAML, globs, the protected clipboard, the output transcript a script run is shown with) |
| `tom_ui_support` | Tom workspace, `tom_ai/modules/tom_ui_support`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_documents`, `tom_webwork_forge`, `tom_webwork_passwords`, `tom_webwork_todos`, `tom_webwork_ui`, `tom_webwork_workspace` — readable colours (WCAG AA), the editing-surface marker, the notice queue |
| `tom_host_ui` | Tom workspace, `tom_ai/modules/tom_host_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_desktop`, `tom_webwork_forge`, `tom_webwork_ui` — the two-flavour clipboard, the protected-clipboard bindings and the print path, on the desktop and (over `web`) in the browser |
| `tom_credentials_ui` | Tom workspace, `tom_ai/modules/tom_credentials_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_desktop`, `tom_webwork_forge`, `tom_webwork_ui` — the key and token prompts, the sign-in item and the platform keychain (over `flutter_secure_storage`) |
| `tom_annotations_ui` | Tom workspace, `tom_ai/modules/tom_annotations_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ui` — the annotation panel on a section, the store controller, the backend migration and conversion panel, the undelivered-annotations indicator, the editor registry |
| `tom_storage_ui` | Tom workspace, `tom_ai/modules/tom_storage_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ui` — opening and saving across storage tiers: the location picker, the GitHub and git dialogs, the storage step with the access-token step and its report, save as |
| `tom_sync_ui` | Tom workspace, `tom_ai/modules/tom_sync_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ui` — the sync status and its indicator, the three-way merge view |
| `tom_tool_installer` | <https://pub.dev/packages/tom_tool_installer>, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ui` — the Agent SDK server's install and availability messages as values |
| `tom_tool_installer_ui` | Tom workspace, `tom_ai/modules/tom_tool_installer_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ui` — the wording of those messages and the install help |
| `tom_calendar_ui` | Tom workspace, `tom_ai/modules/tom_calendar_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_calendars`, `tom_webwork_views` — the date, time and repeat fields, the appointment editor and the calendar view |
| `tom_rich_text_editor` | Tom workspace, `tom_ai/modules/tom_rich_text_editor`, Peter Nicolai Alexis Kyaw | BSD-3-Clause (its own files; the `appflowy_editor` fork it declares is used under MPL-2.0, see *Modified third-party work*) | `tom_webwork_documents`, `tom_webwork_ui`, `tom_webwork_workspace` — the rich-text editor, its blocks, the formatting commands and tool bar, and the Markdown file editor |
| `tom_file_editors` | Tom workspace, `tom_ai/modules/tom_file_editors`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ui`, `tom_webwork_workspace` — the text and `.env` editors, the source editor, YAML and Markdown highlighting, the schema cache and the Markdown renderer (over `markdown`, MIT `highlight` and BSL-1.0 `json_schema`) |
| `tom_todo_ui` | Tom workspace, `tom_ai/modules/tom_todo_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_todos`, `tom_webwork_views`, `tom_webwork_workspace` — the todo row, badges and details editor, the checklist editor and its transfer bar, and the todo-file editor |
| `tom_ai_trail_ui` | Tom workspace, `tom_ai/modules/tom_ai_trail_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_desktop`, `tom_webwork_forge`, `tom_webwork_ui` — the AI trail view: a tab per session, answers through `tom_file_editors`' Markdown renderer |
| `tom_llm` | Tom workspace, `tom_ai/basics/tom_llm`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ai`, `tom_webwork_core`, `tom_webwork_desktop`, `tom_webwork_export`, `tom_webwork_forge`, `tom_webwork_ui` — the provider contract, the run-event union with its run account, the AI sessions and trails, the live-trail and summary-trail formats with their file writer, and the Node search |
| `tom_core_agentic` | Tom workspace, `tom_ai/core_extension/tom_core_agentic`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ai`, `tom_webwork_core`, `tom_webwork_desktop`, `tom_webwork_forge`, `tom_webwork_scripts`, `tom_webwork_ui` — in `agent_tools.dart`, the agent tool framework: declared tools and their registry, the permission scope and its gate order, the invocation record with execution consent, the audit trail, the native and in-process MCP presentations, and preview-then-apply runs; in `agent_sdk.dart`, used by `_ai` and `_app` alone, the Agent SDK transports (the VS Code CLI server, through `tom_vscode_scripting_api`, and the standalone Node child), the session isolates, the availability gate, and the AI server with its install |
| `tom_formula` | Tom workspace, `tom_ai/modules/tom_formula`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_core`, `tom_webwork_desktop`, `tom_webwork_scripts`, `tom_webwork_spreadsheets`, `tom_webwork_structure`, `tom_webwork_ui` — the formula engine: the grammar and printer, the function library, dependency-tracked recalculation across sheets, lowering to Dart, the evaluation-backend port, and the conformance corpus |
| `tom_annotations` | Tom workspace, `tom_ai/modules/tom_annotations`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_core` — annotations on an opaque anchor: comments, anchored todos and appointments, the store contract, the sidecar store with its journal and merge, the container codec, backend selection and migration, the collaboration settings group, the collaboration sync unit and the GitHub Issues backend |
| `tom_sheet` | Tom workspace, `tom_ai/modules/tom_sheet`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_core`, `tom_webwork_export`, `tom_webwork_scripts`, `tom_webwork_spreadsheets`, `tom_webwork_structure`, `tom_webwork_ui` — the spreadsheet model: the sheet, its codec, the row and column operation and the cell operations |
| `tom_sheet_ui` | Tom workspace, `tom_ai/modules/tom_sheet_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause (its own files; the `pluto_grid` fork it declares is MIT, see *Modified third-party work*) | `tom_webwork_spreadsheets` — the spreadsheet grid: cells with computed values, the formula bar, row heights, copy, paste and fill, the cell commands |
| `tom_calendar_model` | Tom workspace, `tom_ai/modules/tom_calendar_model`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_calendars`, `tom_webwork_core`, `tom_webwork_scripts`, `tom_webwork_structure`, `tom_webwork_ui`, `tom_webwork_views` — the calendar model: appointments, the recurrence subset and its editing, time frames, times in words, tasks, and the RFC 5545 codec |
| `tom_contacts_model` | Tom workspace, `tom_ai/modules/tom_contacts_model`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_core`, `tom_webwork_ui` — contacts as vCard 4.0 records: the record, the `.vcf` reader and writer, import by `UID`, merge per record, the map form of a contacts section |
| `tom_document_format` | Tom workspace, `tom_ai/modules/tom_document_format`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_core` — the document format of record: a section's fragment as a map with its canonical emission and per-type canonical bodies, the bundle manifest, part file names, the KDBX entry layout (behind `kdbx.dart`), and documents read and written as parts in the three forms |
| `tom_contacts_ui` | Tom workspace, `tom_ai/modules/tom_contacts_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ui` — the contact view, editor and list and the `.vcf` import review the contacts section and the Contacts area show |
| `tom_todo_model` | <https://pub.dev/packages/tom_todo_model>, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_core`, `tom_webwork_scripts`, `tom_webwork_structure`, `tom_webwork_todos`, `tom_webwork_ui`, `tom_webwork_workspace` — the shared todo model and the `*.todo.yaml` file codec: the schema's field set, the splice edits, the date-code ids, the decisions journal, the relocation plan |
| `tom_query` | Tom workspace, `tom_ai/basics/tom_query`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_calendars`, `tom_webwork_core`, `tom_webwork_export`, `tom_webwork_scripts`, `tom_webwork_todos`, `tom_webwork_ui` — querying indexed records: the condition evaluator the D8 §5.2 grammar lowers to, the `match:` grammar and its sort keys, the property sorter, the index contract, and the backlink index |
| `tom_test_support` | Tom workspace, `tom_ai/basics/tom_test_support`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_testkit` — the Dart CLI and the workspace scratch folder the script-editor summary check builds in |
| `tom_resource_testing` | Tom workspace, `tom_ai/core/tom_resource_testing`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_testkit` — the text and authorization coverage checks the shared carriers are handed to |
| `tom_core_kernel` | Tom workspace, `tom_ai/core/tom_core_kernel`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_testkit` — Tom Core's texts (`TomTexts`), which a test reads a text reference with |
| `tom_board` | Tom workspace, `tom_ai/modules/tom_board`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_core`, `tom_webwork_scripts`, `tom_webwork_todos` — the board over any item store: its columns and pins, the projection that puts cards into them, and drop planning |
| `tom_board_ui` | Tom workspace, `tom_ai/modules/tom_board_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_todos` — the board widget: its columns and cards, moving a card by drag or menu, column management and the condition editor |
| `tom_core_kernel_base` | Tom workspace, `tom_ai/core/tom_core_kernel_base`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_calendars`, `tom_webwork_spreadsheets`, `tom_webwork_todos`, `tom_webwork_ui`, `tom_webwork_workspace` — Tom Core's text resources: the scope a component is constructed in and the provider a root installs |
| `tom_flutter_ui` | Tom workspace, `tom_ai/core/tom_flutter_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_spreadsheets` — Tom Core's widgets that read their texts and grades by id: the section binding's own menu entries, refusal dialog and error text |
| `tom_core_storage` | Tom workspace, `tom_ai/core/tom_core_storage`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_core`, `tom_webwork_desktop`, `tom_webwork_forge`, `tom_webwork_scripts`, `tom_webwork_todos`, `tom_webwork_ui`, `tom_webwork_views`, `tom_webwork_workspace` — the storage port, media, on-disk cache and offline commit journal, the local filesystem, the GitHub backend, the IndexedDB medium and the cache cipher; and, in `settings.dart`, the key port, the secret-store port, the device settings file and the settings-key bootstrap, identity and storage locations |
| `tom_core_sync` | Tom workspace, `tom_ai/core_extension/tom_core_sync`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_core`, `tom_webwork_forge`, `tom_webwork_ui` — the keyed three-way merge, conflict records, the history port and its file-medium store, and the sync engine and scheduler |
| `tom_kdbx_store` | Tom workspace, `tom_ai/core_extension/tom_kdbx_store`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_core`, `tom_webwork_desktop`, `tom_webwork_forge` — the KDBX record store, entry history behind the sync history port, the assets entry, the encrypted settings container with its key, token, location and identity groups, and the KDBX key binding |
| `tom_crypto` | <https://pub.dev/packages/tom_crypto>, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_core`, `tom_webwork_passwords` — the protected value a password is held in |
| `tom_github_api` | Tom workspace, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_core`, `tom_webwork_desktop` |
| `tom_forge_core` | Tom Forge, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_core`, `tom_webwork_forge`, `tom_webwork_testkit` — Forge's undo contract and the text reference (`ForgeText`), and the Forge shell the adapter plugs into |
| `tom_forge_kit` | Tom Forge, `tom_ai/modules_forge/tom_forge_kit`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ui`, `tom_webwork_desktop` — the kit's text scope and its state store port (`ForgeStateStore`), which the device settings implement for the area layout |
| `tom_forge_shared_ui` | Tom Forge, `tom_ai/modules_forge/tom_forge_shared_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ui` — Forge's shared look the frame is drawn with: dimensions, the not-permitted presentation, the right panel |
| `tom_area_layout` | Tom Forge, `tom_ai/modules_forge/tom_area_layout`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ui` — the area layout Webwork's frame runs on (D4 §2): the action bar, the panels, the harmonium, the layout's persistence |
| `tom_forge_problems_view` | Tom Forge, `tom_ai/modules_forge/tom_forge_problems_view`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ui` — the bottom panel's Problems tab (`ForgeProblemsView`, D4 §2.11) over the loaded set's findings |
| `tom_forge_output_view` | Tom Forge, `tom_ai/modules_forge/tom_forge_output_view`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ui` — the bottom panel's Output tab (`ForgeOutputView`, D4 §2.11) over the session's channels |
| `tom_configuration_ui` | Tom Forge, `tom_ai/modules_forge/tom_configuration_ui`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_ui` — the Configuration and Account areas' editors: a configuration description's tiles, settings and state lines |
| `tom_file_system` | Tom workspace, `tom_ai/basics/tom_file_system`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_forge`, `tom_webwork_ui`, `tom_webwork_workspace` — the file system every workspace read and write goes through |
| `tom_file_session` | Tom workspace, `tom_ai/modules/tom_file_session`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_workspace` — the per-file editing session the file editors edit through, the tree filter with its presets, and the `.env` codec |
| `tom_office_editor` | Tom Forge, `tom_ai/modules_forge/tom_office_editor`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_desktop` — the office editor's password host contract (`WebworkOfficePasswordHost`) |
| `tom_forge_ui` | Tom Forge, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_forge` |
| `tom_editors_shared` | Tom Forge, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_forge`, `tom_webwork_script_editor` |
| `tom_dart_editor` | Tom Forge, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_script_editor` |
| `tom_dart_analysis` | Tom Forge, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_script_editor` — the script editor's analysis: the summary scopes, the summary-backed analyzer and the editor with it built in |
| `tom_forge_quest_view` | Tom Forge, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_workspace` — the quest view (`ForgeQuestView`) a quest-shaped folder opens in |
| `tom_md_editor` | Tom Forge, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_workspace` — the Markdown editor a `*.md` file's second view is |
| `tom_yaml_editor` | Tom Forge, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_webwork_workspace` — the YAML editor a `*.yaml` file opens in |

The rows from `tom_d4rt_dcli` on are by Webwork's own author. They are listed because they
are separate works with their own terms: Webwork depends on them and they
never depend on Webwork, so Webwork's licence does not extend to them.
Every Forge package — those beside Webwork's in this repository and those of
`tom_forge` — is BSD-3-Clause, so the whole Forge path that `tom_webwork_forge`
and the D33 script editor link is under the same terms as Webwork.

## Copyleft beyond the direct set

`tom_webwork_core/test/kpass3_copyleft_locks_test.dart` reads every package in
every lock of Webwork's applications (`app_webwork`, where the locks are) and
every package each `tom_webwork_*` package links: a GPL, AGPL or LGPL package fails it, and an MPL-2.0 one must be named
here. One transitive package is copyleft today:

- **`dbus` — MPL-2.0.** <https://github.com/canonical/dbus.dart>, by
  Canonical, unmodified from pub.dev; the Linux half of `file_picker`
  (`file_picker_linux`) talks to the desktop portal through it, and the Linux
  half of `flutter_local_notifications` (`flutter_local_notifications_linux`)
  to the notification server. Its files stay under MPL-2.0 and their source is
  the published package on pub.dev (MPL §3.2).

## On the script editor's path

The table above is the direct set. The packages below it are listed as well,
because Webwork reaches them by path rather than from pub.dev on the D33
script editor's path: the editor kit's controls and its highlighter
interface. Their
terms are
what D33 §3.6 relies on when it says the editor's whole dependency path is under
licences compatible with Webwork's.
`app_webwork/tom_webwork_app/test/woneqr49_editor_licence_path_test.dart` reads the
`LICENSE` of every package on that path, transitively, and fails on a missing
or non-permissive one.

| Package | Upstream | Licence | Reached through |
| --- | --- | --- | --- |
| `tom_text_highlight` | Tom workspace, `tom_ai/modules/tom_text_highlight`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_dart_editor` → `tom_editors_shared` |
| `tom_ui_controls` | Tom workspace, `tom_ai/modules/tom_ui_controls`, Peter Nicolai Alexis Kyaw | BSD-3-Clause | `tom_dart_editor` → `tom_editors_shared` |

The core test that checks this file holds the table to the pubspecs in both
directions: every package that the editor reaches **by path** and that no
`tom_webwork_*` package declares is named here, and nothing is named here that
the editor does not reach. Packages the editor reaches from pub.dev are not
listed: their notices travel in the built application.
