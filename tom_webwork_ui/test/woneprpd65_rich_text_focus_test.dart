/// woneprpd65 — which body the formatting group commands.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_rich_text_editor/tom_rich_text_editor.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

class _Body extends ChangeNotifier implements TomRichTextCommandSink {
  final applied = <TomRichTextCommand>[];

  @override
  TomRichTextState state = TomRichTextState.none;

  @override
  bool supports(TomRichTextCommand command) => true;

  @override
  Future<void> apply(TomRichTextCommand command) async =>
      applied.add(command);

  void moved() => notifyListeners();
}

void main() {
  test('WONEPRPD65-F1: nothing is registered to begin with [0930]', () {
    final focus = WebworkRichTextFocus();
    expect(focus.sink, isNull);
    expect(focus.sinkFor('a', 's'), isNull);
  });

  test(
      'WONEPRPD65-F2: a registered body answers for its own section and for '
      'no other [0930]', () {
    final focus = WebworkRichTextFocus();
    final body = _Body();
    focus.register(body, locator: 'a', sectionId: 's');
    expect(focus.sinkFor('a', 's'), same(body));
    expect(focus.sinkFor('a', 'other'), isNull);
    expect(focus.sinkFor('b', 's'), isNull,
        reason: 'two documents can each hold a section with one id');
  });

  test(
      'WONEPRPD65-F3: a body going away after another took its place does '
      'not take that one with it [0930]', () {
    final focus = WebworkRichTextFocus();
    final first = _Body();
    final second = _Body();
    focus.register(first, locator: 'a', sectionId: 's');
    focus.register(second, locator: 'a', sectionId: 't');

    focus.withdraw(first);
    expect(focus.sinkFor('a', 't'), same(second));

    focus.withdraw(second);
    expect(focus.sink, isNull);
  });

  test(
      'WONEPRPD65-F4: the holder tells its listeners when the body is '
      'registered, when its selection moves, and when it is withdrawn [0930]',
      () {
    final focus = WebworkRichTextFocus();
    final body = _Body();
    var told = 0;
    focus.addListener(() => told++);

    focus.register(body, locator: 'a', sectionId: 's');
    expect(told, 1);
    body.moved();
    expect(told, 2);
    focus.register(body, locator: 'a', sectionId: 's');
    expect(told, 2, reason: 'the same body again is nothing new');
    focus.withdraw(body);
    expect(told, 3);
    body.moved();
    expect(told, 3, reason: 'a withdrawn body is not listened to');
  });

  test('WONEPRPD65-F5: the command set is the closed one of D6 §4 [0930]', () {
    expect([for (final mark in TomRichTextMark.values) mark.attribute],
        ['bold', 'italic', 'underline', 'strikethrough', 'code']);
    // Paragraph, heading, quote, the three lists, and — since woneqr24 —
    // the code block.
    expect(TomRichTextBlock.values, hasLength(7));
    expect(tomRichTextPalette.values,
        everyElement(matches(RegExp(r'^#[0-9A-F]{6}$'))));
  });
}
