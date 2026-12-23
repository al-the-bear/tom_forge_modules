/// What to say, and what to record, when a document could not be opened,
/// created or saved.
///
/// The storage layer already says what happened: every refusal is a
/// [TomStorageException] whose `message` names the path, the cause and,
/// where there is one, the remedy. This turns one into a
/// [TomDiagnosticNotice], so the sentence a person reads and the event the
/// log keeps come from one producer and cannot drift.
library;

import 'package:tom_core_sync/tom_core_sync.dart';
import 'package:tom_basics/diagnostics.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import '../model/errors.dart';
import '../model/user_message.dart';

/// Which lifecycle command failed.
enum WebworkStorageStep {
  open('open', 'opened'),
  create('create', 'created'),
  save('save', 'saved'),

  /// D4 §4.4 Save as — the converted copy written to its new place.
  convert('convert', 'converted');

  final String id;
  final String done;

  const WebworkStorageStep(this.id, this.done);
}

/// Whether doing the same thing again can end differently.
///
/// True only for the two outcomes that are about the moment and not about the
/// document: the backend did not answer, or it asked to wait. Everything else
/// is a fact about what is stored — no container there, a Git LFS pointer, a
/// file that is not a Webwork container — and the same request meets the same
/// fact. Offering to try again for those is an offer that cannot be kept.
///
/// A [TomCommitFailedException] is judged by its cause. The store wraps
/// every commit failure that is not a lost race or a quota refusal in one, so
/// the wrapper says only "the commit did not land"; what it met is the cause.
/// A cause that is not a storage exception at all — a socket error, a file
/// system error — came from under the backend, and counts as the moment
/// rather than the document.
bool webworkStorageFailureIsRetryable(Object error) {
  if (error is TomCommitFailedException) {
    final cause = error.cause;
    return cause is! TomStorageException ||
        webworkStorageFailureIsRetryable(cause);
  }
  return error is TomUnreachableException ||
      error is TomRateLimitException;
}

/// The notice for [error], met while [step] was run on [locator].
///
/// [explained] replaces the sentence for a failure only the host can explain —
/// a missing token is answered by a sign-in only one root has. The sentence
/// is a text reference ([WebworkDiagnosticNotice.userMessage]); the host's
/// own sentence is one of its package, or a literal it resolved itself.
///
/// The fields carry the locator and the failure's type, never its message: a
/// message can quote a path inside a container, and D3 §7.1 keeps the log to
/// locators.
WebworkDiagnosticNotice webworkStorageFailureNotice({
  required WebworkStorageStep step,
  required String locator,
  required Object error,
  ForgeText? explained,
  DateTime? now,
}) {
  final retryable = webworkStorageFailureIsRetryable(error);
  final fields = <String, Object?>{
    'locator': locator,
    'step': step.id,
    'error': error.runtimeType.toString(),
    'retryable': retryable,
  };
  if (error is TomCommitFailedException && error.cause != null) {
    fields['cause'] = error.cause.runtimeType.toString();
  }
  if (error is TomRateLimitException) {
    fields['kind'] = error.kind.name;
    final wait = error.retryAfter(now: now);
    if (wait != null) fields['retryAfterMs'] = wait.inMilliseconds;
  }
  if (error is TomLfsObjectException) fields['path'] = error.path;

  return WebworkDiagnosticNotice(
    operation: 'document.${step.id}.failed',
    level: retryable ? TomDiagnosticLevel.warn : TomDiagnosticLevel.error,
    fields: fields,
    userMessage: explained ?? _sentence(step, error, now),
  );
}

ForgeText _sentence(WebworkStorageStep step, Object error, DateTime? now) {
  // The wrapper's own message is about the changeset, which is the store's
  // business; a person needs what the commit met.
  if (error is TomCommitFailedException) {
    final cause = error.cause;
    if (cause is TomStorageException) return _sentence(step, cause, now);
    return WebworkCoreText('storage.commitFailedMessage.text');
  }
  if (error is TomContainerNotFoundException) {
    return WebworkCoreText('storage.notFoundMessage.text');
  }
  if (error is TomRateLimitException) {
    final wait = error.retryAfter(now: now);
    if (wait == null) {
      return WebworkCoreText('storage.rateLimitedMessage.text');
    }
    if (wait == Duration.zero) {
      return WebworkCoreText('storage.rateLimitOverMessage.text');
    }
    final minutes = (wait.inSeconds / 60).ceil();
    return WebworkCoreText(
      'storage.rateLimitWaitMessage.text',
      params: {'minutes': minutes < 1 ? 1 : minutes},
    );
  }
  if (error is TomTokenRequiredException) {
    return WebworkCoreText(
      'storage.tokenMissingMessage.text',
      params: {'host': error.host},
    );
  }
  if (error is TomTokenRejectedException) {
    return WebworkCoreText(
      'storage.tokenRejectedMessage.text',
      params: {'host': error.host},
    );
  }
  // The storage layer's and the sync engine's sentences are a backend's
  // words: shown as they are written.
  if (error is TomStorageException) return ForgeText.literal(error.message);
  // The format refusals already say what a person needs — both versions, both
  // section ids, both roots — so their sentence is shown as it is, not behind
  // the generic "could not be read" that would hide the remedy.
  if (error is WebworkVersionException) return error.userMessage;
  if (error is WebworkNameCollisionException) return error.userMessage;
  if (error is TomMergeRefusedException) return ForgeText.literal(error.message);
  final detail = '$error'.split('\n').first.trim();
  // Not a refusal by the backend. On the way in, the bytes arrived and are
  // not a container; on the way out, the document could not be written down.
  final shown = detail.isEmpty ? null : detail;
  return step == WebworkStorageStep.save
      ? WebworkCoreText(
          'storage.notWrittenMessage.text',
          params: {'detail': shown},
        )
      : WebworkCoreText('storage.notReadMessage.text', params: {'detail': shown});
}
