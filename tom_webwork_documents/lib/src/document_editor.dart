import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_rich_text_editor/appflowy.dart';
import 'package:tom_rich_text_editor/tom_rich_text_editor.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'blocks_codec.dart';
import 'embed_block.dart';

/// The D6 editor: the rich-text editor of `tom_rich_text_editor` over one
/// Webwork `text` section, with the `webwork-embed` block as its plugin.
///
/// **This is what the composition root registers for `WebworkBodyKind.richtext`
/// at depth 0.** The editor itself — no history of its own, every
/// transaction written through, reloading when the section changes
/// underneath it, no formatting tool bar, a bounded height — is the module's
/// (see `TomRichTextEditor`). What this adds is what only a section knows:
///
/// - **The section is the stored text.** The editor reads it through
///   [WebworkBlocksCodec] and writes every change through
///   [WebworkBlocksCodec.storeDocumentInSection] — the D2 §2.3 mutation API —
///   so the inverse, the `updated` stamp, the dirty flag and the §8.2 event
///   are all produced where every other body write produces them, and an
///   embed block a change deleted takes its child slot with it.
/// - **One history, the document's.** The editor's undo and redo keys go to
///   the [WebworkContentViewContext.history] sink the shell binds — the same
///   call the icon bar, the shell's own Ctrl-Z and Forge's `forge.edit.undo`
///   make. With no sink bound they pass to the shell's binding.
/// - **The shell's single formatting group** (D6 §4) commands the editor
///   through the sink it registers ([WebworkContentViewContext.onRichTextBody]).
/// - **The D2 §4.1 block anchor** is the block the selection starts in when
///   the section carries its id; a block whose id the section does not carry
///   — a body written before ids were stamped — anchors nothing, because an
///   id that names nothing would quote as the empty string.
/// - **The embed** (D6 §3) renders the referenced section through the §3.7
///   frame at the host's depth, path and categories, and "Embed section…"
///   joins the "/" menu where there is a shell to run it.
///
/// The editor requires a bounded height, so it is built only where the
/// height is bounded — a tab and a D5 §5 merge pane — and the §3.7 frame,
/// the one host that hands a body an unbounded height, draws
/// [WebworkTextSectionBody] for a `text` section instead.
class WebworkDocumentEditor extends StatelessWidget {
  const WebworkDocumentEditor({super.key, required this.data});

  final WebworkContentViewContext data;

  static const _codec = WebworkBlocksCodec();

  /// The "/" menu the editor offers over [data]'s section: the editor's own
  /// entries, and "Embed section…" where there is a shell to run it and the
  /// body can be edited (D6 §3.2).
  @visibleForTesting
  static List<SelectionMenuItem> menuItemsFor(WebworkContentViewContext data) =>
      TomRichTextEditor.menuItemsFor(
        [
          TomScope.withScope(
            'tom_webwork_documents',
            () => webworkEmbedPlugin(data),
          ),
        ],
        editable: !data.readOnly,
      );

  @override
  Widget build(BuildContext context) {
    final data = this.data;
    final section = data.section;
    // The embed plugin under this package's scope, the editor under the
    // module's: each reads its texts and grades under its own package.
    final embed = TomScope.withScope(
      'tom_webwork_documents',
      () => webworkEmbedPlugin(data),
    );
    return TomScope.withScope(
      'tom_rich_text_editor',
      () => TomRichTextEditor(
        identity: section.id,
        read: () => _codec.documentFromSection(section),
        source: () => section.content,
        write: data.readOnly
            ? null
            : (document) {
                final changed = _codec.storeDocumentInSection(
                  section,
                  document,
                );
                if (changed) data.onChanged?.call();
                return changed;
              },
        readOnly: data.readOnly,
        plugins: [embed],
        onUndo: data.history == null ? null : () => data.history!.undo(),
        onRedo: data.history == null ? null : () => data.history!.redo(),
        onBlockSelected: (id) => data.onBlockSelected(
          id != null && webworkSectionHasBlock(section, id) ? id : null,
        ),
        onCommandSink: data.onRichTextBody,
        // The block the rendering opens on: an item focused from a card, or
        // the place a restored tab was left at (D4 §4.3).
        initialBlockId: data.focusBlockId,
      ),
    );
  }
}
