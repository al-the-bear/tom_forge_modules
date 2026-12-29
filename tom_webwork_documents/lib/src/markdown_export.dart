import 'package:tom_rich_text_editor/tom_rich_text_editor.dart'
    show tomMarkdownFromDocument;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import 'blocks_codec.dart';

/// The rich-text [section] as Markdown: its blocks as the editor's Markdown
/// writer writes them (`tom_rich_text_editor`'s `tomMarkdownFromDocument`,
/// the round trip of its Markdown file editor) — the `.md` export of a text
/// section (webwork 07_woneb12). An embedded section is written as the
/// writer writes a block it does not know; a section that is no text is a
/// [StateError].
String webworkMarkdownOfSection(WebworkSection section) =>
    tomMarkdownFromDocument(
      const WebworkBlocksCodec().documentFromSection(section),
    );

/// The file name a text section's Markdown export is offered under: its
/// headline with `.md` (kept when it ends so already), `text.md` for an
/// empty headline.
String webworkMarkdownFileName(WebworkSection section) {
  final name = section.headline.trim().replaceAll(RegExp(r'[/\\:*?"<>|]'), '-');
  if (name.isEmpty) return 'text.md';
  return name.toLowerCase().endsWith('.md') ? name : '$name.md';
}
