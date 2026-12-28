# tom_forge_office_zetaoffice

Forge's ZetaOffice office adapter: ZetaOffice — LibreOffice compiled to
WebAssembly — in a webview (`tom_office_zetaoffice`'s `TomZetaOfficeView`)
as a Forge editor over the kit, without the shell (R9). One kit module,
`ForgeZetaOfficeModule`, offers `ForgeZetaOfficeEditor` under *Open With*:

| Choice id | Editor | What it is |
| --- | --- | --- |
| `office.zetaoffice` | `ForgeZetaOfficeEditor` | ZetaOffice in a webview, the comparison route |

for `.docx .odt .doc .rtf .xlsx .ods .xls .csv .pptx .odp .ppt` of the
application's file system (any case; `ForgeZetaOfficeKind` picks the tab icon). In Forge the
LibreOfficeKit adapter (`tom_forge_office_lok`) is the default office editor
and ZetaOffice is offered beside it; this module opens an office file itself
(`openUri`) only when the file-type default names `office.zetaoffice` — or,
with `opensByDefault: true`, when no default is set (an application whose only
office route is ZetaOffice). `.csv` stays text either way.

The two adapters are separate packages (R6): an application that takes only
the LibreOfficeKit adapter resolves no webview. Neither depends on the other;
the application wires this module into the LibreOfficeKit module as its
alternative route (`ForgeOfficeAlternativeRoute` from `tom_forge_office_lok`)
with `open`, `editors`, `available`, `checkAvailable`, the label
`openLabel` (*Open with ZetaOffice*) and its grade `openGrade`, both read
under this module's scope when the panel draws the button, so the
missing-LibreOffice panel offers ZetaOffice and a ZetaOffice tab already
open on a file is shown. Usage: `tom_forge_office_lok`'s README.

The module's texts are in `lib/resources/tom_forge_office_zetaoffice_en.json`
and its protectable elements in `lib/resources/tom_forge_office_zetaoffice_auth.json`;
an application mounts both under `tom_forge_office_zetaoffice` and constructs
the module there.

License: BSD-3-Clause. Not published (`publish_to: none`). On a desktop: a
webview (the workspace's `flutter_inappwebview` fork, WKWebView on macOS) and
a local content server. ZetaOffice's files are downloaded at run time after
the user confirms and kept in `~/Library/Caches/tom_office_editor/zetaoffice/`
(see `tom_office_zetaoffice`'s `THIRD_PARTY.md`). In a browser
(`tom_office_zetaoffice`'s web route, `web.dart`): ZetaOffice in an iframe of
the page, loaded by the browser from allotropia's CDN after the user agrees,
the host page from the application's assets, the document and its saves as
blob URLs, and `fileDownload` (the browser's download) as the fallback when
ZetaOffice fails in use; the page must be cross-origin isolated. The
platform's defaults are `forge_zetaoffice_platform.dart` and, in a browser,
`forge_zetaoffice_platform_web.dart` (Webwork's browser root registers the
module, webwork 07_woneb16).

## How it fits the application

- **Host.** `ForgeZetaOfficeHost` implements `TomOfficeEditorHost` (the office
  editor's host interface, which the ZetaOffice route runs on): the file's
  path and `TomBinaryFiles` (`TomBinaryFileAccess` on local files, the file
  system's for any other: the editor gets the storage hook,
  `tom_file_session`'s `TomDocumentStorage`, from the module's `storageOf`,
  default `tomDocumentStorageOf`, asked for the file system
  `forgeFileSystemFor` names: the application's, else one a module
  contributes), the kit's
  notifications for notices, `openExternal` for links. ZetaOffice starts no
  LibreOffice helper (`helper` refuses) and inserts images in its own
  interface (`pickImage` answers null).
- **Save, undo, redo, dirty.** `getContent()` is null and the editor lists
  the save action: an explicit save runs `store()` and the bytes are posted
  back (a failed save leaves the document dirty); an automatic save leaves
  it alone. Undo and redo go to the controller; `isActionEnabled` follows
  ZetaOffice's undo manager; `isDirty` is ZetaOffice's modified flag.
- **Read-only by authorization.** While `authorizationReadOnly` is true (the
  user's authorization grades the editor `read`) the editor hands it to
  `TomZetaOfficeController.setReadOnly`: the document is loaded read-only in
  ZetaOffice (LibreOffice refuses every edit and greys out its editing
  commands, without *Edit Document*, Replace, macros or its own save), and
  switched back when the grade ends. A document with unsaved changes keeps
  them and saves them then. Save, undo and redo are refused and disabled
  (the host greys them out under the not-permitted tooltip),
  `capabilities.isReadOnly` is true and the title extension reads
  `ZetaOffice, read-only`. Copying, finding, scrolling and zooming keep
  working.
- **One tab at a time.** ZetaOffice runs in one tab at a time (a second tab
  says so); a closed editor closes its page and content site and frees the
  slot.
- **Views.** A webview page cannot be shown twice: the split copy says
  *This view cannot be split* with a button that shows the document.
- **Outside changes.** `replaceContent` answers false, so the application
  closes and reopens the editor. When the window regains focus
  (`windowFocus`, else the application's lifecycle: resumed), every editor
  checks its file (`checkExternal`).
- **Available.** `available` says whether ZetaOffice can open without an
  installed LibreOffice: its files are cached, or the CDN answers within ten
  seconds (`checkAvailable`; false until checked).

## Undo conformance

The editor runs Forge's undo conformance harness
(`test/undo_conformance_test.dart`, the subject in the test-support package
`tom_forge_office_zetaoffice_testing`) against a scripted ZetaOffice page
(`ScriptedZetaOfficePage`: ZetaOffice's history and modified flag). The fake
checks the routing, not the engine itself. Skips, with their reasons (full
conformance is decided after the comparison, `officeproto31h`):

| Check | `ForgeZetaOfficeEditor` |
| --- | --- |
| `dirtyFollowsSavedState` | **runs** |
| `caretAfterUndoAndRedo` | skipped: the caret is ZetaOffice's, inside the webview |
| `typingUndoneWithinPause` | skipped: ZetaOffice groups typing itself |
| `noRedoAfterTyping` | **runs** |
| `splitCopiesShareHistory` | skipped: a webview page cannot be shown twice |
| `replaceContentClearsHistory` | skipped: `replaceContent` answers false; the reopen is tested by `FZO-REOPEN-1` |

## Debug mode

`kForgeZetaOfficeDebug` in `lib/src/forge_zetaoffice_trail.dart`, prefix
`[FZO]`, off by default and switchable at run time: activation, `openUri`
taken, the choice opened or reused, save (with its outcome), undo, redo,
`checkExternal` on focus, links opened, ZetaOffice not available offline, the
editor closed. Errors in the module's callbacks are reported through
`FlutterError.reportError` with the flag off too. The view's own trail is
`tom_office_zetaoffice`'s `kZetaOfficeDebug` (`[ZO]`).

## Tests

```sh
testkit :test
```

`test/zetaoffice_module_test.dart` (the module in a panel shell over a memory
file system, scripted pages: the choice, the file-type default, save and
undo routing, the split copy, reopening, availability),
`test/read_only_test.dart` (the editor while `authorizationReadOnly` is set:
loaded read-only, save refused, editable again; unsaved changes kept),
`test/office_routes_together_test.dart` (both adapters in one shell as Forge
wires them: Open With offers both, LibreOfficeKit first and the default; a
default naming ZetaOffice; the missing-LibreOffice panel opening ZetaOffice,
and not offline; it takes `tom_forge_office_lok_testing` as test support) and
`test/undo_conformance_test.dart`.

## The routes' evaluation

The office routes' evaluation harness (a macOS Flutter app that drove
`tom_office_editor` and `tom_office_zetaoffice` the same way and compared
them) is archived with the finished office/PDF prototype in the private
repository `tom_archived`, folder `code/261227_05g_wst1-evaluation-harnesses`;
its results are in the prototype's `evaluation/` folder in the tom_forge
quest.
