import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_rich_text_editor/appflowy.dart';
import 'package:tom_rich_text_editor/tom_rich_text_editor.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// The `webwork-embed` block as a plugin of the rich-text editor (D6 §3): the
/// node type [webworkEmbedBlockType], drawn by
/// [WebworkEmbedBlockComponentBuilder] at the host's depth, path and
/// categories, and — where there is a shell to run it and the body can be
/// edited — "Embed section…" in the "/" menu (D6 §3.2).
///
/// Constructed in this package's scope, which the menu entry reads its name
/// under.
TomRichTextBlockPlugin webworkEmbedPlugin(WebworkContentViewContext data) {
  final embed = data.onEmbedSection;
  return TomRichTextBlockPlugin(
    type: webworkEmbedBlockType,
    // The host's real depth, path and categories, as the read-only text body
    // passes them (D6 §3.1, D5 §6): a tab is depth 0, so an embed in it draws
    // at 1, and the tab's section already heads the path.
    builder: WebworkEmbedBlockComponentBuilder(
      configuration: standardBlockComponentConfiguration,
      scope: data.scope,
      hostDepth: data.depth,
      ancestors: data.ancestors,
      categories: data.categories,
    ),
    menuItems: [
      if (embed != null && !data.readOnly) webworkEmbedMenuItem(onEmbed: embed),
    ],
  );
}

/// Block component builder for the custom `webwork-embed` block
/// (Webwork strategy, section 2.3 C1, point s): registered under
/// [webworkEmbedBlockType] in the editor's `blockComponentBuilders`,
/// it renders the referenced section — of any type — inline through
/// Webwork's own frame ([WebworkSectionView]), scope-aware per strategy
/// section 3.7, whose body comes from the one content-view registry.
class WebworkEmbedBlockComponentBuilder extends BlockComponentBuilder {
  WebworkEmbedBlockComponentBuilder({
    super.configuration,
    required this.scope,
    required this.hostDepth,
    this.ancestors = const {},
    this.categories = const {},
  });

  /// Registry, resolver and rooting document for the embedded render.
  final WebworkRenderScope scope;

  /// The strategy section 3.7 depth of the hosting section —
  /// `WebworkContentViewContext.depth`, 0 in a tab. Embedded sections render
  /// one level below it (D5 §6).
  final int hostDepth;

  /// The section ids on the host's rendering path, the host included — D5
  /// §6's cycle guard, carried into the embed as the text body carries it.
  final Set<String> ancestors;

  /// The host path's effective categories (D6 §5): an embedded section renders
  /// under them, not under its own document's path.
  final Set<String> categories;

  @override
  BlockComponentWidget build(BlockComponentContext blockComponentContext) {
    final node = blockComponentContext.node;
    return WebworkEmbedBlockComponentWidget(
      key: node.key,
      node: node,
      configuration: configuration,
      scope: scope,
      hostDepth: hostDepth,
      ancestors: ancestors,
      categories: categories,
      showActions: showActions(node),
      actionBuilder: (context, state) => actionBuilder(
        blockComponentContext,
        state,
      ),
      actionTrailingBuilder: (context, state) => actionTrailingBuilder(
        blockComponentContext,
        state,
      ),
    );
  }

  /// Every `webwork_embed` node is this builder's, whatever its `ref` holds.
  ///
  /// D6 §3.1: a node whose `ref` is missing or malformed renders as the D5
  /// §3.3 placeholder, which [WebworkEmbedView] draws. Refusing it here would
  /// hand it to the editor package's generic placeholder, which says nothing
  /// about what is wrong.
  @override
  BlockComponentValidate get validate =>
      (node) => node.type == webworkEmbedBlockType;
}

class WebworkEmbedBlockComponentWidget extends BlockComponentStatefulWidget {
  const WebworkEmbedBlockComponentWidget({
    super.key,
    required super.node,
    super.showActions,
    super.actionBuilder,
    super.actionTrailingBuilder,
    super.configuration = const BlockComponentConfiguration(),
    required this.scope,
    required this.hostDepth,
    this.ancestors = const {},
    this.categories = const {},
  });

  final WebworkRenderScope scope;
  final int hostDepth;
  final Set<String> ancestors;
  final Set<String> categories;

  @override
  State<WebworkEmbedBlockComponentWidget> createState() =>
      _WebworkEmbedBlockComponentWidgetState();
}

class _WebworkEmbedBlockComponentWidgetState
    extends State<WebworkEmbedBlockComponentWidget>
    with SelectableMixin, BlockComponentConfigurable {
  @override
  BlockComponentConfiguration get configuration => widget.configuration;

  @override
  Node get node => widget.node;

  final _embedKey = GlobalKey();

  RenderBox? get _renderBox => context.findRenderObject() as RenderBox?;

  @override
  Widget build(BuildContext context) {
    // Whatever is stored, as a string: a missing or malformed `ref` is the
    // view's placeholder to draw, never a cast that throws during build.
    final raw = node.attributes[webworkEmbedRefKey];
    Widget child = WebworkEmbedView(
      refString: raw is String ? raw : (raw?.toString() ?? ''),
      scope: widget.scope,
      depth: widget.hostDepth + 1,
      ancestors: widget.ancestors,
      inheritedCategories: widget.categories,
    );

    // The full width of the editor column, whatever the embedded body's own
    // width: AppFlowy centres a block narrower than its column, so a frame
    // whose body is narrow (a password's projection, an empty container)
    // started mid-pane while a wide one started at the text column.
    // The frame's own column is start-aligned inside this.
    child = Padding(
      key: _embedKey,
      padding: padding,
      child: SizedBox(width: double.infinity, child: child),
    );

    if (widget.showActions && widget.actionBuilder != null) {
      child = BlockComponentActionWrapper(
        node: node,
        actionBuilder: widget.actionBuilder!,
        actionTrailingBuilder: widget.actionTrailingBuilder,
        child: child,
      );
    }

    return child;
  }

  // ── SelectableMixin (block-level selection, cursor covers the block) ──────

  @override
  Position start() => Position(path: widget.node.path, offset: 0);

  @override
  Position end() => Position(path: widget.node.path, offset: 1);

  @override
  Position getPositionInOffset(Offset start) => end();

  @override
  bool get shouldCursorBlink => false;

  @override
  CursorStyle get cursorStyle => CursorStyle.cover;

  @override
  Rect getBlockRect({bool shiftWithBaseOffset = false}) {
    return getRectsInSelection(Selection.invalid()).first;
  }

  @override
  Rect? getCursorRectInPosition(
    Position position, {
    bool shiftWithBaseOffset = false,
  }) {
    if (_renderBox == null) {
      return null;
    }
    return getRectsInSelection(
      Selection.collapsed(position),
      shiftWithBaseOffset: shiftWithBaseOffset,
    ).firstOrNull;
  }

  @override
  List<Rect> getRectsInSelection(
    Selection selection, {
    bool shiftWithBaseOffset = false,
  }) {
    if (_renderBox == null) {
      return [];
    }
    final parentBox = context.findRenderObject();
    final embedBox = _embedKey.currentContext?.findRenderObject();
    if (parentBox is RenderBox && embedBox is RenderBox) {
      return [
        (shiftWithBaseOffset
                ? embedBox.localToGlobal(Offset.zero, ancestor: parentBox)
                : Offset.zero) &
            embedBox.size,
      ];
    }
    return [Offset.zero & _renderBox!.size];
  }

  @override
  Selection getSelectionInRange(Offset start, Offset end) => Selection.single(
        path: widget.node.path,
        startOffset: 0,
        endOffset: 1,
      );

  @override
  Offset localToGlobal(Offset offset, {bool shiftWithBaseOffset = false}) =>
      _renderBox!.localToGlobal(offset);

  @override
  TextDirection textDirection() => TextDirection.ltr;
}

/// Selection-menu ("/") item that embeds a section (D6 §3.2).
///
/// It inserts nothing itself. [onEmbed] is the shell's flow — the section
/// picker, the cycle check and core's one write of the child slot and the
/// block together — and is handed the id of the **top-level** block the caret
/// is in, after which the embed is placed. A caret inside a nested list item
/// names the list item's outermost ancestor: an embed is a block of the body,
/// and the body's blocks are what core positions among.
///
/// The editor sees the embed when the section changes underneath it, as it
/// sees any write it did not make.
///
/// Its name is the text `embed.embedSectionMessage`, read under the scope the
/// entry is made in — this package's — when the menu shows it.
SelectionMenuItem webworkEmbedMenuItem({
  required Future<void> Function(String? afterBlockId) onEmbed,
}) {
  final texts = TomTexts(TomScope.current);
  return SelectionMenuItem(
    getName: () => texts.text('embed.embedSectionMessage.text'),
    icon: (editorState, isSelected, style) => const Icon(Icons.link, size: 18),
    keywords: ['embed', 'webwork', 'section', 'ref'],
    handler: (editorState, menuService, context) {
      final selection = editorState.selection;
      final block = selection == null || selection.start.path.isEmpty
          ? null
          : editorState.document.nodeAtPath([selection.start.path.first]);
      menuService.dismiss();
      unawaited(onEmbed(block?.id));
    },
  );
}
