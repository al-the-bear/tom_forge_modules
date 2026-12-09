/// The provider's user text comes from lib/resources/tom_md_http_en.json:
/// a failed load's or save's message is resolved by whoever shows it, under the scope
/// the package is mounted in, here and in a nested scope.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tom_core_kernel/tom_core_kernel.dart';
import 'package:tom_md_http/tom_md_http.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<HttpException> _failedSave() async {
  final client = MockClient((_) async => http.Response('no', 500));
  final provider = HttpDocumentProvider(url: 'https://docs.example.com/a');
  try {
    await http.runWithClient(() => provider.save('x'), () => client);
  } on HttpException catch (e) {
    return e;
  }
  throw StateError('the save did not fail');
}

/// The text as a host's resolver reads it: the reference's id with its
/// parameters under the scope current now.
String _resolve(HttpException error) =>
    TomTexts().text(error.text.key, params: error.text.params);

Future<HttpException> _failedLoad(http.Response? response) async {
  final client = MockClient(
    (_) async => response ?? (throw http.ClientException('refused')),
  );
  final provider = HttpDocumentProvider(url: 'https://docs.example.com/a');
  try {
    await http.runWithClient(provider.load, () => client);
  } on HttpException catch (e) {
    return e;
  }
  throw StateError('the load did not fail');
}

void main() {
  tearDown(clearTexts);

  test('MDHTTP-TEXT-1: the failed save reads its message from the '
      'package\'s texts under its scope', () async {
    final error = await _failedSave();
    final texts = PackageTexts.load('tom_md_http')..install();
    expect(
      texts.run(() => _resolve(error)),
      'HTTP save failed with status 500',
    );
  });

  test('MDHTTP-TEXT-2: mounted under a nested scope, the message is read '
      'there', () async {
    final error = await _failedSave();
    final texts = PackageTexts.load('tom_md_http')..install('a.b');
    expect(
      texts.run(() => _resolve(error), 'a.b'),
      'HTTP save failed with status 500',
    );
  });

  test('MDHTTP-TEXT-3: a failed load reads its message with the status, '
      'an unreachable server its own message', () async {
    final failed = await _failedLoad(http.Response('no', 500));
    final unreachable = await _failedLoad(null);
    final texts = PackageTexts.load('tom_md_http')..install();
    expect(
      texts.run(() => _resolve(failed)),
      'HTTP load failed with status 500',
    );
    expect(
      texts.run(() => _resolve(unreachable)),
      'HTTP load failed: the server could not be reached',
    );
  });

  test('MDHTTP-TEXT-4: a save to an unreachable server reads its own '
      'message', () async {
    final client = MockClient(
      (_) async => throw http.ClientException('refused'),
    );
    final provider = HttpDocumentProvider(url: 'https://docs.example.com/a');
    HttpException? error;
    try {
      await http.runWithClient(() => provider.save('x'), () => client);
    } on HttpException catch (e) {
      error = e;
    }
    final texts = PackageTexts.load('tom_md_http')..install();
    expect(
      texts.run(() => _resolve(error!)),
      'HTTP save failed: the server could not be reached',
    );
  });
}
