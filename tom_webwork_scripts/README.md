# tom_webwork_scripts

The D32 §4.1 **`WebworkScriptHost`**, implemented over the D4rt interpreter —
**the one package in the product that may name an interpreter** (arc §5 rule 4).
`tom_webwork_core` declares the port and depends on neither `tom_d4rt` nor
`dcli`; `tom_webwork_core/tool/package_seams.dart` fails the build, at source
level rather than at the pubspec, if that ever stops being true.

- **`WebworkD4rtScriptHost`** — runs one D33 `script` section against one
  document. Permissions resolve **once**, at the top of `run`, from the three
  D32 §4.3.2 layers; everything downstream reads the resolved set and nothing
  re-derives it, so the run and its `ScriptRunRecord` cannot disagree about
  what was permitted. The record is minted through
  `ScriptRunRecord.fromResolution`, which is the only constructor that takes a
  resolution.
- **`registerWebworkScriptBridges`** — furnishes the interpreter for one run:
  the D32 §2 DOM bridge corpus unconditionally, the `tom_d4rt_dcli` corpus **only**
  when the resolved permissions say `dcliBridges`. That gate is what makes
  `dcliBridges: false` a fact about a *program* rather than about a data
  structure: an unregistered library does not resolve, so
  `import 'package:tom_dcli/dcli.dart'` fails at load rather than at first use.
- **`WebworkScriptWorkerDelegate`** (`script_worker.dart`) — Webwork's part of
  the far side of D32 §6.2: the replica, the DOM and the command channel, inside
  `tom_d4rt_host`'s resident worker.
- **The D32 §7.6 audit line** — the host takes a `diagnostics:` sink (a core
  `TomDiagnostics`) defaulting to the **discard** sink rather than being
  nullable, so there is no null check at the log site and no build in which
  forgetting to bind diagnostics changes what a script does. D32 §7.6 calls the
  record an audit, and an audit written when the caller remembers to call the
  logger is a report — present on the path its author was thinking about and
  absent on the one that actually went wrong. So the host writes it itself, at
  `run`'s **single** result-construction point, which every ending funnels
  through: ok, failed, cancelled, timed out, unavailable. The level comes from
  the outcome; a narrowing document raises `documentWithheld` as a field but
  **not** the level (D32 again — it is a fact, not a complaint). The line
  carries the `sourceHash`, never the program, since a script is arbitrary text
  somebody pasted into a document and a log that quoted it would be a log that
  cannot be attached to a bug report.

A script's own failure is a **value**, never a throw (D32 §3.3 rule 4). `run`
throwing means the *host* failed, which is a different thing.

## Where W4 sits among the Webwork modules

This package is W4: the script DOM and the D35 agent document tools, and the
D4rt host that runs a script over them. W1 `tom_webwork_core` holds the
document model and the script host contract (`WebworkScriptHost`,
`ScriptPermissions`, `ScriptRunRecord`); W2 `tom_webwork_export` the reading
and export walks the DOM's text view and the agents' read tools go through; W5
`tom_webwork_documents` the section frame and the editors; W3
`tom_webwork_structure` the structural operations, which the DOM's
template instantiation and sheet row and column commands call.

The package has two halves, one entry point each, and the split is what lets
the shell name the DOM without linking an interpreter:

- **`tom_webwork_scripts.dart`** is interpreter-free: the DOM
  (`WebworkDom`, its commands, the typed content views, `webworkSpliceScript`,
  `WebworkScriptContext`) and the agent document tools (the closed registry,
  the invocation, the scope-bound proxy, the audit). `tom_webwork_ui` and
  `tom_webwork_ai` depend on it.
- **`d4rt.dart`** is the interpreter side: `WebworkD4rtScriptHost`, the worker
  delegate, the bridges and the D34 formula backend. Only the composition
  roots, the Webforge module and `tom_webwork_desktop` import it; the seam
  audit fails any other importer and any interpreter reached from the
  default entry point (S26).

## It is not a sandbox

D32 decides it, and it is load-bearing: a resolved `ScriptPermissions` is a
bridge-registration set plus two behavioural flags and a deadline. A script
under **any** resolved set still reaches `dart:io`: the interpreter refuses it by
default, so the host grants it to every interpreter it builds
(`webworkGrantScriptPermissions` — files, processes, sockets and `Platform`),
and `test/woneprpd150_dart_io_test.dart` asserts it under both profiles.
Withholding `dcliBridges` removes an ergonomic path, not a capability — nothing in this package, and no
message derived from it, may describe a preference as containing a script.

## Why the DOM is replicated rather than marshalled

D32 §6.2 describes the DOM as marshalled across the isolate boundary. Taken
literally that would mean a blocking call per DOM access, and it is not
implementable: `D4rt.execute` is **synchronous**, and Dart offers no
synchronous cross-isolate call. A script's `document.root` cannot await
anything.

So the boundary is crossed once in each direction instead of once per access:

- **Reads are local.** The worker rebuilds a `WebworkDocument` replica from a
  primitives snapshot (a live document is unsendable — it owns a broadcast
  `StreamController`) and the DOM reads it directly. A script therefore sees
  its own writes, which is the property that matters and the one a write-only
  channel would lose.
- **Writes are values.** Each becomes a `WebworkDomCommand`, applied to the
  replica *first* and then streamed to the owner, who applies it through the D2
  §2.3 mutation API. `SendPort` preserves order, so the owner replays the
  writes in the order the script made them — which is exactly what D2 §8.2
  promises about the change stream.

The owner's document therefore trails the worker's replica by the port's
latency. Nothing reads the owner's document during a run — the run *is* the
editor's operation — and a run that fails, times out or is cancelled rolls back
whatever had landed, newest-first, which is what D32 §3.3 requires either way.

**The password exclusion comes free at that boundary.** The snapshot is encoded
through `WebworkSectionCodec`, which withholds a password section's body (format
D1 §7.6), so no password content crosses into the interpreter's isolate at all.
D32 §5's exclusion holds by the shape of the snapshot rather than by a check the
worker could skip.

## What `analyze` is, and is not

A **syntactic** check. Resolving a Webwork script's types would mean resolving
`package:webwork/webwork.dart`, which exists only as a bridge registration —
there is no source for an analyzer to read. D33 §3 gives the *editor* a real
`AnalysisDriver` over a summary bundle; this is the cheap gate in front of a
run, not a second implementation of that.

Analyses are cached on `sourceHash`. That is the gate's cache; the D32 §6.1 AST
cache, which saves the interpreter's own parse, lives in the worker — see
below.

## The AST cache (D32 §6.1)

The cache is `tom_d4rt_host`'s `D4rtProgramCache`, kept by the resident worker:
a bounded LRU of parsed `D4rtProgram`s, so re-running an unmodified script — or
re-evaluating a lowered formula whose source has not changed — does not
re-parse. Measured on a 6.4 kB script the parse is about 2.2 ms of a 6.7–9 ms
run. What Webwork decides is the key and the bound:

- **Keyed by `ScriptSource.sourceHash`**, the same value the run record names,
  so an edit invalidates exactly the edited script.
- **Sized by the machine.** The capacity is the D3 §1.2 `scripting` settings
  group's `astCacheCapacity` (default 32), carried on every request; a smaller
  value evicts at once. A document's own `preferences.scripting` group may not
  carry the key: the cache is the machine's, not the document's.
- **Observable as a count.** `WebworkD4rtScriptHost.programParseCount` sums
  what the worker reports per run: three runs of one source report 1.

## The analysis stub (`script_api/`)

D33 §3's editor analyses a script against `script_api/`, a package named
`webwork` whose two libraries **declare** what the bridges provide, since there
is no source behind `package:webwork/webwork.dart`. It is generated, never
hand-written:

```bash
dart run tool/write_script_api.dart
```

The generator reads the same `BridgedClass` values and the same global tables
(`webworkScriptGlobals`, `webworkAgentGlobals`) that registration uses. The
suite fails when the committed stub differs from a fresh render, and it
analyses a real script against the stub (clean) and a misspelled one (not).
The bridges record names and not signatures, so every member is `dynamic` and
a method is a `dynamic` getter: the analyzer checks that a name exists, and the
run checks how it is called. After regenerating, rebuild the editor's summary
scope in both composition roots, as their `buildkit.yaml` says.

## The worker is resident

The worker isolate, its residency and the run queue are `tom_d4rt_host`'s
`D4rtHost` (its README has the measurements: about half of a run was d4rt
re-furnishing an interpreter it had already furnished). What Webwork supplies
is `WebworkScriptWorkerDelegate`, built inside the worker by
`webworkScriptWorkerDelegate`:

- **The interpreter key is the bridge set** — `(dcliBridges, agentsApi)`, so
  four interpreters at most. An `agent` run reaches an interpreter into which
  neither corpus was ever registered, so D32 §4.3.1 is a fact about a program; a key
  on one flag would hand a run the other corpus because an earlier run with the
  same key had registered it.
- **The DOM is supplied, not captured.** The bridges are registered once and
  read the current run's scope, which the delegate fills from each request's
  `WebworkScriptPayload` and empties when the run ends. A captured `WebworkDom`
  would have made every run after the first read the first run's document.
- **Writes and audit entries travel on the run's channel**
  (`WebworkScriptChannel.command`, `.audit`). The host applies each command in
  the run's zone, so it joins the run's undo group, and a command the document
  refuses fails the run and discards the worker, because the script is still
  running and nobody can describe its state.
- **The D32 §6.2 budget is recognised by name.** A script's overrun reaches the
  worker wrapped by d4rt; the delegate finds `WebworkDomBudgetException` in it
  and reports `kind: 'budget'`, the one D32 §6.2 failure a user can act on.

A timeout, a cancellation, a refused write and an isolate death discard the
worker; a script that merely *failed* keeps it.

## Where a run failed (D33 §5.4)

`WebworkScriptError.frames` has two producers, and the message is neither.

- **A parse failure** is answered by `analyze`, the syntactic gate already
  running in front of every run, which knows each parse error's exact offset.
  d4rt states its own as prose inside the message, so the worker forwards no
  position for a parse failure; the host asks the analyzer again when a run
  comes back `kind: 'parse'`, and the gate and the verdict cannot disagree.
- **A runtime failure** is answered by the interpreter. `D4rt.lastErrorTrace`
  lists the interpreted frames the error passed through, innermost first, each
  with the script function's name and the 1-based line and column of the
  statement it was running. The worker keeps the main program's frames (an
  imported library's lines are somebody else's file) and carries them over the
  port as `D4rtFrame`s, which the host maps to
  `WebworkScriptFrame(line, column, member)`. A `throw` three calls
  deep reports three frames. The UI controller maps a spliced line back to the
  section it was written in.

A failure whose producer stated nothing carries no frames — in `tom_d4rt`
1.224.0 that includes an undefined name, which reaches the host with an empty
trace — and the panel shows the message alone.

What this replaced was worse than nothing: the line had been scraped out of the
message with `RegExp(r'[Ll]ine[: ]\s*(\d+)')`, which found the right number for
a parse diagnostic and would equally have found one a user wrote into their own
error text.

The log takes a frame's line and column and **withholds its `member`** (a
function name is program text), and only the message's first line, because
`SourceCodeD4rtException` quotes the whole program in `Problematic code: [...]`
and D3 §7.1 logs locators, never contents.

## What a run prints (D33 §5.4)

`tom_d4rt_host` captures everything a run prints — `print` through the run's
zone, `dart:io`'s `stdout` and `stderr` through `IOOverrides` (the host grants
`dart:io`, and left alone those lines would go to a console nobody using the app
sees), and D32 §4.1's `stdout` and `stderr` sinks in the webwork library, which
call the same emitter — so both streams arrive in one order, and the
interleaving is a fact rather than a reconstruction. The transcript is
`tom_basics`' `TomOutputTranscript`, **bounded in the worker**, with the drop
count stated.

It is on the **result** and never on the record: `webworkLogScriptRun` writes
the record to the D3 §7 log, and §7.1 logs locators and never contents. A
caller receives lines live through `WebworkScriptRun.onOutput`, a sink passed
*in* rather than a `Stream` handed back — a stream obtained after `run()`
returns has already missed whatever the program printed first, and the first
line is the one a debugging session is usually about.

## The host is built by a composition root, and released by it

`WebworkD4rtScriptHost` holds a **resident worker isolate**. Nothing else in a
process knows about it, so the root that builds it releases it — `dispose()`,
and `isDisposed` records that it happened, because an isolate leak is invisible
to a test framework and "the root owns its teardown" would otherwise be a claim
resting on a reading of the source.

`dispose()` is on this class rather than on `WebworkScriptHost`: the port
describes what a caller asks of a host, and only this implementation holds an
isolate. A build that links no host at all gets
`WebworkUnavailableScriptHost`, whose `isAvailable` is false — and D32 §1.2
makes that the **S25 capability seam**, so every script-triggered affordance is
hidden rather than disabled. Scripting is present standalone and may be absent
embedded, with no code fork.

A run's undo group is labelled `Run "<headline>"` (D33 §5.6 — "labelled with the
script section's headline"), resolved from the document at run time rather than
taken as a field, because a headline is a *current* fact about a section. A
program with no section behind it — D34's lowered formulas, a host-synthesized
run — keeps a generic label rather than borrowing one it does not have. The run
id stays on the record, where a log can use it.

`WebworkScriptSource.sourceHash` is **derived, never supplied**: the SHA-256 of
the source, computed in core by the product's one hash (`tomSha256OfText`,
which also names a D21 asset). The shell, this host and an agent tool therefore
cannot name the same program two ways, and the D32 §6.1 cache key and the D32 §7.6
record's `sourceHash` are the same string by construction.

## The scripting DOM's typed content views

`WebworkDom` gives a script the structural handles — document, section, child
list, child slot. The D32 §2.4 **content views** give it the body: one per
section type, reached as `section.view`.

A view is a *typed projection of the same `content` map*, not a second model. It
parses through the type's registered codec and every write re-serializes through
that same codec and lands as one `updateContent` — the command the structural
DOM already has. No view adds a command kind, reaches a store, or touches a
section field, so seam S27 holds by construction rather than by review. The
inverse of any view operation is the previous body, which the mutation API
already computes, so a script's tenth todo tick reverses exactly like its first.

The dispatch is **total over `WebworkBodyKind.values`** and asserted on every
run, for the reason the D2 §5.2 search extractors and the D5 §7 print projections are:
a type absent from the table answers with *nothing*, which reads exactly like a
body that has nothing in it.

Three of the surfaces are deliberately narrower than D32 §2.4's table, and each
says why at its declaration:

- **`WebworkTextContentView` carries no `EditorState`.** D32 §2.5 specifies one;
  `appflowy_editor` is Flutter-only and a run executes in a plain-Dart worker
  isolate, so there is no arrangement in which a script holds a live editor.
  What it gets instead is the stored block list — `serialized`, `lines`, `text`
  and `blocks` for reading; `appendParagraph`, `insertBlock`, `setBlockText`,
  `removeBlock` and `embedSection` for writing. `setBlockText` is there because
  a block id is the D2 §4.1 annotation anchor: retexting a paragraph by
  removing and re-inserting it mints a new id and orphans every comment on it,
  silently.

  Reads go through **one walk of the body** — `WebworkRichTextCodec.project` —
  with two emitters over its IR: the reader's (`plainTextLines`, keeping `#`
  and `**`, which print and export render from) and the words'
  (`textLines`, which the D2 §5.2 index and a script read). There were three
  hand-written flatteners before this and they disagreed; the search one joined
  delta *runs* with a space, so the two runs of one sentence were indexed with a
  double space inside.
  `text` is the section's **own** words — an embed block has none, which is
  also how the index counts them. `expandedLines` / `expandedText` are the
  section as a reader sees it, embeds expanded in place, read through
  `webworkRenderText` (a fourth D5 §8 entry point, so the DOM never walks); a
  reference that cannot be expanded is a marker line naming it, not a gap,
  in the owner's words (`WebworkDomContext.text`): in a run, the root's texts,
  which the host hands the worker with every run (`WebworkScriptPayload.texts`).
- **`WebworkSheetContentView`'s row and column members are one command each.**
  `insertRow`/`deleteRow`/`insertColumn`/`deleteColumn` emit a single
  `restructureSheet` command, whose replay runs `webworkRestructureSheet` — the
  whole D7 §6 rewrite of the run's document — on the replica and on the owner
  alike. What a run cannot reach (sheets in other open documents, the
  annotation anchors) it reports in `WebworkScriptResult.sheetShifts`, for the
  owner to follow inside the same Undo.
- **`WebworkPasswordContentView` reports names, never values** — and inside a
  run reports none, because the snapshot withholds a password body entirely.
  Its `plainText` is the Title (D32 §2.4). The section handle's own `content`
  and `rawSection` withhold the body too, on every DOM, scoped or not, so a
  host-side DOM over a loaded document shows no more than a run does.
- **`WebworkTextContentView.insertBlock` takes only the closed D6 §2.2 set**
  (S20). A name outside `WebworkBlockType`, or a block D6 reserves for a later
  wave, is refused and the run fails.

The family is named `Webwork<Type>ContentView` because the short form is the
natural name for a *widget* and the content-type packages own that space.

## The scripting DOM's structural surface (D32 §2.1–§2.3)

**`WebworkDom` is the entry point.** `currentDocument` is the document the DOM
was built over; `documents`, `document(locator, {openIfNeeded})` and `parseRef`
reach past it. Everything past it is **lent by the DOM's owner** through a
`WebworkDomContext` — where the document is open, which others are, a route to
an open one (`documentAt`), an opener for one that is not (`open`), a save, the
resolved `allowSave`, and the words of the text references it hands a script
(`text`; without texts the reference unresolved, which still names what is
missing). A `WebworkDomException` that ends a run reaches the run's error as
its `userMessage` in those words, not as its developer message. Every member defaults to "this owner lends nothing",
and the refusals are deliberate rather than nulls: a document the owner lists
as open and lends no route to, or an `openIfNeeded` with no opener bound, is a
`WebworkDomException`, because null means "does not resolve" and nobody checked
that. A script run's context lends no other document at all (the owner is
across the isolate boundary and the DOM is synchronous), so a run reaches its
own document only.

**`save()` goes through the owner.** `WebworkDocumentHandle.save()` refuses
unless the context says `allowSave` *and* a save is bound, and otherwise calls
the owner's save with the document's locator. Inside a run that save is a
`WebworkDomCommandKind.save` command: not a mutation (its replay is a no-op, no
sink counts it against the budget), recorded by the owner's
`WebworkLocalDomSink.saveRequested`, and performed by the host **after** the
run has kept its writes. The scope-bound proxy's sink refuses it outright.

**A section handle is an address.** It holds the document, the section id and
the `path` (a `WebworkTreePath`) it was reached by, and resolves the section on
every access — so it is live, it caches nothing, and once the section is
deleted every accessor, read or write, throws `StateError`; an undo that
restores the section makes the handle good again. `parent`, `path` and
`effectiveCategories` belong to the handle, not the section: a section held by
two parents answers `effectiveCategories` per path, through
`WebworkCategoryResolver.effectiveForPath`. `section(uuid)`, `sections` and
`find` hand out handles on the **primary path** — the first one a depth-first,
pre-order walk from the root reaches, the choice D2 §5.1 makes. `contentAs<T>()`
is the typed view as `T`, or an `ArgumentError`.

**`find(match, {sort})` is in D8 §5.3 order.** No sort is source order — tree
order, orphans after by id. `sort` is a list of §5.3 keys applied in turn, with
unset last whatever the direction and ties by UUID ascending; `due` and
`priority` are item facets and are unset on a section, exactly as on a board's
section cards. The sorter is the S6 `TomPropertySorter`, not a second one.

**A category list is validated where every write passes**
(`webworkApplyDomCommand`): `setCategories` and `createSection` refuse an entry
whose name breaks D2 §3.2 (`webworkValidateCategoryEntry`), on the worker's
replica at the script's call and again on the owner.

**A failed run leaves the document as it found it, `dirty` included.**
`WebworkDocument.runGroupAsync` counts the writes its own context made; when
the rollback finds that every write the document saw while the group was open
was the group's, it restores `dirty` and `unsavedSectionIds`, so a failed or
cancelled run on a clean document is clean again and serializes byte-identically.
When something else wrote meanwhile the flag stays as the rollback set it.

**`WebworkScriptContext`** is D32 §4.2's `ScriptContext`: the run's DOM, the
invoking section, the sheet a sheet-scoped run is bound to (`currentSheet`),
the arguments, the profile and the resolved permissions. The worker builds it
per run; the interpreter binds `document`, `dom`, `section`, `currentSheet` and
`args` to it.

## The D35 agent tool registry

`lib/src/agents/` holds the D35 §3 surface: the error set, the argument schema,
a tool, the **closed registry of ten** (four read, six write), and the context a
call runs against. It is here and not in `tom_webwork_ai` because none of it is
a network surface — it is logic over D2 and D32 (D35 §1.3, seam S26).

Three properties carry the design.

**One registry, several presentations.** A presentation renders the registry; it
never extends it (D35 §7.1). Two exist: the script-facing bridge corpus
`tom_webwork_scripts` registers under `agentsApi`, and the agent-facing one D35 §7
describes. Both call the same `AgentTool<WebworkAgentToolContext>` objects with the same
`WebworkAgentToolContext` shape, which is what makes "not two definitions"
structural. The registry is **closed by type**: `AgentToolRegistry<WebworkAgentToolContext>` has
no public constructor, so the only values are `webworkAgentTools` and the
subsets `where` filters out of it, and a presentation cannot be handed a tool
the closed set does not hold.

**The recursion guard is derived, not listed.** D35 §2 forbids a script from
reaching the execution half of the surface, because a script that could call
`webwork_run_script` would make the agent → script → agent call graph unbounded.
That is expressed once, as `needsExecution` on a tool, and consumed once,
as `webworkScriptAgentTools` — the registry filtered by it. An eleventh tool
that runs a program is excluded from scripts by the declaration D35 §5 already
requires it to carry, and seam **D35-2** fails the build if a presentation
reaches for the unfiltered set instead. Authoring stays offered: creating a
`script` section is not running one, which is D35 §3.4's whole point.

**A tool is not a second write path.** Every write goes through the DOM (seam
S8). In a worker isolate that is not a preference — the model there is a
replica, and a write that bypassed the sink would change it and never reach the
document the user is editing. The raw document is held privately and surfaces
only as the two *read* walks the read tools reuse rather than reimplement: the
D2 §5 index and the D2 §6 table of contents (seams S9, S10). The index is
rebuilt per query, because a call may follow a write the same run made and an
index built once would answer about the document as it was when the run started.

**Every tool reads and writes through the D35 §4 scope-bound proxy**
(`WebworkScopedDom`, seam S31), and `WebworkAgentDocument.dom` is typed as it,
so an ordinary handle cannot be passed by mistake. A password section is
structurally absent from it — not enumerated, not addressable (answered exactly
as an unknown id), never found, not counted, not in the table of contents — and
a parent's child slot holding one is `isOpaque`: it keeps its index, because
child-slot operations are index-based, and carries nothing else. The proxy asks
the one S9 predicate and holds no type test of its own. Its writes go through
`WebworkScopedDomSink`, which refuses a command naming an absent section as an
unknown id and one whose effect reaches an absent section — deleting, moving or
unlinking a subtree that holds one — as a `WebworkDomVisibilityException`, which
a tool reports as `E_SUBTREE_NOT_FULLY_VISIBLE` and which never says why. The
user's own handle (`WebworkDom`) is untouched.

**Every call carries a D35 §5.1 invocation record** (`AgentInvocation`),
which the context takes as a required argument and reads its two grants from —
the D31 §2.1 `scope` and `allowScriptExecution` — so neither can be set any
other way. The record is immutable, and its `origin` is a closed enum whose one
value is `local-agent`. The scope is a `AgentScope {allowedIds?,
allowedTypes, allowWrite}`, immutable, with `password` inexpressible in it;
unless the minting action passes one, it is `agentTools.defaultScope`'s write
and type grants with any id (`webworkDefaultScopeOf`).

**One guard, five gates, one order** (D31 §2.2). `agentGuard(scope, target,
write:)` answers the gate that refuses a target, or null: **1** structural
password exclusion — asked of the proxy's own predicate, before any grant, so a
password section is refused under every scope, one naming its id included; **2**
the write gate; **3** the type gate; **4** the id gate; otherwise allow. Every
target every tool names passes it through `WebworkAgentToolContext.admit`, reads
and writes alike, and whether a target is written is the tool's `isWrite`
declaration, carried with the call — so a write is no longer refused as
read-only before anyone has asked whether its target is a password section. A
section being created is a target too (gate 4 admits it through its parent); a
move guards the section and both child lists. Gate 1 answers `E_NOT_FOUND`
exactly as an unknown id does, gate 2 `E_READ_ONLY`, gates 3 and 4
`E_OUT_OF_SCOPE` with a message naming the gate and never the type. The reads
that enumerate — `webwork_find_sections`, `webwork_get_toc` — leave out what
the guard refuses (`shows`). A script run reaches the whole proxy, so
`webwork_run_script` and a create with `run: true` are admitted only under a
scope that covers every type and any id, refused at gate 3 or 4 otherwise,
before consent is asked. The audit entry's `gate` names the refusing gate (1–4)
beside the reason (`password-excluded`, `read-only`, `type-out-of-scope`,
`id-out-of-scope`).

**Each write call is one D2 group** (D35 §3.1 step 4): `WebworkAgentDocument.runCallGroup`
wraps the call's writes, so a call is one Undo outside a run and one step of
the run's group inside one, and a call whose step fails rolls back what it had
written. `E_TRANSACTION_FAILED` names that step — one past the mutations the
call applied, on the handle's meter — in the message and as `step`. A document
over a replica (`replica: true`, a script's agents corpus in the worker) opens
no group: its writes are forwarded as they are made, and the run's group on
the owner is what rolls them back. `AgentInvocation.mint` cannot grant script execution;
`withScriptExecution` grants it only when handed the D35 §5.4 residual-risk
statement verbatim, as proof it was shown. That statement is written once, as
`webworkAgentResidualRiskStatement`, and the framing audit fails if it is
softened or removed. The invocation also carries the D35 §10 run budgets, which
come from the `agentTools` settings group (`WebworkAgentToolSettings`). That
group refuses a fragment claiming `allowScriptExecution`, because consent is
never a setting. Nor is it anything else that arrives:
`test/woneqr58_consent_test.dart` (arc section 6.7) feeds the record every settings layer
carrying the flag at any depth (each refuses it), every accepted settings value
(each mints without it), credentials as the D35 §5.4 proof (refused), and every
remote origin spelling (refused), and checks that neither factory takes a
credential, an origin or the flag; the D35-5.2 seam holds the call sites. The group also carries the agent surface's master switch,
`agentTools.enabled` (default on), and its default scope,
`agentTools.defaultScope` (`WebworkAgentDefaultScope`: `allowWrite`, and
`allowedTypes` — null for every type, otherwise a list of format types in the
format's order, `password` refused by the decoder).
`webworkAiSwitchFor(agentTools: …)` conjoins the switch to the D13 §4 rule 2 AND
(`WebworkAiSwitch.offByAgentTools`). `WebworkHostedAgentToolContext` is the
context over a real `WebworkScriptHost`: its `webwork_run_script` runs the
section under `ScriptProfile.agent` with those budgets, so exceeding either
rolls the run back. A failed run is `E_SCRIPT_FAILED` naming its 1-based step —
one past the mutations it applied — in the message and as `step` on the
refusal. `webwork_create_script_section` with `run: true` runs the create and
the run as one D2 group: one undo entry, or nothing left if the run fails.

**Every call is recorded in the D35 §6 audit trail** (`AgentAuditLog`, which
every context requires). The entry is D31 §4's shape (`AgentAuditEntry`), and
it is made inside `AgentTool<WebworkAgentToolContext>.call` around validation, the gates and the
body. The body is private to the tool, so no presentation can run a tool
without recording it. `AgentToolRegistry<WebworkAgentToolContext>.invoke` records a call naming a
tool that does not exist as well. The entry's `entry` field is stamped by the
presentation (`agentAuditEntering`): a native call records `agent`, and
`AgentInProcessMcpServer` stamps `mcp` on its own calls whatever context the
binding was built with.

Writes are seen where every DOM write happens, `webworkApplyDomCommand`, through
an observer the recording installs as a zone value for the length of its call.
So each D2 operation is one entry. An agent's script run is framed as the run,
its mutations and a terminal entry, and a run that rolled back keeps its entries
as `rolled-back`. A denial records the true reason — `password-excluded` behind
an `E_NOT_FOUND` — through an audit-only field of the exception that the
caller's refusal never renders. An entry holds operations, ids, digests and
sizes, and has no field that could hold content.

`AgentFileAuditLog` persists the trail on the device: one file per batch
under the UTC day it was written, never rewritten, with whole days deleted
after `agentTools.auditRetentionDays` (default 90).

**The agent-facing presentations (D35 §7)** are generated from the same
registry, so no presentation holds a tool list of its own:

- `AgentToolBinding` is the per-request `{invocation, registry}` a
  tool-capable provider receives on `LlmRequest.toolBinding`. It renders
  native declarations (`{name, description, input_schema}`) and dispatches the
  model's calls back through `AgentToolRegistry<WebworkAgentToolContext>.invoke`. A refusal is
  answered to the model rather than thrown, each call is a numbered step, and a
  call after a failed one is refused rather than performed.
- `AgentInProcessMcpServer` is the MCP presentation. It is a JSON-RPC handler
  called directly (`initialize`, `ping`, `tools/list`, `tools/call`) and binds
  nothing.
- `AgentRun.execute` is the D35 §7.4 multi-call run, a proposal under
  `AgentPreviewThenApply` (below). The model runs inside one D2 group per
  offered document (`runAtomically`), so a failed call or an unreachable model
  rolls everything back and names the 1-based step. A successful run is
  previewed in place while the groups are open, and keeping it leaves one undo
  entry per document written; the audit is staged and committed once the run's
  fate is known.
- `AgentRun.dryRun` performs planned steps on clones. A run's preview
  carries the same dry run of its own calls (`AgentRunOutcome.dryRun`),
  replayed from clones taken before the first call, with every id the run
  minted followed to the id its replay minted — so the preview can say which
  calls the guard would refuse, and which depended on a script step a dry run
  does not perform.

**Preview-then-apply is one mechanism** (D13 §7, seam S16).
`AgentPreviewThenApply.run` takes a proposal through propose → refuse →
confirm → apply inside a `AgentAtomicScope` — one D2 group per document it may
write (`webworkAtomicOver`, or the agent context's `runAtomically`). A proposal
that writes while it is made (an agent run) writes into those groups; one that
is text until accepted (a D13 §5 completion) writes in `apply`, inside the same
groups. Rejecting, a refusal and any failure are the groups' newest-first
rollback with nothing recorded; acceptance is one undo entry per document. The
outcome (`AgentProposalOutcome`: accepted, rejected or failed, with the
proposal, the refusal or the error) is returned, never thrown. The shell's D13 §5
actions and `AgentRun` both go through it; neither keeps a second one.

A document whose effective AI state is off (D13 §4 rule 2) is decided by the
context's `withholding` resolver — the same `WebworkWithholdingResolver` the
shell assembles prompts through, asked per call by locator. Such a document is
not listed by `webwork_list_documents` and not searched by
`webwork_find_sections` without a `scope`; a call that names it, a `scope`
included, is `E_AI_DISABLED`. A script run's result is bounded to the
provider's budget (`webworkBoundScriptResult`). The context leaves `resolve`
overridable, because the D31 §2 scope gates are per-document verdicts and that
is the one place a document is named.

## Entry points

| Library | Pulls in | For |
| --- | --- | --- |
| `package:tom_webwork_scripts/tom_webwork_scripts.dart` | W1, W2 and the agent tool framework; no interpreter | the DOM and the agent document tools |
| `package:tom_webwork_scripts/d4rt.dart` | `tom_d4rt`, `tom_d4rt_host`, the dcli corpus | the script host, its worker and bridges, the D4rt formula backend; for the composition roots only |

## Example

```dart
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_scripts/d4rt.dart';

Future<void> main(List<String> args) async {
  final WebworkDocument document = openTheDocument();
  const program = '''
import 'package:webwork/webwork.dart';

int main() {
  var tagged = 0;
  for (var slot in document.root.children.toList()) {
    // Null when the slot points into another document, which a run scoped to
    // one document cannot reach.
    var section = slot.target;
    if (section != null) {
      section.setCategories(['reviewed']);
      tagged = tagged + 1;
    }
  }
  return tagged;
}
''';

  // Whoever builds the host releases it. It keeps a worker isolate resident
  // between runs, and a process does not exit while one is alive.
  final host = WebworkD4rtScriptHost();
  try {
    final result = await host.run(WebworkScriptRun(
      document: document,
      source: WebworkScriptSource(source: program),
    ));

    if (!result.ok) {
      print('${result.status.name}: ${result.error!.message}');
    }
    print(result.record.toDiagnostics());
  } finally {
    await host.dispose();
  }
}
```

The compiled form of this section is
[`example/readme_example.dart`](example/readme_example.dart): every fence above
appears there verbatim, so a snippet that drifts from the API fails a test
rather than a reader.

## The script-facing surface

A script imports `package:webwork/webwork.dart` — the *product's* name, not
this Dart package's, because D33 sources are stored in documents and read by
people, so the import line is part of the user-facing surface. It provides a
global `document`, the structural classes — `Dom`, `Document`,
`DocumentMetadata`, `Section`, `SectionPath`, `ChildList`, `ChildSlot`, `Ref` —
and the D32 §2.4 **typed content views**, reached as `section.view` (or
`section.contentAs<SheetView>()`):

```dart
var tasks = document.require('<uuid>').view;   // TodoView
tasks.complete('item-id');

var numbers = document.require('<uuid>').view; // SheetView
numbers.setValue('A1', 7);
numbers.cell('B1').value;                      // the COMPUTED value

var prose = document.require('<uuid>').view;   // TextView
prose.appendParagraph('Added by a script.');
prose.setBlockText(1, 'Rewritten.');           // keeps the block's anchor id
prose.text;                                    // this section's own words
prose.expandedText;                            // as a reader sees it, embeds in place
```

One view per section type — `TextView`, `SheetView`, `TodoView`, `KanbanView`,
`CalendarView`, `PasswordView`, `ScriptView`, `DatasetView`, and a bodyless one
for `container`. Every write goes through the same sink the structural handles
use, so a view adds no second write path and the whole run stays one undo
group. Nearly every write is one `updateContent`; the exception is
`SheetView`'s `insertRow` / `deleteRow` / `insertColumn` / `deleteColumn`,
each **one** `restructureSheet` command whose replay performs the whole D7 §6
rewrite on the worker's replica and on the document alike. What a run cannot
reach — sheets in other open documents, the folder's annotation anchors — it
reports in `WebworkScriptResult.sheetShifts`, and the shell follows those into
the same Undo.

The **`formula` namespace** is the D34 §5.2 surface over the same function
objects the grid evaluates with: the 24 catalog functions under the rename
table, the single-range aliases, the operators, the literal constructors and
`formula.sheet(ref)`, which reads a spreadsheet section by 0-based index,
resolving the reference from the run's document through the run's resolver —
a locator is relative to the run's document, so `'main.webwork#<uuid>'` names
the run's own; a reference into another open document is `#REF!` throughout,
because the owner lends no other document to a run (D32 §2.1). Results reach a
script as plain Dart — a number, a
string, a bool, null for a blank, a list for a range — so they can be used in
ordinary expressions; an error stays a `FormulaError` the script can hold, read
`token` from and pass back, because flattened to text it would stop
propagating:

```dart
var total = formula.rangeSum(numbers.range(0, 0, 2, 0)) + 1;
var other = formula.sheet('#<uuid>');
var broken = formula.add(formula.error('#REF!'), 1);   // still #REF!
```

The bridged names are the spec's (`TodoView`), not the Dart class's
(`WebworkTodoContentView`): a script author is writing against D32 §2.4, and the
longer Dart name exists only to stay clear of the content-type packages' widget
names.

The corpus is hand-written rather than generated because it is small, closed,
and deliberately **not** a mirror of the Dart API — `Section.type` is a string
here, matching the D1 §3.1 `type:` key the document itself uses, and the D32 §2.4
typed content views are not in it at all.

## The rest of the D32 §2 surface

`package:webwork/webwork.dart` also provides the D32 §2.1 entry point and the
rest of §4.2's `ScriptContext` as globals:

```dart
dom.documents;                        // every open document's locator
dom.currentDocument.locator;          // where this one is open
dom.parseRef('../guide.webwork#<uuid>').sectionId;
section;                              // the invoking script section, or null
currentSheet;                         // a sheet-scoped run's sheet, or null
args;                                 // the run's arguments, as main() gets them

document.find({'type': 'text'}, sort: ['headline', 'created']);
document.metadata.lifecycleState;     // 'open·clean' | 'open·dirty'
document.deleteSection('<uuid>');
document.save();                      // the owner's save, after the run

var shared = document.section('<uuid>');
shared.path.depth;  shared.parent;  shared.effectiveCategories;
shared.contentAs<SheetView>();        // or an ArgumentError
```

- **A run reaches its own document only.** `dom.documents` lists what the shell
  has open, and `dom.document(other)` refuses rather than answering null: the
  owner holds those documents on the other side of the isolate boundary, and a
  DOM call cannot wait for it. `openIfNeeded` refuses for the same reason — no
  opener is bound inside a run.
- **`document.save()` is the owner's.** It is refused unless the resolved
  permissions say `allowSave` — a `full` run may, an `agent` run may not — and
  the caller bound a save to the run (`WebworkScriptRun.save`; the shell binds
  the lifecycle's, the D3 path its Save button takes). In the worker it is a
  command; the host performs it once the run has kept its writes, so a run that
  fails never saves, and the outcome is on the result
  (`WebworkScriptResult.saved`, or `saveFailure` when storage refused — the
  run's writes are kept either way).
- **A handle to a deleted section throws on read as well as on write**, and the
  run fails with the script's position, as D32 §6.4 says.
- **A password section's `content` is empty** on every handle, and its view's
  `plainText` is the Title.
- **`insertBlock` takes the closed D6 §2.2 set, and `setCategories` the D2 §3.2
  names.** Anything else fails the run.

## The D4rt formula backend (D34 §4.3)

`D4rtFormulaBackend` evaluates a formula by interpreting its **lowered** Dart
expression, behind `tom_formula`'s `FormulaEvaluationBackend` port. It is here because
only this package may name an interpreter (S29). Each evaluation runs in an
interpreter furnished with exactly two bridges under
`package:webwork/formula.dart` — `formula`, built from `tom_formula`'s
name tables and
holding no catalog function of its own, and `currentSheet` — and granted no
permission. It never shares the script host's interpreter, which carries the
DOM and `dart:io`. A D7 §2.3 reference into another sheet evaluates that
sheet's formula from inside a bridge call, so there is one interpreter per
nesting depth; values stay in the sealed `FormulaValue` hierarchy throughout.

It is **not the default** and is not offered as one. The D34 §4.4 differential
suite (`test/woneqr15_differential_suite_test.dart`) runs every row of
`tom_formula`'s conformance corpus (`FormulaCorpus`, from
`package:tom_formula/testing.dart` — seven classes, one row per case)
through both backends and requires structurally equal results; a catalog
addition adds rows, not code. `tool/formula_backend_benchmark.dart` is the D34 §4.5
promotion gate (G1–G5, `runFormulaPromotionGate`) with the native backend
measured in the same run. On the
development MacBook Pro it reports G1 and G4 failing — a cold load of 10 000
formula cells takes about 1.9 s against native's 0.19 s, about ten times slower
— and G2, G3 and G5 passing, so native stays the default. The desktop root
selects the backend from the `formulaBackend` device setting at start-up.

## What an agent-initiated run can see (D35 §4)

An agent-initiated run (`ScriptProfile.agent`) gets the **scope-bound proxy**
as its `document`: a password section is not there at all, and its slot in a
parent reads `isOpaque`, keeping its index. The owner applies such a run's
writes through the proxy's sink again, against the real document, rather than
trusting what the worker's replica accepted. A user-initiated run's `document`
is the whole document (D35 §4.7). Every **agent tool call** receives the proxy
whatever the profile, so a user's script calling `agents.invoke` meets the same
absence an agent does.

## Audit entries of a script's agent tool calls (D35 §6.3)

A user's script that calls `agents.invoke` records each call in a log inside the
worker. Each batch goes back to the owner as a port message as the call ends, so
a run the owner abandons still reports the calls it completed. They arrive on
`WebworkScriptResult.agentAudit`, marked rolled back when the run did not
survive; the caller appends them to its own log. An agent-initiated run needs
none of this, because its writes are replayed inside the calling tool's zone and
observed there.

## Budgets a tool-driven run is held to (D35 §10)

`WebworkScriptRun` may carry its own `stepBudget` and `timeBudget`, which a
tool-driven run takes from its D35 invocation. The host applies the **tighter**
of each and its own ceiling — the mutation budget and the resolved permission
timeout — so an agent's run can be held tighter than a user's, never looser. A
run that exceeds either is abandoned and rolled back like any failed run.

## The agents corpus, and the guard it is

`package:webwork/agents.dart` is a **second** library, registered only when the
resolved permissions say `agentsApi` — exactly as the dcli corpus is gated on
`dcliBridges`. It provides a global `agents`, which renders the D35 §3 tool
registry:

```dart
import 'package:webwork/agents.dart';

var hits = agents.invoke('webwork_find_sections', {'query': 'quick fox'});
var toc  = agents.invoke('webwork_get_toc', {});
agents.invoke('webwork_update_section', {'sectionId': id, 'headline': 'New'});
```

Two classes, not one method per tool: the registry *is* the surface, and a
bridge with ten members would be a second enumeration of it. Refusals arrive as
an `AgentToolError` carrying the D35 §3.6 `code`, so a script reacts to
`E_NOT_FOUND` rather than matching prose.

**Withholding it removes no capability.** A `full` script reaches the same
document through `document`, and reaches nothing through `agents` it could not
reach otherwise. What the corpus adds is the half of the surface that is not a
DOM walk — the D2 §5 index, the D2 §6 table of contents, the cross-document
list — in the same words an agent uses. The `agent` profile withholds it
**solely** as the agent → script → agent recursion guard (D32 §4.3.1),
and that is the only thing the missing registration is claimed to
achieve.

**A script cannot start another script**, and that is structural twice over.
`webwork_run_script` is not in this presentation at all — `webworkScriptAgentTools`
is the registry filtered by `needsExecution`, and seam **D35-2** fails the
build if this package reaches for the unfiltered set — so calling it is
`E_INVALID_ARGUMENT: No tool named …`, indistinguishable from a typo, as D35 §3.6
requires. And the tool context grants no execution consent, so
`webwork_create_script_section` with `run: true` is refused before the section
is created. Authoring *is* offered, because D35 §3.4's point is that an
agent-written script is a reviewable artefact before it is a running program.

License: BSD-3-Clause (see `LICENSE`). The dependency arrow
is Webwork → Forge, never the reverse.

Status: 0.1.0 — green under `dart test`, which needs no network, no credential
and no editor.

Measurements in this file are medians over eight runs, alternating arms in one
process so that JIT warm-up cannot fall entirely on one of them.

The dcli-gate tests run against the real `tom_d4rt_dcli` corpus rather than a
stub, because a gate observed through a stub is a gate nobody tested.

The agents-gate tests are the dcli-gate tests' shape for the second flag,
deliberately — so the two gates are demonstrably one mechanism rather than two
that resemble each other.
