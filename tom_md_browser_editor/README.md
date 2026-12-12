# Tom MD Browser Editor

The MD Browser as a Flutter component, shared by Webwork, Tom Forge's quest
applications and the runtime remote-control application. It shows a
Markdown document — CommonMark with the GitHub extensions, mermaid diagrams
and math — and the review notation of the TomSpecs runtime, all rendered
natively: no webview, on desktop, the web, iOS and Android.

- **Markdown:** headings (a SOM document's id badges and levels past six
  included), lists and task lists, tables (SOM form tables compact),
  code, quotes, images, links.
- **Mermaid**, drawn in Dart: flowcharts, state diagrams, sequence diagrams
  and pie charts; another diagram type shows its source with a note.
- **Math** (`$…$`, `$$…$$`, ` ```math `) with `flutter_math_fork`.
- **The review notation** (SOM §11.9): question blocks with their options
  (the recommended one starred, the chosen one checked), the members'
  answers and the team answer; proposed answers; comment paragraphs;
  inline marks (insertions, deletions, substitutions, highlights, comments)
  with their attribution tokens; team-review chips named and coloured by the
  review team; conflict blocks of a merged round.
- **Navigation:** links to Markdown documents are followed, back and forward
  return to each document at the reading position; anchors, SOM section ids
  and record rows are link targets; plain-text section references and `.md`
  paths are links, as in the VS Code extension's MD Browser; other links go
  to the host. **Live mode** keeps the end of a growing file in view until
  the reader scrolls up.

```dart
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

final controller = MdBrowserController(
  path: '/docs/review.md',
  loader: (path) => fileSystem.readText(path),
  onLink: (link) => host.open(link), // URLs, files for editors, references
);
await controller.reload();

MdBrowserView(controller: controller);      // the document
MdBrowserToolbar(controller: controller);   // back, forward, live mode
```

## The navigation API

For an outline and a review-item list beside the document. The items are
computed by the host from the text through `tom_som_dart_runtime`; the
component names nothing of the host.

```dart
final annotations = mdBrowserAnnotations(controller.text); // the runtime's list
final targets = MdBrowserTarget.forAnnotations(annotations);

await controller.reveal(targets[3]);                 // scroll there, highlight
await controller.reveal(controller.document.headings[2].target);
controller.readingPosition.addListener(...);         // the heading in view
controller.changed.listen((document) => relist());   // the text changed
```

An item is addressed by the runtime's position of it (`MdBrowserTarget`): its
line in the text, and for an inline mark its index among the marks starting
on that line.

## Texts, authorization, debug mode

Texts come from Tom Core's text resources
(`lib/resources/tom_md_browser_editor_en.json`), read under the scope the
controller is constructed in; the interactive elements (back, forward,
live mode, a diagram's source button, the copy button of code) are declared
in `lib/resources/tom_md_browser_editor_auth.json`. Debug mode:
`kMdBrowserDebug` (`lib/src/md_browser_trail.dart`), prefix `[MB`.

## Equivalence with the MD Browser page

`tool/md_browser_page_summary.cjs` renders each fixture document of
`test/fixtures/md_browser/` with the VS Code extension's MD Browser page (its
own scripts in a JSDOM, after the host's heading rewrite) and writes what it
shows; `test/fixtures_page_equivalence_test.dart` holds the component's
rendering to it. The goldens in `test/goldens/` pin the look.

## Example

`example/`: the component with an outline and a review-item list driving
its navigation API (see its README).

## License

BSD-3-Clause — see [LICENSE](LICENSE).
