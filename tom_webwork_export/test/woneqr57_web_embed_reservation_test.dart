/// woneqr57 — the D29 `web_embed` reservation: the block's model and validation
/// (D29 §9.2), the sanitizer that runs on store and on render (D29 §9.3) with
/// the D3 §1.2 `publishing.embedHosts` setting, the per-target projection
/// through the D5 §7 visitor (D29 §9.4), and the publish-root refusal of
/// D29 §11.
library;

import 'package:test/test.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_export/tom_webwork_export.dart';

import 'support/texts.dart';

const idRoot = 'e5700000-0000-4000-8000-000000000001';
const idText = 'e5700000-0000-4000-8000-000000000002';
const idHost = 'e5700000-0000-4000-8000-000000000003';
const idSecret = 'e5700000-0000-4000-8000-000000000004';

const youtube = 'https://www.youtube.com/embed/abc';

Map<String, Object?> webEmbed(Map<String, Object?> data) => {
  'type': WebworkBlockType.webEmbed.wire,
  'data': data,
};

Map<String, Object?> iframeEmbed({
  String src = youtube,
  String? caption = 'The talk',
}) => webEmbed({'mode': 'iframe', 'src': src, 'caption': ?caption});

Map<String, Object?> htmlEmbed(String html, {String? caption}) =>
    webEmbed({'mode': 'html', 'html': html, 'caption': ?caption});

Map<String, Object?> paragraph(String text) => {
  'type': 'paragraph',
  'data': {
    'delta': [
      {'insert': text},
    ],
  },
};

WebworkDocument documentWith(
  List<Object?> blocks, {
  List<Object?>? hostBlocks,
}) => WebworkDocument.of(
  rootId: idRoot,
  sections: [
    WebworkSection(
      id: idRoot,
      headline: 'Root',
      type: WebworkBodyKind.container,
    ),
    WebworkSection(
      id: idText,
      headline: 'Note',
      type: WebworkBodyKind.richtext,
      content: {'format': webworkDocFormat, 'blocks': blocks},
    ),
    WebworkSection(
      id: idHost,
      headline: 'Host',
      type: WebworkBodyKind.richtext,
      content: {'format': webworkDocFormat, 'blocks': hostBlocks ?? const []},
    ),
    WebworkSection(
      id: idSecret,
      headline: 'Bank',
      type: WebworkBodyKind.password,
      content: {'username': 'u', 'password': TomProtectedValue.of('p')},
    ),
  ],
);

/// Every tag and attribute in [html] is one the sanitizer may write, and no
/// URL in it carries a script or data scheme — the invariant every hostile
/// input is held to, whatever else its case asserts.
void expectSafe(String html) {
  const attributes = {
    'href', 'title', 'src', 'alt', 'width', 'height', 'allowfullscreen', //
    'rel', 'sandbox',
  };
  for (final tag in RegExp(r'<\/?([^\s>/]+)').allMatches(html)) {
    expect(
      webworkEmbedAllowedTags,
      contains(tag.group(1)),
      reason: 'tag <${tag.group(1)}> in $html',
    );
  }
  for (final open in RegExp(r'<[a-z0-9]+([^>]*)>').allMatches(html)) {
    for (final attribute in RegExp(
      r'\s([^\s="]+)(="[^"]*")?',
    ).allMatches(open.group(1)!)) {
      expect(
        attributes,
        contains(attribute.group(1)),
        reason: 'attribute ${attribute.group(1)} in $html',
      );
    }
  }
  final lower = html.toLowerCase();
  expect(lower, isNot(contains('javascript:')));
  expect(lower, isNot(contains('="data:')));
  expect(lower, isNot(contains('expression(')));
  expect(lower, isNot(contains('srcdoc')));
}

void main() {
  // ───────────────────────────────────────────────────────────────────────
  group('1 — D29 §9.2 the block model and its validation', () {
    test('WONEQR57-1-D: an invalid block is kept verbatim by the write and '
        'shown as a marker that does not echo its html [1005]', () {
      final invalid = webEmbed({
        'mode': 'html',
        'html': '<script>alert(1)</script>',
        'src': youtube,
        'later': {'kept': true},
      });
      final stored = webworkNormalizeTextBlocks([invalid]);
      expect(stored.single, invalid);

      final warnings = <String>[];
      final blocks = const WebworkRichTextCodec().project(
        {'blocks': stored},
        warn: (w) => warnings.add(exportText(w)),
        text: exportText,
      );
      final marker = blocks.single as WebworkMarkerBlock;
      expect(marker.kind, WebworkMarkerKind.invalidWebEmbed);
      expect(marker.text, contains('an html embed carries a src'));
      expect(marker.text, isNot(contains('script')));
      expect(warnings.single, contains('not shown'));
      expect(
        const WebworkHtmlEmitter().emit(blocks),
        isNot(contains('<script')),
      );
    });
  });

  // ───────────────────────────────────────────────────────────────────────
  group('2 — D29 §9.3 the sanitizer', () {
    test('WONEQR57-2-E: a body changed outside the app is sanitized again on '
        'render, with a warning on the stream [1005]', () {
      final document = documentWith([
        htmlEmbed('<p>ok</p><img src=x onerror=alert(1)>'),
      ]);
      final stream = webworkRenderBackendStream(
        document: document,
        rootId: idText,
        target: WebworkBackendTarget.htmlSite,
        text: exportText,
      );
      final embed = stream.blocks.whereType<WebworkWebEmbedBlock>().single;
      expect(embed.html, '<p>ok</p>');
      expect(embed.report.isClean, isFalse);
      expect(exportText(stream.warnings.single), contains('sanitized again'));
    });
  });

  // ───────────────────────────────────────────────────────────────────────
  group('3 — D29 §9.4 per-target projection through the one walk', () {
    final iframeDoc = documentWith([iframeEmbed()]);
    final htmlDoc = documentWith([
      htmlEmbed('<p>Hello <strong>web</strong></p>', caption: 'Snippet'),
    ]);

    test('WONEQR57-3-A: the print HTML renders the sanitized iframe with its '
        'caption [1005]', () {
      final html = webworkRenderPrint(
        document: iframeDoc,
        rootId: idText,
        request: const WebworkPrintRequest(),
        text: exportText,
      ).html;
      expect(
        html,
        contains(
          '<figure class="webwork-web-embed" data-mode="iframe">'
          '<iframe src="$youtube" sandbox="$webworkEmbedIframeSandbox">'
          '</iframe><figcaption>The talk</figcaption></figure>',
        ),
      );
      expect(html, isNot(contains('<script')));
      expect(html, isNot(contains(exportText(webworkWebEmbedOfflineNote))));
    });

    test('WONEQR57-3-B: the htmlSite stream carries the embed itself, the '
        'office stream its degrade form [1005]', () {
      List<WebworkSerializedBlock> body(WebworkBackendTarget target) =>
          webworkRenderBackendStream(
            document: iframeDoc,
            rootId: idText,
            target: target,
            text: exportText,
          ).blocks;
      expect(
        body(WebworkBackendTarget.htmlSite).whereType<WebworkWebEmbedBlock>(),
        hasLength(1),
      );
      final office = body(WebworkBackendTarget.office);
      expect(office.whereType<WebworkWebEmbedBlock>(), isEmpty);
      expect(const WebworkPlainTextEmitter().emit(office), [
        '# Note',
        'The talk',
        '[$youtube]($youtube)',
        exportText(webworkWebEmbedOfflineNote),
      ]);
    });

    test('WONEQR57-3-C: the clipboard gets the degrade form in both flavors — '
        'no live iframe even in its HTML [1005]', () {
      final copy = webworkRenderClipboard(
        document: iframeDoc,
        rootId: idText,
        text: exportText,
      );
      expect(
        copy.text,
        '# Note\nThe talk\n[$youtube]($youtube)\n${exportText(webworkWebEmbedOfflineNote)}',
      );
      expect(copy.html, isNot(contains('<iframe')));
      expect(copy.html, contains('<a href="$youtube">$youtube</a>'));
      expect(copy.html, contains(exportText(webworkWebEmbedOfflineNote)));
    });

    test('WONEQR57-3-D: an html embed degrades to its caption and its words; '
        'the model context gets the same [1005]', () {
      final text = webworkRenderText(
        document: htmlDoc,
        rootId: idText,
        text: exportText,
      ).lines;
      expect(text, [
        'Snippet',
        'Hello web',
        exportText(webworkWebEmbedOfflineNote),
      ]);
      final context = webworkRenderContext(
        document: htmlDoc,
        rootId: idText,
        text: exportText,
      ).pages.map((page) => page.text).join('\n');
      expect(context, contains('Hello web'));
      expect(context, isNot(contains('<strong>')));
      final site = webworkRenderBackendStream(
        document: htmlDoc,
        rootId: idText,
        target: WebworkBackendTarget.htmlSite,
        text: exportText,
      );
      expect(
        const WebworkHtmlEmitter().emit(site.blocks),
        contains('<p>Hello <strong>web</strong></p>'),
      );
    });

    test('WONEQR57-3-E: a web embed inside a transcluded section takes the '
        'form of the target the host is rendered for [1005]', () {
      final document = documentWith(
        [iframeEmbed()],
        hostBlocks: [
          paragraph('Before'),
          {
            'type': webworkEmbedBlockType,
            'data': {webworkEmbedRefKey: '#$idText'},
          },
        ],
      );
      final printed = webworkRenderPrint(
        document: document,
        rootId: idHost,
        request: const WebworkPrintRequest(),
        text: exportText,
      ).html;
      expect(printed, contains('<iframe src="$youtube"'));
      final copied = webworkRenderClipboard(
        document: document,
        rootId: idHost,
        text: exportText,
      );
      expect(copied.html, isNot(contains('<iframe')));
      expect(copied.text, contains(exportText(webworkWebEmbedOfflineNote)));
    });

    test('WONEQR57-3-F: a host added to publishing.embedHosts reaches the '
        'render through the profile [1005]', () {
      final document = documentWith([
        iframeEmbed(src: 'https://maps.example.org/m'),
      ]);
      List<WebworkSerializedBlock> site(List<String> hosts) =>
          webworkRenderBackendStream(
            document: document,
            rootId: idText,
            target: WebworkBackendTarget.htmlSite,
            embedHosts: hosts,
            text: exportText,
          ).blocks;
      expect(
        site(webworkDefaultEmbedHosts).whereType<WebworkMarkerBlock>(),
        hasLength(1),
      );
      expect(
        site(['maps.example.org']).whereType<WebworkWebEmbedBlock>(),
        hasLength(1),
      );
    });

    test('WONEQR57-3-G: the HTML targets are exactly print, presentation and '
        'htmlSite; the projection itself is target-free [1005]', () {
      expect(
        {
          for (final target in WebworkSerializeTarget.values)
            if (target.rendersLiveEmbeds) target,
        },
        {
          WebworkSerializeTarget.print,
          WebworkSerializeTarget.presentation,
          WebworkSerializeTarget.htmlSite,
        },
      );
      // The undecorated words of the block — search reads these.
      final words = const WebworkRichTextCodec().textLines({
        'blocks': [iframeEmbed()],
      });
      expect(words, ['The talk $youtube']);
    });
  });

  // ───────────────────────────────────────────────────────────────────────
  group('4 — D29 §11 the publish root', () {
    test('WONEQR57-4-A: a password section is refused as a publish root '
        '[1005]', () {
      final document = documentWith(const []);
      expect(
        exportText(webworkPublishRootRefusal(document.sections[idSecret]!)),
        contains('password section cannot be published'),
      );
    });

    test('WONEQR57-4-B: any other section may be one [1005]', () {
      final document = documentWith(const []);
      for (final id in [idRoot, idText, idHost]) {
        expect(webworkPublishRootRefusal(document.sections[id]!), isNull);
      }
    });
  });
}
