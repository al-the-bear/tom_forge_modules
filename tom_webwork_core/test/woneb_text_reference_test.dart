/// 05d_woneb1: Webwork's text reference is Forge's `ForgeText`, and a failure
/// that reaches the user carries one beside an English developer message.
library;

import 'package:test/test.dart';
import 'package:tom_forge_core/tom_forge_text.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

void main() {
  const failure = WebworkUserException(
    ForgeText.id(
      'save.refusedMessage.text',
      params: {'name': 'Notes', 'reason': ForgeText.literal('disk full')},
    ),
    'save of Notes refused: ENOSPC',
  );

  test('WTEXT-1: the user message is an id with its parameters, resolved by '
      'whoever shows it', () {
    final texts = {
      'save.refusedMessage.text': r'${name} was not saved: ${reason}',
    };
    expect(
      failure.userMessage.resolve((key) => texts[key]),
      'Notes was not saved: disk full',
    );
  });

  test('WTEXT-2: without a resolver an id shows itself, never English from '
      'the code', () {
    expect(failure.userMessage.resolve(), 'save.refusedMessage.text');
    expect(failure.userMessage.fallback, isNull);
  });

  test('WTEXT-3: the developer message is the log text, kept apart', () {
    expect(
      failure.toString(),
      'WebworkUserException: save of Notes refused: '
      'ENOSPC',
    );
    expect(failure, isA<WebworkUserFacing>());
  });
}
