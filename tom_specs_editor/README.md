# tom_specs_editor

> **Cross-references.**
> [`tom_specs_model/doc/tom_specs_editor_specification.md`](../../ai_build/tom_specs_model/doc/tom_specs_editor_specification.md)
> is the authority for **what this app must be** — its Forge applications,
> layout, modules, access layers, canonical paths and undo model, plus the two
> referent registers its code cites (decisions and open ends). This README is
> the short orientation; that document owns the specification, and this package
> deliberately carries no `doc/` folder of its own so there is only one
> description of the application —
> [tom_specs_documentation_standard.md](../../ai_build/tom_specs_model/doc/tom_specs_documentation_standard.md) §6.

The **TomSpecs Editor** — a Tom Forge desktop app for authoring
DocSpecs / CodeSpecs / Implementation specifications.

It launches a Tom Forge shell hosting:

- a model-driven **document editor** over the bundled spec model,
- the ported **structure browser** + structural review,
- an embedded **Claude Code agent** (chat composer, prompt queue, prompt
  trail) built on the shared agent UI.

## Architecture

| Layer | Package |
| --- | --- |
| Forge shell (launcher, panels, modules) | `tom_forge_ui`, `tom_forge_core` |
| Reusable agent/chat **UI** | `tom_forge_agentic` |
| Agent provider/model API + placeholder engine (no UI) | `tom_core_agentic` |
| The document editor (controller, compact tree, root navigator, YAML codec, Markdown import/export, search), free of the shell | `tom_specs_document_editor` |
| Spec object model + bundled `spec_model.json` | `tom_specs_model` / `tom_specs_clitool` (build-time), bundled by `tom_specs_document_editor` |

## Status

Functional. The shell registers three top-level applications — **DocSpecs**,
**CodeSpecs**, **Implementation** — behind a toolbar switcher, each with the
common **4-region layout** (document / structure / navigator + change-log /
chat). DocSpecs is the fully wired application; CodeSpecs and Implementation
render phase-aware surfaces with the real TomSpecs methodology content for their
phase.

Implemented across `lib/src/`:

- **`document/`** — the hosts of the document editor package
  `tom_specs_document_editor` (`tom_specs_editor_specification.md` §4.5):
  `SpecDocumentEditor` wraps its `SpecDocumentPane` in a `ForgeEditor`,
  bridges its undo to the shell's actions and its `authorizationReadOnly` to
  the controller's read-only switch (Forge's page `ui_authorization.md`,
  "Read-only editors"); `RootNavigator` wraps its root
  navigator in a `ForgeView`; `SpecFileEditor` opens a `*.tomspecs.yaml` file
  of the shell. The controller, the compact tree, the root navigator with its
  model-version footer, the bundled `spec_model.json` and the **DocSpecs +
  markdown import/export** are the package's.
- **`structure/`** — the ported structure browser + structural review (keyed by
  structural path; `review/structure_review.yaml`, `TOM_SPECS_REVIEW_FILE`
  override).
- **`agent/`** — an embedded spec agent suite (chat composer, prompt queue,
  prompt trail) with a spec agent engine (brain / conversational runtimes,
  memory plane, prompt composer, tools, script runner).
- **`config/`** — config editors with a config rail, preferences
  (`.tom/editor_preferences.yaml`, `TOM_SPECS_PREFS_FILE` override), and
  raw-file editing.

The working folder is the workspace: the app reads and writes it through one
`TomLocalFileSystem`, which is also its Forge shell's file system — the review
file, the preferences, `*.docspecs.yaml` documents, the files a prompt
injects, the raw config files and the agent sidecars under `.tom/`
(profiles, templates, chat variables, queue, trail, settings, bridge choice,
session id — `tom_core_agentic`'s stores, each moved by its `TOM_SPECS_*_FILE`
variable). The app starts once the review file, the preferences, the chat
variables, the profiles and the agent settings are loaded.

Version **1.0.0+1**. Covered by 31 test files carrying **272 tests**, spanning
the above areas plus undo and shell navigation.

Not published: `publish_to: 'none'`, and outside the release-1 published set —
excluded by name in
[`tom_specs_clitool/tool/release_set.yaml`](../../ai_build/tom_specs_clitool/tool/release_set.yaml),
so nothing in the released chain may depend on it.

## Build

```bash
flutter pub get
flutter analyze
flutter test
flutter build linux --no-tree-shake-icons   # or: windows | macos
```

`--no-tree-shake-icons`: the live preview of Flutter-layout content
(`SpecLayoutPreview`) interprets layouts with tom_d4rt_flutter, which makes
`IconData` at run time, so the icon fonts must stay whole.

The suite also runs as the `editor` step of the SOM conformance driver
([`tom_som_conformance/tool/run_all_suites.sh`](../../ai_build/tom_som_conformance/tool/run_all_suites.sh)),
which is run after every model change and checks the pub cache first, so a
red editor suite is reported where model changes are checked:

```bash
../../ai_build/tom_som_conformance/tool/run_all_suites.sh editor
```
