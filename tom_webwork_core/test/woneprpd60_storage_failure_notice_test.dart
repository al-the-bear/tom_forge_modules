/// WONEPRPD60 — what is said and recorded when a document could not be
/// opened.
library;

import 'package:test/test.dart';
import 'package:tom_basics/diagnostics.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import 'support/texts.dart';

const locator = 'github:owner/repo/notes.webwork';
final now = DateTime.utc(2026, 9, 30, 9);

TomDiagnosticNotice notice(Object error, {String? explained}) =>
    webworkStorageFailureNotice(
      step: WebworkStorageStep.open,
      locator: locator,
      error: error,
      explained: explained == null ? null : ForgeText.literal(explained),
      now: now,
    );

void main() {
  test('WONEPRPD60-1: nothing there is said plainly and is not retryable', () {
    final n = notice(const TomContainerNotFoundException(locator));
    expect(noticeText(n), contains('There is no document at this location'));
    expect(n.operation, 'document.open.failed');
    expect(n.level, TomDiagnosticLevel.error);
    expect(n.fields, {
      'locator': locator,
      'step': 'open',
      'error': 'TomContainerNotFoundException',
      'retryable': false,
    });
  });

  test('WONEPRPD60-2: a rate limit says how long, in minutes, and is', () {
    final n = notice(TomRateLimitException(
      locator,
      kind: TomRateLimitKind.values.first,
      resetAt: now.add(const Duration(minutes: 4, seconds: 10)),
    ));
    expect(noticeText(n), contains('about 5 minutes'));
    expect(n.level, TomDiagnosticLevel.warn);
    expect(n.fields['retryable'], isTrue);
    expect(n.fields['retryAfterMs'], 250000);
    expect(n.fields['kind'], TomRateLimitKind.values.first.name);
  });

  test('WONEPRPD60-3: a rate limit with no stated wait does not invent one',
      () {
    final n = notice(TomRateLimitException(
      locator,
      kind: TomRateLimitKind.values.first,
    ));
    expect(noticeText(n), contains('did not say for how long'));
    expect(n.fields.containsKey('retryAfterMs'), isFalse);
  });

  test('WONEPRPD60-4: a wait already over says so', () {
    final n = notice(TomRateLimitException(
      locator,
      kind: TomRateLimitKind.values.first,
      resetAt: now.subtract(const Duration(minutes: 1)),
    ));
    expect(noticeText(n), contains('is over; try again'));
  });

  test(
      'WONEPRPD60-5: a Git LFS pointer keeps the storage layer\'s sentence, '
      'and the log carries the path and not the sentence', () {
    final error = TomLfsObjectException(
      locator,
      path: 'assets/big.png',
      pointer: TomLfsPointer(oid: 'sha256:abc', size: 123456),
      remedy: 'Fetch it with git lfs and store it as an ordinary file.',
    );
    final n = notice(error);
    expect(noticeText(n), error.message);
    expect(noticeText(n), contains('Git LFS'));
    expect(n.fields['path'], 'assets/big.png');
    expect(n.fields['retryable'], isFalse);
    expect(n.fields.values, isNot(contains(error.message)));
  });

  test('WONEPRPD60-6: an unreachable backend is retryable', () {
    final n = notice(const TomUnreachableException(locator, 'No answer'));
    expect(noticeText(n), 'No answer');
    expect(n.fields['retryable'], isTrue);
  });

  test(
      'WONEPRPD60-7: bytes that are not a container are named as that, with '
      'the first line of the reason only', () {
    final n = notice(const FormatException('Unexpected token\nat line 3'));
    expect(noticeText(n),
        startsWith('The file could not be read as a Webwork document: '));
    expect(noticeText(n), contains('Unexpected token'));
    expect(noticeText(n), isNot(contains('at line 3')));
    expect(n.fields['retryable'], isFalse);
    expect(n.fields['error'], 'FormatException');

    final state = notice(StateError('Section file declares another id'));
    expect(noticeText(state), contains('Section file declares another id'));
  });

  test('WONEPRPD60-8: a host explanation replaces the sentence, not the log',
      () {
    final n = notice(
      const TomTokenRequiredException('github.com'),
      explained: 'Use "Sign in" in the status line.',
    );
    expect(noticeText(n), 'Use "Sign in" in the status line.');
    expect(n.fields['error'], 'TomTokenRequiredException');
    expect(noticeText(notice(const TomTokenRequiredException('github.com'))),
        contains('github.com'));
  });

  test('WONEPRPD60-9: create is named as create', () {
    final n = webworkStorageFailureNotice(
      step: WebworkStorageStep.create,
      locator: locator,
      error: const TomStorageException(locator, 'Already exists'),
    );
    expect(n.operation, 'document.create.failed');
    expect(noticeText(n), 'Already exists');
  });
}
