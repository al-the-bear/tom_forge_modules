import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:tom_basics/utilities.dart';
import 'package:tom_rich_text_editor/appflowy.dart';
import 'package:tom_rich_text_editor/tom_rich_text_editor.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'texts/documents_text.dart';

/// Converts between the editor's in-memory [Document] and the `content` map
/// of a Webwork `text` section (the Webwork strategy, section 2.3 C1,
/// point s).
///
/// The editor's model is block JSON, which the rich-text editor's own codec
/// ([TomRichTextCodec]) produces with every block's id and every delta
/// normalized. Webwork stores the **YAML encoding** of those blocks in
/// `content.blocks` — the section codec then emits the whole section
/// (including the blocks) as one YAML fragment, so the plaintext bundle is
/// genuinely YAML, not embedded JSON strings.
class WebworkBlocksCodec {
  const WebworkBlocksCodec();

  static const _blocks = TomRichTextCodec();

  /// Builds the `text` section `content` map from an editor [document].
  ///
  /// The blocks are stored as D6 says ([webworkNormalizeTextBlocks]): every
  /// delta has its adjacent identically-attributed runs merged (D6 §2.3, seam
  /// S20), a `webwork_embed` block is stored without children (D6 §3.1) and a
  /// `web_embed` fragment is sanitized. Everything else — an unknown block, an
  /// unknown inline attribute — is written as the editor holds it, which is as
  /// it was read (D6 §2.2, §2.3). Every block carries its `id`, so the
  /// D2 §4.1 block anchor survives a save and reload.
  @visibleForTesting
  Map<String, Object?> contentFromDocument(Document document) =>
      <String, Object?>{
        'format': webworkDocFormat,
        'blocks': webworkNormalizeTextBlocks(
          tomYamlToPlain(_blocks.blocksFromDocument(document)) as List,
        ),
      };

  /// Rebuilds the editor [Document] from a `text` section `content` map.
  /// An **absent** `format` means [webworkDocFormat], not a rejection.
  ///
  /// D6 §2.1 states `content.format` *is* `appflowy-doc/1`; it does not make
  /// the key load-bearing on the way in, and core already reads it that way
  /// (`generated_text.dart` writes `content['format'] ?? webworkDocFormat`).
  /// The strictness exists to catch a body written in a **different** dialect,
  /// and rejecting a missing key catches none of those — it only rejects every
  /// hand-written and older body, which is the overwhelmingly common case.
  @visibleForTesting
  Document documentFromContent(Map<String, Object?> content) {
    final format = content['format'] ?? webworkDocFormat;
    if (format != webworkDocFormat) {
      throw StateError(
        'Unsupported rich-text content format: $format '
        '(expected $webworkDocFormat)',
      );
    }
    return _blocks.documentFromBlocks(content['blocks']);
  }

  /// Rebuilds the editor [Document] from a Webwork `text` [section].
  Document documentFromSection(WebworkSection section) {
    if (section.type != WebworkBodyKind.richtext) {
      throw StateError(
        'Section ${section.id} is ${section.type.name}, not text',
      );
    }
    return documentFromContent(section.content);
  }

  /// Stores the editor [document] into [section], answering whether the
  /// section changed.
  ///
  /// Written through the D2 §2.3 mutation API like every other body write, so
  /// an edit made in the editor reaches the D2 §8.2 stream — and therefore the
  /// search index, the TOC and the dirty indicator — by the same route as one
  /// made anywhere else. An embed block the edit deleted takes its child slot
  /// with it, in the same undo group ([webworkWriteTextBody], D6 §3.3).
  bool storeDocumentInSection(
    WebworkSection section,
    Document document, {
    ForgeText label = const WebworkDocumentsText('undo.editDocumentText.label'),
  }) =>
      webworkWriteTextBody(
        section,
        contentFromDocument(document),
        label: label,
      );
}
