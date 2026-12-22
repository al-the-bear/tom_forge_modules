/// woneqr14 — the wave-1 halves of D22 and D19.
///
/// D22: the `presentation` field's codec properties, the slide-list IR built
/// from the one serialize walk (both filters, embedded sections, placeholders,
/// password exclusion, determinism) and the D5 §8 presentation profile.
/// D19: the `tag` facet in the §5.2 grammar and the `milestone` block on a
/// manual column, in the extended key orders.
library;

import 'package:test/test.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import 'package:tom_webwork_export/tom_webwork_export.dart';

import 'support/texts.dart';

const idDeck = 'f0000000-0000-4000-8000-000000000001';
const idIntro = 'f0000000-0000-4000-8000-000000000002';
const idChart = 'f0000000-0000-4000-8000-000000000003';
const idBody = 'f0000000-0000-4000-8000-000000000004';
const idDetail = 'f0000000-0000-4000-8000-000000000005';
const idLogin = 'f0000000-0000-4000-8000-000000000006';
const idGone = 'f0000000-0000-4000-8000-0000000000ff';
final t0 = DateTime.utc(2026, 10, 1, 9);

Map<String, Object?> text(String words) => {
  'format': webworkDocFormat,
  'blocks': [
    {
      'type': WebworkBlockType.paragraph.wire,
      'data': {
        'delta': [
          {'insert': words},
        ],
      },
    },
  ],
};

WebworkChild slot(String id, {bool embedded = false}) =>
    WebworkChild(ref: WebworkRef.section(id), embedded: embedded);

/// Deck → intro (a slide, embedding a chart), body (prose, with a detail
/// slide below it), a password section and a broken reference.
WebworkDocument deck({WebworkPresentation? rootMarker}) {
  final doc = WebworkDocument(rootId: idDeck);
  void add(
    String id,
    String headline,
    WebworkBodyKind type, {
    Map<String, Object?>? content,
    List<WebworkChild> children = const [],
    WebworkPresentation? presentation,
  }) => doc.attachSection(
    WebworkSection(
      id: id,
      headline: headline,
      type: type,
      created: t0,
      content: content,
      children: children,
      presentation: presentation,
    ),
  );
  add(
    idDeck,
    'Quarterly review',
    WebworkBodyKind.container,
    presentation:
        rootMarker ??
        const WebworkPresentation(deck: true, background: '#112233'),
    children: [slot(idIntro), slot(idBody), slot(idLogin), slot(idGone)],
  );
  add(
    idIntro,
    'Highlights',
    WebworkBodyKind.richtext,
    content: text('Revenue up.'),
    children: [slot(idChart, embedded: true)],
    presentation: const WebworkPresentation(
      slide: true,
      layout: WebworkSlideLayout.bullets,
      notes: 'Say the number slowly.',
      background: 'gradient-dusk',
    ),
  );
  add(idChart, 'Chart', WebworkBodyKind.richtext, content: text('A chart.'));
  add(
    idBody,
    'Narrative',
    WebworkBodyKind.richtext,
    content: text('Long prose.'),
    children: [slot(idDetail)],
  );
  add(
    idDetail,
    'Detail',
    WebworkBodyKind.richtext,
    content: text('One detail.'),
    presentation: const WebworkPresentation(slide: true),
  );
  add(
    idLogin,
    'Bank login',
    WebworkBodyKind.password,
    content: {'username': 'u', 'password': TomProtectedValue.of('secret')},
  );
  doc.markClean();
  return doc;
}

void main() {
  group('D22 the slide-list IR', () {
    test('WONEQR14-3: filter all — the root\'s own page is slide 0, child '
        'sections follow depth-first, an embedded section stays inside its '
        'host, a password section is not a slide [1001]', () {
      final slides = webworkSlideList(document: deck(), rootId: idDeck);
      expect(slides.filter, WebworkDeckFilter.all);
      expect(
        [for (final s in slides.slides) s.sectionUuid],
        [idDeck, idIntro, idBody, idDetail, idGone],
      );
      expect([for (final s in slides.slides) s.slideIndex], [0, 1, 2, 3, 4]);

      final intro = slides.slides[1];
      expect(intro.notes, 'Say the number slowly.');
      final embeds = intro.page.blocks.whereType<WebworkEmbedBlock>();
      expect(embeds.single.sectionId, idChart, reason: 'inside its host');
      expect(
        slides.slides.last.placeholder,
        isTrue,
        reason: 'a broken ordinary reference keeps its slot',
      );
      expect(slides.slides.any((s) => s.sectionUuid == idLogin), isFalse);
      expect(slides.background, '#112233');
    });

    test('WONEQR14-4: filter slides — only slide-marked sections, the walk '
        'still descending through prose; a placeholder is skipped with a '
        'warning [1001]', () {
      final slides = webworkSlideList(
        document: deck(),
        rootId: idDeck,
        filter: WebworkDeckFilter.slides,
      );
      expect(
        [for (final s in slides.slides) s.sectionUuid],
        [idIntro, idDetail],
        reason: 'the unmarked root and the prose emit no slide',
      );
      expect([for (final s in slides.slides) s.slideIndex], [0, 1]);
      expect(
        slides.warnings.any((w) => exportText(w).contains('skipped')),
        isTrue,
      );

      final fromMarker = webworkSlideList(
        document: deck(
          rootMarker: const WebworkPresentation(
            deck: true,
            filter: WebworkDeckFilter.slides,
          ),
        ),
        rootId: idDeck,
      );
      expect(
        fromMarker.slides,
        hasLength(2),
        reason: 'the root\'s own filter applies when none is passed',
      );
    });

    test('WONEQR14-5: a password root is an empty deck, not a Title page '
        '[1001]', () {
      final slides = webworkSlideList(document: deck(), rootId: idLogin);
      expect(slides.isEmpty, isTrue);
      expect(exportText(slides.warnings.single), contains('never presented'));
      expect(webworkRenderPresentation(slides, deckTitle: 'x').slideCount, 0);
    });

    test('WONEQR14-6: the IR is deterministic [1001]', () {
      List<(String, int)> run() => [
        for (final s in webworkSlideList(
          document: deck(),
          rootId: idDeck,
        ).slides)
          (s.sectionUuid, s.slideIndex),
      ];
      expect(run(), run());
    });
  });

  group('D22 the presentation profile', () {
    test('WONEQR14-7: one section per slide in the aspect box; notes never on '
        'the face; a colour drawn, a template id carried [1001]', () {
      final slides = webworkSlideList(document: deck(), rootId: idDeck);
      final html = webworkRenderPresentation(
        slides,
        deckTitle: 'Quarterly',
      ).html;
      expect(
        RegExp('<section class="webwork-slide"').allMatches(html).length,
        slides.slides.length,
      );
      expect(html, contains('@page { size: 16in 9in; margin: 0; }'));
      expect(html, isNot(contains('Say the number slowly.')));
      expect(html, contains('background-color: #112233'));
      expect(html, contains('data-background="gradient-dusk"'));
      expect(html, contains('data-layout="bullets"'));
      expect(html, isNot(contains('<div class="webwork-slide-number">')));
      expect(html, isNot(contains('src=')), reason: 'self-contained');

      final numbered = webworkRenderPresentation(
        webworkSlideList(
          document: deck(
            rootMarker: const WebworkPresentation(
              deck: true,
              aspect: WebworkDeckAspect.fourThree,
            ),
          ),
          rootId: idDeck,
        ),
        deckTitle: 'Q',
        slideNumbers: true,
      ).html;
      expect(numbered, contains('size: 4in 3in'));
      expect(numbered, contains('<div class="webwork-slide-number">1</div>'));
    });
  });
}
