import '../model/appointment.dart';
import '../model/contacts.dart';
import '../model/smart_list.dart';
import '../model/board_projection.dart';
import '../model/dataset.dart';
import '../model/document.dart';
import '../model/ref_resolver.dart';
import '../model/password.dart';
import '../model/rich_text.dart';
import '../model/script.dart';
import '../model/section.dart';
import '../model/sheet.dart';
import '../model/todo_list.dart';
import '../model/web_embed.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'serialized_block.dart';
import '../model/user_message.dart';

/// Everything a content type may need to project one section's body.
///
/// A section is not always enough: a kanban body stores *conditions*, and the
/// cards it renders are recomputed from the whole document (D8 §6). Passing
/// the document to every projection rather than to the one that needs it keeps
/// the registry a single uniform table — the alternative is two kinds of
/// projection and a visitor that knows which is which, which is the switch
/// this design exists to avoid.
class WebworkProjectionContext {
  final WebworkSection section;
  final WebworkDocument document;

  /// How a cross-document `$ref` resolves — the same port the visitor uses, so
  /// a projection that has to follow a reference (a D25 relation column, say)
  /// asks the one thing that knows, rather than a map somebody assembled.
  final WebworkDocumentResolver resolver;

  /// Reference date for anything relative (board `due` windows, D8 §5.2).
  final DateTime? today;

  /// Where a projection reports something the **caller** has to be told.
  ///
  /// The visitor already collects warnings and the D5 §8 flows already surface
  /// them, but until `woneprpc21` only the visitor could produce one — so a
  /// *type* that had something to say could only say it by emitting content or
  /// by saying nothing, and saying nothing is what the D5 §7 registry's
  /// totality exists to prevent. The first caller is the dataset projection,
  /// which omits computed columns it cannot evaluate; D21's missing-asset
  /// placeholder is the next.
  ///
  /// A const no-op default rather than a nullable field, for the reason
  /// `TomNullDiagnostics` is one: no projection should carry a null check
  /// at a report site, and forgetting to bind a sink must not change what the
  /// program does.
  ///
  /// The message is a text reference: the caller that shows the warnings
  /// resolves it, as the visitor's own (D5 §7).
  final void Function(ForgeText message) warn;

  /// The words of a text the output itself carries (D5 §7): a marker in
  /// place of what was not rendered, the note a printout adds. They are texts
  /// of the reader's language, resolved with the language the export is made
  /// in, so the caller hands the resolver in through the visitor's profile; a
  /// projection never reads resources itself. The default shows a reference
  /// unresolved, for a caller without texts.
  final String Function(ForgeText text) text;

  /// The iframe hosts a D29 `web_embed` may show — the D3 §1.2
  /// `publishing.embedHosts` setting, [webworkDefaultEmbedHosts] when the
  /// caller has none. The rich-text projection sanitizes every embed against
  /// it on render.
  final List<String> embedHosts;

  const WebworkProjectionContext({
    required this.section,
    required this.document,
    this.resolver = const WebworkNoExternalDocuments(),
    this.today,
    this.warn = _ignoreProjectionWarning,
    this.embedHosts = webworkDefaultEmbedHosts,
    this.text = webworkUnresolvedText,
  });
}

void _ignoreProjectionWarning(ForgeText message) {}


/// A content type's own rendering of a section **body** into the D5 §7 IR.
///
/// The headline is not part of it: the visitor emits the headline, because
/// only the visitor knows the D5 §6 host level it has to be rebased to.
///
/// Projections are **scope-free** — they emit *local* heading levels and
/// *local* indents, and the visitor composes them with the host's. A
/// projection that already knew its host level could not be reused at a
/// different one, which is precisely what an embed needs.
typedef WebworkSectionProjection =
    List<WebworkSerializedBlock> Function(WebworkProjectionContext context);

/// The per-type body projections the D5 §7 visitor delegates to — the table
/// that makes "the visitor owns no per-type formatting" structural rather than
/// a convention. The visitor holds function references; it cannot switch on a
/// type because it never sees one.
///
/// Mirrors `webworkDefaultSectionTextExtractors` deliberately: same shape, same
/// override story, one more reason a content type has exactly one place to put
/// its rendering.
///
/// **Totality is the point.** The map covers every [WebworkBodyKind]
/// value. A missing entry would not be a compile error — it would be a
/// section that silently prints as nothing — so the visitor treats a lookup
/// miss as a programming error rather than as an empty body.
Map<WebworkBodyKind, WebworkSectionProjection>
webworkDefaultSectionProjections() => {
  WebworkBodyKind.richtext: const WebworkRichTextCodec().projectBody,
  WebworkBodyKind.spreadsheet: const WebworkSheetCodec().projectBody,
  WebworkBodyKind.list: const WebworkTodoCodec().projectBody,
  WebworkBodyKind.kanban: webworkProjectBoardBody,
  WebworkBodyKind.calendar: const WebworkCalendarCodec().projectBody,
  WebworkBodyKind.password: const WebworkPasswordCodec().projectBody,
  WebworkBodyKind.script: const WebworkScriptCodec().projectBody,
  WebworkBodyKind.container: _projectContainer,
  WebworkBodyKind.dataset: const WebworkDatasetCodec().projectBody,
  WebworkBodyKind.md: _projectMarkdown,
  WebworkBodyKind.mindmap: _projectMindmap,
  WebworkBodyKind.contacts: _projectContacts,
  WebworkBodyKind.journal: _projectLater,
  WebworkBodyKind.smartlist: webworkProjectSmartList,
  WebworkBodyKind.foreign: _projectOpaque,
};

/// Markdown (D1 §7.8): one paragraph per block of the text, as it is
/// written — the reader sees the source until a Markdown renderer prints it.
List<WebworkSerializedBlock> _projectMarkdown(
  WebworkProjectionContext context,
) {
  final text = (context.section.content[WebworkTextBody.key] as String?) ?? '';
  return [
    for (final paragraph in text.split(RegExp(r'\n\s*\n')))
      if (paragraph.trim().isNotEmpty) WebworkParagraphBlock(paragraph.trim()),
  ];
}

/// Mindmap (D1 §7.10): its ideas as a nested list, the authored branches of the
/// items inline in it.
List<WebworkSerializedBlock> _projectMindmap(WebworkProjectionContext context) {
  final blocks = <WebworkSerializedBlock>[];
  void ideas(List<TomItemChild> children, int indent) {
    for (final child in children) {
      if (child is! TomItemInline) continue;
      blocks.add(WebworkListItemBlock(child.item.headline, indent: indent));
      ideas(child.item.container?.children ?? const [], indent + 1);
    }
  }

  ideas(context.section.container?.children ?? const [], 0);
  return blocks;
}

/// Contacts (D1 §7.12, D41): one line per contact, its name as shown.
List<WebworkSerializedBlock> _projectContacts(
  WebworkProjectionContext context,
) => [
  for (final c in webworkContactsOf(context.section))
    WebworkListItemBlock(c.displayName),
];

/// A journal or a smart list: what it shows is computed over other items by
/// its view, which prints it; the body alone is a condition or a list of
/// references, so the print says where the content is instead.
List<WebworkSerializedBlock> _projectLater(WebworkProjectionContext context) {
  final kind = context.section.type.name;
  context.warn(
    WebworkCoreText(
      'print.viewOnlyMessage.text',
      params: {'headline': context.section.headline, 'kind': kind},
    ),
  );
  return [
    WebworkMarkerBlock(
      WebworkMarkerKind.unsupportedContent,
      context.text(
        WebworkCoreText('print.viewOnlyText.label', params: {'kind': kind}),
      ),
    ),
  ];
}

/// D6 §1: an opaque section prints as the placeholder it renders as — a
/// marker naming the type this build does not know, never an empty body that
/// reads as "this section says nothing", and never the raw fragment.
List<WebworkSerializedBlock> _projectOpaque(WebworkProjectionContext context) {
  final type = context.section.typeName;
  context.warn(
    WebworkCoreText(
      'print.unknownTypeMessage.text',
      params: {'headline': context.section.headline, 'type': type},
    ),
  );
  return [
    WebworkMarkerBlock(
      WebworkMarkerKind.unsupportedContent,
      context.text(webworkUnsupportedTypeLabel(type)),
    ),
  ];
}

/// The placeholder text of an opaque section of [typeName] (D6 §1) — one
/// sentence for the print, the renderer and the explorer alike.
ForgeText webworkUnsupportedTypeLabel(String typeName) => WebworkCoreText(
  'print.unknownTypeText.label',
  params: {'type': typeName},
);

/// D5 §7: "container → its children". A container has no body of its own; its
/// children are the visitor's traversal, not a projection.
List<WebworkSerializedBlock> _projectContainer(
  WebworkProjectionContext context,
) => const [];
