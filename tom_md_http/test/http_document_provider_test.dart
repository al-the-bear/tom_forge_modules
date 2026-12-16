import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tom_md_http/tom_md_http.dart';

void main() {
  group('HttpDocumentProvider', () {
    const url = 'https://docs.example.com/api/readme';

    test(
      'HTTP-1: load sends GET with the headers and shows the body',
      () async {
        late http.Request seen;
        final client = MockClient((request) async {
          seen = request;
          return http.Response('# Readme\n', 200);
        });
        final provider = HttpDocumentProvider(
          url: url,
          headers: {'Authorization': 'Bearer token'},
        );
        final text = await http.runWithClient(provider.load, () => client);
        expect(text, '# Readme\n');
        expect(seen.method, 'GET');
        expect(seen.url.toString(), url);
        expect(seen.headers['Authorization'], 'Bearer token');
      },
    );

    test('HTTP-2: a 404 opens an empty new document', () async {
      final client = MockClient((_) async => http.Response('missing', 404));
      final provider = HttpDocumentProvider(url: url);
      expect(await http.runWithClient(provider.load, () => client), '');
    });

    for (final status in [401, 403, 500, 503, 204]) {
      test('HTTP-2-B: a load answered $status throws an HttpException with '
          'the user text and the status', () async {
        final client = MockClient((_) async => http.Response('no', status));
        final provider = HttpDocumentProvider(url: url);
        late HttpException error;
        try {
          await http.runWithClient(provider.load, () => client);
          fail('the load did not fail');
        } on HttpException catch (e) {
          error = e;
        }
        expect(error.text.key, 'load.failedMessage.text');
        expect(error.text.params, {'status': status});
        expect(error.message, contains('$status'));
        expect(error.uri, Uri.parse(url));
      });
    }

    test('HTTP-2-C: a server that cannot be reached throws an HttpException '
        'with the unreachable text', () async {
      final client = MockClient(
        (_) async => throw http.ClientException('connection refused'),
      );
      final provider = HttpDocumentProvider(url: url);
      late HttpException error;
      try {
        await http.runWithClient(provider.load, () => client);
        fail('the load did not fail');
      } on HttpException catch (e) {
        error = e;
      }
      expect(error.text.key, 'load.unreachableMessage.text');
      expect(error.message, contains('connection refused'));
      expect(error.uri, Uri.parse(url));
    });

    test('HTTP-3: save sends PUT with the Markdown as the body', () async {
      late http.Request seen;
      final client = MockClient((request) async {
        seen = request;
        return http.Response('', 204);
      });
      final provider = HttpDocumentProvider(
        url: url,
        headers: {'Authorization': 'Bearer token'},
      );
      await http.runWithClient(() => provider.save('# New\n'), () => client);
      expect(seen.method, 'PUT');
      expect(seen.body, '# New\n');
      expect(seen.headers['Content-Type'], startsWith('text/markdown'));
      expect(seen.headers['Authorization'], 'Bearer token');
    });

    test('HTTP-4: a failed save throws an HttpException', () async {
      final client = MockClient((_) async => http.Response('no', 500));
      final provider = HttpDocumentProvider(url: url);
      await expectLater(
        http.runWithClient(() => provider.save('x'), () => client),
        throwsA(isA<HttpException>()),
      );
    });

    test('HTTP-4-B: the failed save carries the user text as a reference with '
        'the status, and an English developer message for logs', () async {
      final client = MockClient((_) async => http.Response('no', 503));
      final provider = HttpDocumentProvider(url: url);
      late HttpException error;
      try {
        await http.runWithClient(() => provider.save('x'), () => client);
      } on HttpException catch (e) {
        error = e;
      }
      expect(error.text.key, 'save.failedMessage.text');
      expect(error.text.isLiteral, isFalse);
      expect(error.text.params, {'status': 503});
      expect(error.message, contains('503'));
      expect(error.uri, Uri.parse(url));
    });

    test('HTTP-4-C: a save to a server that cannot be reached throws an '
        'HttpException with the unreachable text', () async {
      final client = MockClient(
        (_) async => throw http.ClientException('connection refused'),
      );
      final provider = HttpDocumentProvider(url: url);
      late HttpException error;
      try {
        await http.runWithClient(() => provider.save('x'), () => client);
        fail('the save did not fail');
      } on HttpException catch (e) {
        error = e;
      }
      expect(error.text.key, 'save.unreachableMessage.text');
      expect(error.message, contains('connection refused'));
      expect(error.uri, Uri.parse(url));
    });

    test('HTTP-5: the title is the last path segment; saving is allowed', () {
      final provider = HttpDocumentProvider(url: url);
      expect(provider.metadata.title, 'readme');
      expect(provider.metadata.path, url);
      expect(provider.canSave, isTrue);
      expect(provider.externalChanges, isNull);
    });

    test('HTTP-6: a URL without a last path segment has no title, so the host '
        'names the document', () {
      expect(
        HttpDocumentProvider(url: 'https://docs.example.com').metadata.title,
        isNull,
      );
      expect(
        HttpDocumentProvider(
          url: 'https://docs.example.com/api/',
        ).metadata.title,
        'api',
      );
    });
  });
}
