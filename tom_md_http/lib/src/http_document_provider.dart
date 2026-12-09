import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_md_editor/tom_md_editor.dart';

/// Document provider that loads/saves markdown via HTTP.
///
/// Uses GET to load and PUT to save.
/// ```dart
/// final provider = HttpDocumentProvider(
///   url: 'https://api.example.com/docs/readme',
///   headers: {'Authorization': 'Bearer token'},
/// );
/// ```
class HttpDocumentProvider implements MdDocumentProvider {
  HttpDocumentProvider({required this.url, this.headers});

  /// The URL for the markdown document.
  final String url;

  /// Optional HTTP headers (e.g. for authentication).
  final Map<String, String>? headers;

  /// The document's [url] as its path and the URL's last non-empty path
  /// segment as its title; a URL without one has no title, and the host
  /// names the document.
  @override
  MdDocumentMetadata get metadata => MdDocumentMetadata(
    path: url,
    title: Uri.parse(
      url,
    ).pathSegments.lastWhere((s) => s.isNotEmpty, orElse: () => '').nullIfEmpty,
  );

  @override
  bool get canSave => true;

  @override
  Stream<String>? get externalChanges => null;

  /// Loads the document with GET.
  ///
  /// A 200 answers its body. A 404 answers an empty document: the document
  /// does not exist yet, and the first save creates it. Any other status, or
  /// a server that cannot be reached, throws an [HttpException]: the shown
  /// document would not be the server's, and a save would replace it.
  @override
  Future<String> load() async {
    final uri = Uri.parse(url);
    final http.Response response;
    try {
      response = await http.get(uri, headers: headers);
    } catch (e, st) {
      MdEditorDebug.logger.error('Error loading from HTTP: $url', e, st);
      throw HttpException(
        'HTTP load failed: $e',
        text: ForgeText.id('load.unreachableMessage.text'),
        uri: uri,
      );
    }
    final status = response.statusCode;
    if (status == 200) return response.body;
    if (status == 404) {
      MdEditorDebug.logger.info('HTTP load found no document: a new one');
      return '';
    }
    MdEditorDebug.logger.info('HTTP load returned status $status');
    throw HttpException(
      'HTTP load failed with status $status',
      text: ForgeText.id('load.failedMessage.text', params: {'status': status}),
      uri: uri,
    );
  }

  @override
  Future<void> save(String markdown) async {
    final uri = Uri.parse(url);
    final http.Response response;
    try {
      response = await http.put(
        uri,
        headers: {'Content-Type': 'text/markdown; charset=utf-8', ...?headers},
        body: markdown,
      );
    } catch (e, st) {
      MdEditorDebug.logger.error('Error saving to HTTP: $url', e, st);
      throw HttpException(
        'HTTP save failed: $e',
        text: ForgeText.id('save.unreachableMessage.text'),
        uri: uri,
      );
    }
    final status = response.statusCode;
    if (status < 200 || status >= 300) {
      MdEditorDebug.logger.info('HTTP save returned status $status');
      throw HttpException(
        'HTTP save failed with status $status',
        text: ForgeText.id(
          'save.failedMessage.text',
          params: {'status': status},
        ),
        uri: uri,
      );
    }
  }
}

/// A load or save that failed: the server refused it or could not be
/// reached.
///
/// It carries the [text] the user is shown and, separately, the developer
/// [message] for logs.
@immutable
class HttpException implements Exception {
  const HttpException(this.message, {required this.text, this.uri});

  /// What went wrong, in English, for logs and test failures; never shown to
  /// the user.
  final String message;

  /// What the user is shown: a text of this package's resource file
  /// (`lib/resources/tom_md_http_en.json`), which the host resolves under
  /// the scope it mounts the package in.
  final ForgeText text;

  /// The document's URL.
  final Uri? uri;
  @override
  String toString() => 'HttpException: $message${uri != null ? ' ($uri)' : ''}';
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
