/// 06_woneb7: the Problems model and a document's own findings (D4 §2.11).
///
/// - P1: the model is set per owner and source, replaced when the check runs
///   again, quiet when nothing changed, cleared with its owner; the badge
///   counts errors and warnings;
/// - P2: an unreadable part is an error at its section and line;
/// - P3: a reference to a missing section is an error, one into a closed
///   document none; a reference cycle is a warning on the slot that closes
///   it;
/// - P4: a cell evaluating to an error is a finding at its cell, gone once
///   the cell is mended;
/// - P5: a dependency on an item that is not there is a warning, a
///   dependency cycle an info.
library;

import 'dart:convert';

import 'package:test/test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const locator = 'books/one.webwork';
const idRoot = '00000000-0000-4000-8000-00000b700001';
const idA = '00000000-0000-4000-8000-00000b700002';
const idB = '00000000-0000-4000-8000-00000b700003';
const idSheet = '00000000-0000-4000-8000-00000b700004';
const idList = '00000000-0000-4000-8000-00000b700005';
const idGone = '00000000-0000-4000-8000-00000b7000ff';

WebworkSection container(String id, String headline, List<WebworkRef> refs) =>
    WebworkSection(
      id: id,
      headline: headline,
      type: WebworkBodyKind.container,
      children: [for (final ref in refs) WebworkChild(ref: ref)],
    );

WebworkProblem problem(String owner, WebworkProblemSeverity severity) =>
    WebworkProblem(
      source: WebworkProblemSource.sync,
      severity: severity,
      message: const ForgeText.literal('x'),
      anchor: WebworkProblemAnchor(documentLocator: owner),
    );

void main() {
  test('P1: set, replace, no-op, clear; the badge', () {
    final problems = WebworkProblems();
    addTearDown(problems.dispose);
    var told = 0;
    problems.changes.listen((_) => told++);

    problems.set('a', WebworkProblemSource.sync, [
      problem('a', WebworkProblemSeverity.error),
      problem('a', WebworkProblemSeverity.info),
    ]);
    problems.set('b', WebworkProblemSource.sync, [
      problem('b', WebworkProblemSeverity.warning),
    ]);
    expect(problems.all, hasLength(3));
    expect(problems.errorsAndWarnings, 2);
    expect(told, 2);

    // The same findings again: nothing changes, nobody is told.
    problems.set('b', WebworkProblemSource.sync, [
      problem('b', WebworkProblemSeverity.warning),
    ]);
    expect(told, 2);

    // Replaced, then gone with its cause.
    problems.set('a', WebworkProblemSource.sync, [
      problem('a', WebworkProblemSeverity.info),
    ]);
    expect(problems.errorsAndWarnings, 1);
    problems.set('a', WebworkProblemSource.sync, const []);
    expect(problems.owners, ['b']);

    problems.clearOwner('b');
    expect(problems.all, isEmpty);
    expect(problems.revision, told);
  });

  test('P2: an unreadable part is an error at its section and line', () async {
    final medium = TomMemoryBundleMedium();
    const store = WebworkBundleStore();
    await store.save(
      WebworkDocument.of(
        rootId: idRoot,
        sections: [
          container(idRoot, 'Root', const [WebworkRef(sectionId: idA)]),
          WebworkSection(
            id: idA,
            headline: 'Notes',
            type: WebworkBodyKind.script,
            content: const {'language': 'dart', 'source': 'a();\n'},
          ),
        ],
      ),
      medium,
    );
    final part = medium.files.keys.singleWhere(
      (f) => f.startsWith('notes--') && !f.contains('/'),
    );
    // A tab in the block scalar: the part cannot be read (D33 §2.5).
    medium.files[part] = utf8.encode(
      utf8
          .decode(medium.files[part]!)
          .replaceFirst('    a();\n', '    a();\n\tb();\n'),
    );
    final document = await store.load(medium, locator: locator);
    final found = webworkDocumentProblems(
      locator: locator,
      document: document,
    )[WebworkProblemSource.documentParts]!;
    expect(found, hasLength(1));
    expect(found.single.severity, WebworkProblemSeverity.error);
    expect(found.single.anchor.sectionId, idA);
    expect(webworkUnresolvedText(found.single.message), contains(part));
  });

  test('P3: missing sections, closed documents, cycles', () {
    final document = WebworkDocument.of(
      rootId: idRoot,
      sections: [
        container(idRoot, 'Root', const [
          WebworkRef(sectionId: idA),
          WebworkRef(sectionId: idGone),
          WebworkRef(sectionId: idA, documentLocator: 'other.webwork'),
        ]),
        container(idA, 'Chapter', const [WebworkRef(sectionId: idB)]),
        // B embeds A, which contains B: a cycle.
        container(idB, 'Part', const [WebworkRef(sectionId: idA)]),
      ],
    );
    final found = webworkDocumentProblems(
      locator: locator,
      document: document,
    )[WebworkProblemSource.references]!;
    final missing = found.where(
      (p) => p.severity == WebworkProblemSeverity.error,
    );
    // The missing section, not the reference into the closed document.
    expect(missing, hasLength(1));
    expect(missing.single.anchor.sectionId, idRoot);
    final cycles = found.where(
      (p) => p.severity == WebworkProblemSeverity.warning,
    );
    expect(cycles, hasLength(1));
    expect(cycles.single.anchor.sectionId, idB);
    expect(cycles.single.headline, 'Part');
  });

  test('P4: a cell evaluating to an error, gone once mended', () {
    final sheet = WebworkSection(
      id: idSheet,
      headline: 'Budget',
      type: WebworkBodyKind.spreadsheet,
      content: {
        'columns': const [],
        'cells': {
          'A1': {'value': 0},
          'B1': {'formula': '=1/A1'},
        },
      },
    );
    final document = WebworkDocument.of(
      rootId: idRoot,
      sections: [
        container(idRoot, 'Root', const [WebworkRef(sectionId: idSheet)]),
        sheet,
      ],
    );
    final engines = WebworkSheetEngines()..follow(locator, document);
    addTearDown(engines.dispose);
    List<WebworkProblem> formulas() => webworkDocumentProblems(
      locator: locator,
      document: document,
      sheetFor: engines.engineFor,
    )[WebworkProblemSource.formulas]!;

    expect(formulas(), hasLength(1));
    expect(formulas().single.anchor.cell, 'B1');
    expect(webworkUnresolvedText(formulas().single.message), contains('B1'));

    webworkWriteContent(document.sections[idSheet]!, {
      'columns': const [],
      'cells': {
        'A1': {'value': 2},
        'B1': {'formula': '=1/A1'},
      },
    });
    expect(formulas(), isEmpty);
  });

  test('P5: a missing dependency, a dependency cycle', () {
    final document = WebworkDocument(rootId: idRoot)
      ..attachSection(
        container(idRoot, 'Root', const [WebworkRef(sectionId: idList)]),
      )
      ..attachSection(
        WebworkSection(
          id: idList,
          headline: 'Errands',
          type: WebworkBodyKind.list,
          children: webworkInlineItems([
            TomItem(id: 'a', headline: 'Stamps'),
            TomItem(id: 'b', headline: 'Bread'),
          ]),
        ),
      );
    document
      ..updateItem('a', (i) => i.dependencies = ['zzz', 'other/q1'])
      ..updateItem('b', (i) => i.blockedBy = ['b']);
    final found = webworkDocumentProblems(
      locator: locator,
      document: document,
    )[WebworkProblemSource.items]!;
    final missing = found.singleWhere(
      (p) => p.severity == WebworkProblemSeverity.warning,
    );
    expect(missing.anchor.sectionId, idList);
    expect(webworkUnresolvedText(missing.message), contains('zzz'));
    expect(
      found.where((p) => p.severity == WebworkProblemSeverity.info),
      hasLength(1),
    );
  });
}
