# Tom Website Editor — Specification

**Module:** `tom_website_editor` (with the pure-Dart `tom_website_editor_core`) in Tom Forge's modules repository · **Status:** implemented
**Configuration:** `tom.website-editor.yaml` at the **tom_forge workspace root** (enterprise_flutter_web's own entry is the `tom.website-editor.yaml` at the root of its repository).
**Related:** enterprise_flutter_web is the first website that follows these patterns; its command contract is documented canonically in `enterprise_flutter_web/website/doc/command_contract.md`, which §7 mirrors, and §7.1–§7.5 state the parts of its content model the editor relies on.

---

## 1. Purpose

`tom_website_editor` is a `tom_forge` module (one or more panels) for **previewing and driving the build/generation workflow of websites that follow the "enterprise_flutter_web" patterns** (a Jaspr site with a separate design system, data-driven content, and a Dart `tool/` generator pipeline). It is **generic**: it edits *any* such website described in its configuration, not just enterprise-flutter. We expect more sites like enterprise-flutter.com/.dev, so the editor is built to register and switch between several.

Two hard design rules:

1. **Process-only, no code dependencies.** The editor never imports or links the website's Dart code. Every action it performs on a website is the **spawning of an external process** (the website's own CLI tools, `jaspr`, `git`, a browser) whose stdout/stderr/exit code it captures. This keeps the editor fully decoupled and generic.
2. **Everything configurable + placeholders.** All paths and command lines come from configuration and are expanded through a **placeholder system**; nothing is hard-coded to a particular website's layout.

A real browser is always available for authoritative visual review; the embedded webview is a convenience.

The module also includes a **first-class editor for its own `tom.website-editor.yaml`** (§6): the configuration that drives every action is authored, validated, and reloaded inside the same shell — no external round-trip.

Beyond previewing and running the generators, the module lets you **browse the website's data model and edit the text that is up for manual intervention** (§6a): the **components**, their **modules** and **optional submodules**, the curated web copy (`tagline` / `summary-md` / `overview-md` / `enables`), the site-level copy, and the standalone pages — edited **in place** with the forge YAML/Markdown editors, respecting the website's override-protection so manual edits survive regeneration. Editing these **data files** is plain file I/O and does **not** breach the process-only rule (which forbids linking the website's *Dart code*, not reading/writing its content).

---

## 2. Configuration: `tom.website-editor.yaml`

The editor reads **`tom.website-editor.yaml`** from the **tom_forge workspace root** (the directory the forge shell is opened on). It registers the websites the editor can operate, each with its paths, preview URLs, and the command templates for every action. All string values may contain `{placeholders}` (see §3).

The filename follows the **`tom.<editor>.yaml`** convention: the `tom.` prefix plus the `website-editor` segment let the forge panel shell associate the file with this module's editor by name alone, so opening it in the shell routes straight to the `WebsiteConfigEditor` (§6) without content sniffing.

```yaml
# tom.website-editor.yaml — at the tom_forge workspace root
version: 1

defaults:
  shell: ["bash", "-lc"]          # how command templates are executed (argv prefix)
  placeholders:
    port: "8080"
    browser: "open"               # macOS; "xdg-open" on Linux, etc.
    repos: "~/Desktop/Code/al_the_bear/inhouse/second_wind"

websites:
  - id: enterprise_flutter_web
    label: "Enterprise Flutter (.com / .dev)"

    # --- paths (configurable; may reference other placeholders) ---
    paths:
      websiteRoot: "{repos}/enterprise_flutter/enterprise_flutter_web/website"
      designDir:   "{repos}/enterprise_flutter/enterprise_flutter_web/design"
      sourceRoot:  "{repos}/enterprise_flutter"          # base for in-place docs/reference
      builtDir:    "{websiteRoot}/build/jaspr"

    # --- preview ---
    preview:
      devUrl:      "http://localhost:{port}"
      builtIndex:  "file://{builtDir}/index.html"

    # --- working directory for commands (placeholder-expanded) ---
    cwd: "{websiteRoot}"

    # --- command templates: each action is an external process ---
    #     (names form the contract with the website's CLI — see §7)
    commands:
      generateContent: "dart run tool/gen_catalog.dart && dart run tool/index_docs.dart"
      extractDesign:   "dart run tool/extract_design.dart"
      generateAll:     "dart run tool/gen_all.dart"
      statusReport:    "dart run tool/gen_status_report.dart"
      smoke:           "dart run tool/contract_smoke.dart"  # optional: non-destructive contract check
      serveStart:      "jaspr serve --port {port}"        # long-lived child process
      build:           "jaspr build"
      openBrowser:     "{browser} {devUrl}"

    # --- content the editor browses + lets you hand-edit (the manual copy, §6a/§6b) ---
    content:
      dir:            "{websiteRoot}/content"
      components:     "components/*.yaml"     # catalog records (mechanical): component → modules → optional submodules
      copy:           "copy/*.md"             # editorial copy — one md per component/module/submodule/home (§7.4)
      areas:          "areas/*.md"            # auto-discovered area definitions (front-matter + body, §7.5)
      site:           "site.yaml"             # nav, categories, featured
      pages:          "pages/*.md"            # standalone pages (override/managed regions)
      editableFields: [tagline, summary, enables]   # curated hand-editable fields (§6a): unsuffixed §7.4 copy-file front-matter; the body is the overview (§7.4)
      manualPin:      "# @manual"             # the YAML pin that protects a field from regeneration
```

Every content generator (`generateContent`, `generateApi`, `extractDesign`,
`generateAll`, `statusReport`) also accepts `--dry-run` — appended by the editor to
offer a **safe probe** that computes and reports (the drift report included) without
writing. `generateAll`/`index_docs`/`generateApi` additionally accept `--reflect` to
generate missing analyzer/API dumps (the `generateApi` command produces the website
spec §20 API documentation — libraries/declarations/members + doc comments). The
optional `smoke` command runs the whole §7 contract non-destructively. These flags are
part of the §7 contract, not editor logic.

Adding another website = another entry under `websites:`. The editor presents the registered websites in a selector. Missing optional commands simply disable their buttons. enterprise_flutter_web's live entry is the `tom.website-editor.yaml` at the root of its repository.

**Run-mode is configuration, not code.** Because every action is a command *template*, switching a website from dev-mode scripts to **compiled binaries** (once its toolchain matures — e.g. `dart compile exe tool/gen_all.dart`) is a pure edit of `tom.website-editor.yaml` — replace `dart run tool/gen_all.dart` with `{websiteRoot}/bin/gen_all` (or a single `tom-web` multi-command binary). The editor is unchanged: it still just spawns the configured process. The same applies to swapping `jaspr` invocations or pointing at a different shell.

---

## 3. Placeholder system

Any configuration string may contain `{name}` tokens — a bare brace pair, **no leading `$`** (the dollar form is avoided so templates don't collide with the VS Code `${…}` prompting system). Resolution order, highest priority first:

1. **Per-website keys** — `paths.*`, `preview.*`, `cwd`, `id` (e.g. `{websiteRoot}`, `{designDir}`, `{devUrl}`).
2. **`defaults.placeholders`** (e.g. `{port}`, `{browser}`, `{repos}`).
3. **Built-ins** — `{port}` (active preview port), `{browser}`, `{home}` (`~`), `{env:VAR}` (environment variable), `{date}`/`{time}`.

Rules: resolution is **recursive** (a placeholder may expand to a string containing more placeholders) with cycle detection and a max depth; `~` and `{home}` expand to the user home; unknown placeholders are an error surfaced in the log (never silently blank). The editor exposes the **fully-expanded** command and cwd in the log before running, so what executes is always visible.

The set of placeholders the website *must* support to be drivable is part of the contract in §7.

---

## 4. Forge module structure

Grounded in the forge contracts (`tom_forge_ui/lib/src/module/forge_module.dart`, `…/components/forge_view.dart`; webview precedent `tom_editors_shared` `MermaidWebView` over `flutter_inappwebview`).

- **`WebsiteEditorModule extends ForgeModule`** — on `activate(ForgeShellApi)` it loads `tom.website-editor.yaml` from the workspace root, builds the website registry, and registers the views. Contributes a **`ForgeConfigPanel`** to reload the config and pick the active website (plus an *Edit configuration* action that opens the config editor, §6).
- **`WebsitePreviewView extends ForgeView`** (persistent panel, `isEditor => false`) — embeds `InAppWebView` and loads the active website's `preview.devUrl` (or `preview.builtIndex` via `file://`). Header actions: refresh, open-in-external-browser (`url_launcher` / the `openBrowser` command), pick website. `sizeHints` ~ min 480×320, preferred 720×520.
- **`WebsiteControlView extends ForgeView`** — the control panel (see §5). Separate view so it can be docked independently of the preview.
- **`WebsiteConfigEditor extends ForgeEditor`** — a schema-aware editor for `tom.website-editor.yaml` built on the existing `tom_yaml_editor` (`ForgeYamlEditor`); saving reloads the registry. Detailed in §6.
- **`WebsiteContentBrowser extends ForgeView`** — renders the active website's **data model** as a tree (component → module → optional submodule, plus `site.yaml` and `pages/`) and opens each record/page for editing. Record editing reuses **`tom_yaml_editor`** (`ForgeYamlEditor`, with the `-md`/`-json` typed inline editors); page editing reuses the **`tom_md_editor`** with override-region support. Detailed in §6a.

The module is generic: all of these views operate on whichever website is selected in the registry; none of them reference a specific site.

---

## 5. Control panel + message log

The control view drives the whole workflow and surfaces results. It contributes:

- **Action buttons**, one per configured command: *Generate content*, *Generate API*, *Extract design*, *Generate all*, *Status report*, *Start / Stop dev server*, *Build*, *Refresh preview*, *Open in external browser*. Each button **spawns the corresponding command template** (§2) as an external process via `ForgeShellApi` process services, in the expanded `cwd`, and reflects running/idle state. Buttons for commands absent from config are hidden/disabled.
- **A message-log pane** backed by `tom_core_kernel`'s `TomObservable`, showing streamed stdout/stderr plus structured **warnings/errors**, including the website generator's **drift report** parsed from its output (the parseable grammar `generateAll` prints — see `command_contract.md` §"The drift report"). Messages are levelled (info / warning / error) and filterable, latest errors pinned. The expanded command + cwd are logged before each run. The editor maps the process **exit code** to a log level via the §7 taxonomy: `0` info, `1` error (a real failure), `2` error tagged as a config/template bug.
- **A status line:** active website, dev-server URL + state, last generate/build time, error/warning counts.

The dev server (`serveStart`) is a long-lived child process the editor owns: it tracks the PID, can stop it, and auto-refreshes the webview when a rebuild completes. No website code is imported — only processes and the dev URL.

---

## 6. Config editor for `tom.website-editor.yaml`

The small `ForgeConfigPanel` of §4 only selects the active website and reloads. The module **also provides a first-class editor for `tom.website-editor.yaml` itself**, so the registry that drives every action is authored inside the same forge shell — no external round-trip.

- **`WebsiteConfigEditor`** — a `ForgeEditor` that opens `tom.website-editor.yaml` from the workspace root. It is **built on the existing `tom_yaml_editor` (`ForgeYamlEditor`)** rather than a bespoke widget: YAML syntax, folding, dirty-state, save lifecycle, and find/replace come from that component. The module layers website-config semantics on top; opening the file from the workspace navigator routes here via `canHandle` — matched on the `tom.website-editor.yaml` filename (§2 naming convention), falling back to `canHandleContent` — and the config panel exposes an *Edit configuration* action.
- **Schema-aware validation.** The document is validated against a **JSON Schema for `tom.website-editor.yaml`** (shipped under `.tom/json-schema/`). Violations — missing required keys, malformed `commands`/`paths`, wrong types — surface inline (gutter/squiggles) and in the §5 message log. Validation reuses the *same* loader/validator the runtime uses, so editor and runtime agree on what a valid config is (single source of truth).
- **Placeholder awareness.** The editor recognizes `{placeholder}` tokens (§3) using the runtime resolver: unknown placeholders are flagged as warnings, and the resolved value is shown on hover. Command templates can therefore be authored safely before anything runs.
- **Save → reload.** A normal save reloads the config: the website registry is rebuilt and all views (§4–§5) refresh, exactly as the config panel's manual reload. A parse/validation failure **blocks** the reload, is reported in the log, and the last-good registry stays active.

The editor edits the *config format*, not any particular website, so it stays generic; the same JSON Schema doubles as authoritative documentation of the website contract (§7) for new site authors.

---

## 6a. Content editor — view the data model, edit the manual copy

Previewing and running generators isn't enough: you need to **see the website's data model** and **edit the text that is up for manual intervention**. The editor does this by editing the website's **content files directly** (plain YAML/MD on disk). This is consistent with the process-only rule — that rule forbids linking the website's *Dart code/logic*; reading and writing its **data files** is plain file I/O and keeps the editor decoupled. Regeneration is still done via the configured commands (§5); the content editor edits the human-owned inputs, and the website's override-protection makes those edits survive the next regenerate.

The editable surface is exactly the website's "web information" layer — for enterprise_flutter_web, the curated copy with its length budgets (§7.4), distinct from the deeper specs/docs.

> **Copy now lives in external Markdown files (§7.4).** The editorial copy is one Markdown file per component/module/submodule and for the site under `content/copy/` (YAML front-matter + a Markdown body). So the "edit the manual copy" surface below is, concretely, **editing those copy files** (and the area files, §7.5) — see §6b for the filesystem explorer. The YAML records keep only mechanical fields.

### What it shows — the data model

- A **content-browser tree** rendering the catalog: **component → module → (optional) submodule**, read from `content/components/*.yaml`, plus `site.yaml` and the `pages/`. Selecting a node opens its record/file in an editor pane.
- **Managed vs manual is surfaced.** Generator-owned fields (`status`, `version`, `license`, `metrics`, `docs`, `reference`, rollups…) are shown **read-only / badged "managed"**; the manual-intervention fields are editable. Provenance from each record's `_generated` block is displayed, so it's always clear what is generated vs hand-owned.

### What it edits — the manual copy

- **Editorial copy** — per §7.4 this lives in the **external copy files** (`content/copy/*.md`), not the YAML records. Each copy file is **YAML front-matter** (`tagline`, `summary`, `enables` — the canonical `editableFields`, unsuffixed) plus a **Markdown body** (the overview). The front-matter scalars edit inline; the body opens in the **`tom_md_editor`** with the override/managed regions round-tripped. The editable fields (`kDefaultEditableFields`) are `[tagline, summary, enables]`.
- **Mechanical records** (`content/components/*.yaml`): purely generator-owned now (`status`, `version`, `license`, `metrics`, `docs`, `api`, rollups, submodule ids) — shown read-only/managed; any field carrying a `# @manual` pin is editable. Edited via the **`tom_yaml_editor`**, whose typed-suffix routing opens a `-md` value in the **Markdown** editor and `links-json` in the **JSON** editor inline (the `-md`/`-json` convention — §7.1).
- **Site-level copy** (`content/site.yaml`): `home.hero-md`, `home.architecture-md`, nav labels, and the architecture-graphic captions — same YAML editor.
- **Standalone pages** (`content/pages/*.md`): edited via the **`tom_md_editor`**, with the **override/managed region markers** (the managed and override insert-marker regions, §7.3) delimited and round-tripped, so generated regions and your overrides stay intact.

### Override-protection awareness

The editor understands the website's **non-destructive conventions**: when you edit a *managed* field it offers to **pin it** (`# @manual`, the configured `content.manualPin`) so your wording survives the next `generateContent`; Markdown override regions are visually delimited and never silently overwritten. After you run *Generate content* / *Generate all* from the control panel (§5), the browser **refreshes from disk** and the drift report (in the log) shows what changed, what was preserved, and what you had pinned.

### Generic + configured

Content locations and the editable field set come from the per-website **`content:`** block in `tom.website-editor.yaml` (§2), so the editor stays generic. A website that doesn't follow these conventions simply omits `content:` and the content browser is disabled for it.

### Reuse

Built on the existing forge editors — `tom_yaml_editor` (`ForgeYamlEditor`, with `-md`/`-json` typed inline editors) and `tom_md_editor` (Markdown with insert-marker region support). The browser is a `ForgeView`; each opened record/page is a `ForgeEditor`. Nothing bespoke beyond wiring the content tree and the managed/editable distinction.

---

## 6b. Website-structure explorer (filesystem)

A **second explorer**, complementary to the data-model content browser (§6a): a
**filesystem tree of the website's content** that mirrors the site structure, for
comfortable editing of the `.md` and `.yaml` files directly. Where §6a is
*data-model-driven* (component → module → submodule synthesised from the records),
this is *file-driven* — it shows the real `content/` tree:

```text
content/
  site.yaml
  areas/*.md                 (one self-contained file per area — §7.5)
  components/*.yaml          (mechanical records)
  copy/*.md                  (component/module/submodule/area/home copy — §7.4)
  pages/*.md                 (standalone pages)
  diagrams/**                (SVG figures)
```

Behaviour:

- Clicking a **`.yaml`** opens it in **`tom_yaml_editor`**; a **`.md`** opens in
  **`tom_md_editor`** (with Mermaid + relative-image preview, §6a).
- It may **group the flat `content/copy/*.md` files by their naming convention**
  (§7.4: `<C>_component.md`, `<C>_<M>_module.md`, `<C>_<M>_<S>_submodule.md`,
  `<A>_area.md`, `home.md`) into a readable component → module → submodule / areas tree,
  while still editing the underlying files.
- **New-file creation follows the §7.4 naming convention** (pick a component/module/area →
  it proposes the correct filename), so copy files land where the loader resolves them.
- Honours the `content:` block of `tom.website-editor.yaml` (the `dir` / globs), so it
  stays generic across websites.

This is the "edit the site from a tree" experience; §6a stays the curated, managed-vs-editable
data view. The two share the underlying `tom_yaml_editor` / `tom_md_editor` components.

---

## 7. Contract with the website (and with enterprise_flutter_web)

Because the editor is process-only, the **interface** between a website and the editor is a small contract. For enterprise_flutter_web this contract is documented canonically in `enterprise_flutter_web/website/doc/command_contract.md`; the rules below mirror it.

- **Command names** the website must satisfy: `generateContent`, `extractDesign`, `generateAll`, `statusReport`, `serveStart`, `build`, `openBrowser`, plus the optional `smoke` (each realized as a shell command in `tom.website-editor.yaml`). A website that lacks one simply omits it.
- **Placeholders** the website's config may rely on: `{websiteRoot}`, `{designDir}`, `{sourceRoot}`, `{builtDir}`, `{devUrl}`, `{port}`, `{browser}`, plus `defaults.placeholders`. `websiteRoot` is the command **working directory** (`cwd`), never passed as a flag — the generators resolve `tool/generate.yaml` and every path relative to the cwd.
- **Flags every content generator accepts:** `--help`/`-h` (prints usage to stdout, exits `0`); `--dry-run` (compute + report, write nothing — the safe probe, `extract_design` included); `--reflect` (on `generateAll`/`index_docs`, generates missing analyzer dumps). An **unrecognised** flag is rejected with usage on stderr and the usage exit code (`2`) — never silently ignored.
- **Behavioral expectations:** commands are non-interactive (read no stdin, never prompt), stream progress to stdout and diagnostics to stderr, `serveStart` keeps running until killed, and they obey a **three-value exit-code taxonomy** the editor branches on:
  - `0` — ran and succeeded.
  - `1` — ran and **failed** (bad input, a generation error, a `gen_all` step failed, or — for the standalone `extractDesign` — the design prototype is absent). A real content/source problem.
  - `2` — **usage error**: an unrecognised argument; the command printed usage to stderr and did nothing. Distinct from `1` so the editor can tell a *template/config bug* from a *real failure*.
  - The behaviour is **invariant to compilation**: swapping `dart run tool/gen_all.dart` for a compiled `bin/gen_all` changes only the template, never the arguments, exit codes, or stdout/stderr behaviour.
- **Metrics are the website's concern, not the editor's.** Whatever per-component/per-module metrics a website surfaces (e.g. enterprise_flutter_web's LOC / tests / test-LOC and module sums) appear inside the site itself (shown in the webview) and in its `statusReport` output (the editor's log echoes `module_status.md` verbatim). The editor stays generic: it neither computes nor interprets metrics — it only spawns the configured commands and renders the site.

For **enterprise_flutter_web**, the website's specification owns this contract and delegates the canonical grammar to `website/doc/command_contract.md`: it stabilizes the CLI entry points (`tool/*.dart`, `jaspr serve/build`), the exit-code taxonomy, and the drift-report grammar. This specification is kept in sync with what enterprise_flutter_web implements.

The editor reads and writes the website's content files (§6a, §6b), so it also relies on these parts of the website's content model, stated here as enterprise_flutter_web defines them.

### 7.1 Typed key suffixes

A YAML key whose name ends in `-md` holds a Markdown string, and one ending in `-json` holds embedded JSON (`summary-md`, `links-json`). The suffix is the forge YAML editor's typed-tag convention: it routes the value to the matching inline editor (`-md` is an alias for `-markdown`). Keys without a suffix are plain strings.

### 7.2 Site config — `content/site.yaml`

The site-level settings: `title`, `tagline-md`, the `nav` entries (`label`, `route`), the component index's `categories` (`id`, `label`, in display order), and `home` (its hero copy and `featured`, a component id; blank means no featured component, so the components page renders the flat grid).

### 7.3 Override markers

What the generator may change in a content file is marked in the file itself, so hand edits survive regeneration:

- **YAML, per key:** a trailing comment `# @manual` pins a key; the generator never overwrites it.
- **Markdown bodies:** regions delimited by invisible HTML comments. `<!--$insert:tom.managed.<key>-->` … `<!--$end-insert-->` is a **managed** region the generator may refresh; `<!--$insert:tom.override.<key>-->` … `<!--$end-insert-->` is an **override** region whose prose replaces what the generator would emit for that key and is never touched. Text outside any region is preserved verbatim, in document order. When both exist for a key, the override wins and the managed region is left as it is.

### 7.4 Copy files — `content/copy/`

Editorial copy for components, modules, submodules and the site lives in external Markdown files, resolved by a naming convention from the record ids (no path is stored in the YAML):

- component `C`: `content/copy/<C>_component.md`;
- module `M` of `C`: `content/copy/<C>_<M>_module.md`;
- submodule `S` of `M` of `C`: `content/copy/<C>_<M>_<S>_submodule.md`;
- the site-level copy: `content/copy/home.md` and `content/copy/news.md`.

A copy file is YAML front-matter with the short fields (`tagline`, `summary`, `enables`) and a Markdown body, the overview. The §7.3 markers apply inside copy files.

### 7.5 Areas — `content/areas/`

Each area is one self-contained file `content/areas/<id>.md`, discovered by scanning the folder (no area list is stored elsewhere): YAML front-matter with `title`, `order` (the areas are sorted by it) and `members` (component ids and/or module ids, hand-picked), and a Markdown body, the area's copy. Areas are hand-authored, never generated.

---

## 8. Genericity and future reuse

The editor targets the *pattern*, not the site: a Jaspr website with a separate `design/`, data-driven `content/`, and a Dart `tool/` pipeline, previewable via `jaspr serve`. Any site matching this — described by a `tom.website-editor.yaml` entry — is editable. Implementation starts under `tom_forge/`; once stable it may move to `tom_agent_container` as reusable code, and the placeholder/config core may be extracted as a small library other Tom tooling can share.

---

## 9. Change list — catch up with the recent enterprise_flutter_web changes

The original gated implementation plan (todos 1–8: config core, module/config editor, preview, control, dev-server, content browser, e2e, optional extraction) is **delivered** — the editor previews and drives the live website and edits its `content/` files. Since then enterprise_flutter_web grew a batch of website changes (prompts 60–73: module groups, a news band, a Tom Overview page, an Impressum page, repo-sourced README/LICENSE/release docs, the `release.md` release marker, and a detailed-content scope limited to d4rt/basics). The list below captures the editor work those changes require. The CSS/visual changes from the same batch (hover underline, the native-dialog popover, footer, doc-row stacking, the docs/API layout) are **not** editor concerns — they are pure rendering and are tracked in `enterprise_flutter_web`'s design work.

1. Support the new component-level `groups:` block as a hand-authored, editable structure. `content/components/*.yaml` now carries `groups: [{label, members: [moduleId, …]}]` — arbitrary module groupings, authored by hand and preserved across regeneration (the generator owns only `[id, name, category, modules]`; modules not listed in any group fall under an "Other modules" section on the component page). Teach `tom_website_editor_core`'s `parseComponentRecord` to classify `groups` as **editable** (not generator-managed), and let `WebsiteContentBrowser` add/rename/reorder groups and assign module ids to them, validating that each member id resolves to a real module in the component. QA: parse a component carrying `groups:`, edit a label and its members, and confirm the block round-trips unchanged across a `generateContent`.

2. Recognize `content/copy/news.md` as a site-level copy file. Like `home.md`, `news.md` is a standalone copy file (it does not follow the per-entity `<C>_…`/`<C>_<M>_…` naming convention) and feeds the home page's news band. The content browser (§6a) and the filesystem explorer (§6b) must list it among the site-level copy alongside `home.md`, and new-file creation must offer it; the Markdown-body editing path is otherwise unchanged. QA: `news.md` appears in both browsers, opens in `tom_md_editor`, and saves.

3. Edit standalone-page front-matter, using the new `content/pages/impressum.md` as the first case. Standalone pages now carry YAML front-matter (`title`, `route`) above the Markdown body; the page editor must surface and edit those front-matter scalars (the `route` in particular determines the page's URL) in addition to the body, with the `@tom:override`/`@tom:managed` regions round-tripped as before. QA: `impressum.md` opens with editable `title`/`route` front-matter and a body that round-trips.

4. Accept an empty `home.featured` in `site.yaml`. The site now ships with no featured component (`home.featured:` is blank, so `/components` renders the flat grid). The site editor and the core validator must treat `home.featured` as optional/empty-valued and offer setting it back to a component id; an empty value must not be flagged as an error. QA: a `site.yaml` with an empty `featured` loads and validates green.

5. Badge repo-sourced README / LICENSE / release docs as read-only provenance in the data-model view. Component and module pages now show their in-repo `README`, `LICENSE`, and `release.md`, resolved server-side from the source tree (`repo_docs_loader`) rather than from `content/`. These are **not** editor-editable (they live in the upstream repos), so the content browser's managed-vs-editable view should surface them as repo-sourced provenance — visible, badged read-only, never offered for inline edit or pinning. QA: a module with a README/LICENSE/release shows all three badged read-only.

6. Update the release-marker provenance to `release.md`. `tom_package_scanner`'s release marker is now the file `release.md` (formerly `RELEASED.md`), and that file also surfaces as a documentation leaf. Any place the editor references the release marker — status provenance labels, managed-field help text, the README/spec mirror of the status ladder — must name `release.md`. QA: the editor's status provenance text and labels reference `release.md`, not `RELEASED.md`.

7. Surface the detailed-content scope as editable site configuration. The site limits its detailed docs/API to a subset of components via a Dart constant (`kDetailedComponentIds = {d4rt, basics}` in `site_content.dart`); the other components still appear in Overview/Areas/Components but carry no docs/API trees. For the editor to drive this, the scope must become content — coordinate with enterprise_flutter_web to move it into `site.yaml` (e.g. a `detailedComponents:` list), then model and expose it in the core config and the site editor. QA: editing the detailed-component list in `site.yaml` changes which components get docs/API in a preview build. (Cross-repo: depends on the website making the constant a content field first.)

8. Finalize the editable-copy field set and the copy-file enumeration. With the §7.4 copy-file model now stable and the new site-level copy files (`home.md`, `news.md`), sync `kDefaultEditableFields` to `[tagline, summary, enables]` (forge web todo 14) and ensure the content browser and filesystem explorer enumerate every current copy file — the per-entity files plus the site-level `home.md` and `news.md`. QA: the editable-field guard test asserts `[tagline, summary, enables]` and the copy enumeration covers the live `content/copy/` set including `home.md` and `news.md`.
