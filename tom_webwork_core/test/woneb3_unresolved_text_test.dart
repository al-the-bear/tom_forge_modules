/// WONEB3 — a text reference read where no texts are installed (a script's
/// worker isolate, a tool run by hand) still says what it is about.
library;

import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

void main() {
  test('WONEB3-U1: an id without parameters shows its key', () {
    expect(
      webworkUnresolvedText(const WebworkCoreText('refs.cycleText.label')),
      'tom_webwork_core.refs.cycleText.label',
    );
  });

  test('WONEB3-U2: an id shows its parameters after the key, so a marker '
      'still names what is missing', () {
    expect(
      webworkUnresolvedText(
        const WebworkCoreText('refs.missingText.label', params: {'ref': '#a1'}),
      ),
      'tom_webwork_core.refs.missingText.label (ref: #a1)',
    );
  });

  test('WONEB3-U3: a reference among the parameters, and a list, are shown '
      'the same way', () {
    expect(
      webworkUnresolvedText(
        const WebworkCoreText(
          'webEmbed.sanitizedAgainMessage.text',
          params: {
            'removed': [
              WebworkCoreText('a.b.c', params: {'tag': 'img'}),
              'onerror',
            ],
          },
        ),
      ),
      'tom_webwork_core.webEmbed.sanitizedAgainMessage.text '
      '(removed: tom_webwork_core.a.b.c (tag: img), onerror)',
    );
  });

  test('WONEB3-U4: a text with English shows the English, filled', () {
    expect(
      webworkUnresolvedText(
        const ForgeText('x.y', r'Hello ${name}', params: {'name': 'Ada'}),
      ),
      'Hello Ada',
    );
    expect(
      webworkUnresolvedText(const ForgeText.literal('As typed')),
      'As typed',
    );
  });
}
