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

  @override
  Future<String> load() async {
    try {
      final response = await http.get(Uri.parse(url), headers: headers);
      if (response.statusCode == 200) {
        return response.body;
      }
      MdEditorDebug.logger.info(
        'HTTP load returned status ${response.statusCode}',
      );
      return '';
    } catch (e, st) {
      MdEditorDebug.logger.error('Error loading from HTTP: $url', e, st);
      return '';
    }
  }

  @override
  Future<void> save(String markdown) async {
    try {
      final response = await http.put(
        Uri.parse(url),
        headers: {'Content-Type': 'text/markdown; charset=utf-8', ...?headers},
        body: markdown,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'HTTP save failed with status ${response.statusCode}',
          text: ForgeText.id(
            'save.failedMessage.text',
            params: {'status': response.statusCode},
          ),
          uri: Uri.parse(url),
        );
      }
    } catch (e, st) {
      MdEditorDebug.logger.error('Error saving to HTTP: $url', e, st);
      rethrow;
    }
  }
}

/// A save the server refused.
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
