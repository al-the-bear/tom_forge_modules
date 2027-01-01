/// woneprpc21 — the D25 dataset's D5 §7 projection, and the two registries it
/// was a hole in.
///
/// The entry it replaces was a placeholder that returned `const []`. That is
/// the one shape where D5 §7's totality assertion passes and the behaviour is
/// still wrong: a registered projection emitting nothing produces exactly the
/// silent outcome totality exists to prevent.
///
/// The line this file draws is **stored vs computed**, which is D25 §3.1's own,
/// not "wave 1 vs wave 2". A body carrying `records` holds its whole table in
/// the section and needs no index to print. A D25 §2.3 section-backed one does
/// not, and neither do `formula`/`rollup` columns — so those are *reported*,
/// never rendered as blanks, because a blank is a claim.
library;

import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const idRoot = 'd5000000-0000-4a5b-8c6d-000000000001';
const idDataset = 'd5000000-0000-4a5b-8c6d-000000000002';
const idScript = 'd5000000-0000-4a5b-8c6d-000000000003';

const codec = WebworkDatasetCodec();
const plain = WebworkPlainTextEmitter();

WebworkSection dataset(
  Map<String, Object?> content, {
  String headline = 'Clients',
}) => WebworkSection(
  id: idDataset,
  headline: headline,
  type: WebworkBodyKind.dataset,
  content: content,
);

WebworkDocument documentWith(List<WebworkSection> sections) {
  final document = WebworkDocument(rootId: sections.first.id);
  for (final section in sections) {
    document.attachSection(section);
  }
  return document;
}

/// The rows of a lightweight dataset: two records, two stored properties.
const rowBody = <String, Object?>{
  'schema': [
    {'name': 'name', 'type': 'text'},
    {
      'name': 'tier',
      'type': 'select',
      'options': ['gold', 'silver'],
    },
  ],
  'records': [
    {
      'id': '00000000-0000-4000-8000-0000000000e1',
      'name': 'Acme',
      'tier': 'gold',
    },
    {
      'id': '00000000-0000-4000-8000-0000000000e2',
      'name': 'Globex',
      'tier': 'silver',
    },
  ],
};

void main() {
  group('the projection warn sink', () {
    test(
      'WONEPRPC21-12: the default sink is a no-op, not a null check [0918]',
      () {
        // A context built without a sink must behave exactly like one built with
        // a discarding sink — the `TomNullDiagnostics` rule, one layer over.
        final context = WebworkProjectionContext(
          section: dataset(const {'records': []}),
          document: documentWith([
            dataset(const {'records': []}),
          ]),
        );
        expect(() => context.warn(const ForgeText.literal('anything')), returnsNormally);
        expect(codec.projectBody(context), hasLength(1));
      },
    );
  });

  group('both total registries cover every type', () {
    test('WONEPRPC21-13: the D2 §5.2 search extractors are total over '
        'WebworkBodyKind [0918]', () {
      // The same assertion woneprpb7 makes of the §7 table, and it was the
      // missing one: D2 §5.2's table predates D25 and D33, so `dataset` and
      // `script` were absent and indexed as the empty string — which is
      // indistinguishable from a body with no text.
      expect(
        webworkDefaultSectionTextExtractors().keys.toSet(),
        WebworkBodyKind.values.toSet(),
      );
    });

    test(
      'WONEPRPC21-14: a dataset\'s columns and cells are searchable [0918]',
      () {
        final text = webworkSectionPlainText(dataset(rowBody));
        for (final term in ['name', 'tier', 'Acme', 'silver']) {
          expect(text, contains(term));
        }
        // Identity is not text: a UUID in the index is noise a user never
        // searches for and a false hit when they search for something else.
        expect(text, isNot(contains('00000000-0000-4000-8000-0000000000e1')));
      },
    );

    test('WONEPRPC21-15: a section-backed dataset contributes no search text '
        '[0918]', () {
      // Its rows live in the sections it selects, which the index already
      // reaches on their own account; indexing them here would return the same
      // text twice under two section ids.
      final text = webworkSectionPlainText(
        dataset(const {
          'source': {'match': {}},
          'schema': [
            {'name': 'headline', 'type': 'text'},
          ],
        }),
      );
      expect(text, isEmpty);
    });

    test(
      'WONEPRPC21-17: a record is quotable by id, in column order [0918]',
      () {
        // D2 §4.1 anchoring. A record's id is minted in the one UUID space (D25
        // §2.2), so a D11 annotation points at `#<section>!<record>` exactly as
        // it points at a checklist row — and without this a dataset row would be
        // the one list entry in the product that cannot be quoted in a comment.
        expect(
          webworkSectionPlainText(
            dataset(rowBody),
            blockId: '00000000-0000-4000-8000-0000000000e2',
          ),
          'Globex silver',
        );
        // An unresolvable anchor yields nothing rather than the whole body, the
        // rule the other types already follow: quoting a table the user never
        // selected is worse than quoting nothing.
        expect(
          webworkSectionPlainText(dataset(rowBody), blockId: 'gone'),
          isEmpty,
        );
      },
    );

    test('WONEPRPC21-16: a script\'s source is searchable [0918]', () {
      final text = webworkSectionPlainText(
        WebworkSection(
          id: idScript,
          headline: 'Build',
          type: WebworkBodyKind.script,
          content: const {
            'language': 'dart',
            'source': 'void main() { formula.rangeSum(); }',
          },
        ),
      );
      // No secrecy argument as there is for a password: the source is shown in
      // its own editor, and a user hunting for `rangeSum` is hunting for a
      // string in a document.
      expect(text, contains('formula.rangeSum'));
    });
  });
}
