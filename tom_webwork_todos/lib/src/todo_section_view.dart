/// The C3 checklist editor (D8 §4): `tom_todo_ui`'s [TomTodoChecklist]
/// bound to a todo section.
///
/// The checklist — rows, statuses, Enter inserts, the done group, delete,
/// selecting — is the module's and edits a plain list of items. This binding
/// reads the list from the section body and writes each edit back through
/// [WebworkTodoCodec.storeListInSection], so the open document and every
/// cross-cutting index (the D8 §3.3 `WebworkItemIndex`, D5 print, search) see
/// the body the editor sees; there is no second model of the list. What is
/// Webwork's stays here: promotion (D8 §3.4), what else in the document names
/// a todo, the todos a dependency may name, and moving and copying between
/// lists, boards and todo files (D36 §10).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:uuid/uuid.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';
import 'package:tom_ui_support/tom_ui_support.dart';

import 'agent_offers.dart';
import 'promote_flow.dart';
import 'todo_references.dart';
import 'todo_transfer_ui.dart';

/// A todo section's checklist.
class WebworkTodoSectionView extends StatefulWidget {
  const WebworkTodoSectionView({
    super.key,
    required this.section,
    this.readOnly = false,
    this.onChanged,
    this.newSectionId,
    this.onBlockSelected,
    this.focusItemId,
    this.author,
  });

  final WebworkSection section;

  /// The item the checklist opens on (D8 §7.2: the board overlay for an item
  /// card shows the owning section "with the item focused"), or null.
  final String? focusItemId;

  /// Who this editor's edits are made as (D3 §1.2 identity, through
  /// `TomIdentity.attributionOf`), or null when no identity is set (D8 §2.1).
  final String? author;

  /// D5 §5 renders base/ours/theirs through this same builder: no checkbox,
  /// no editable title, no reorder handle.
  final bool readOnly;

  /// Called after every applied mutation; the shell marks the document dirty.
  final VoidCallback? onChanged;

  /// Reports the focused row as a D2 §4.1 block anchor, or clears it — the
  /// todo item's id, which `webworkSectionPlainText` resolves against
  /// `content.items`.
  final ValueChanged<String?>? onBlockSelected;

  /// Mints the UUID for a D8 §3.4 promotion's new section; production leaves it
  /// null and gets a v4.
  final String Function()? newSectionId;

  @override
  State<WebworkTodoSectionView> createState() => _WebworkTodoSectionViewState();
}

class _WebworkTodoSectionViewState extends State<WebworkTodoSectionView>
    implements TomTodoChecklistTransfer {
  static const _codec = WebworkTodoCodec();

  WebworkTodoList get _list => _codec.listFromSection(widget.section);

  /// Applies [edit] to the section's list as one D2 §2.3 write. The inverse
  /// reaches the document's recorder on its own; the write owns the
  /// `updated` stamp.
  void _apply(TomChecklistEdit edit) {
    if (widget.readOnly) return;
    final list = _list;
    edit.applyTo(list.items);
    final undo = _codec.storeListInSection(
      widget.section,
      list,
      label: ForgeText.literal(edit.label),
    );
    // Null means the edit produced the body that was already there.
    if (undo == null) return;
    widget.onChanged?.call();
    setState(() {});
  }

  /// D8 §3.4: promote [item] into its own section (D5 §2 extraction).
  Future<void> _promote(TomItem item) async {
    await runWebworkPromoteTodoItems(
      context,
      host: widget.section,
      itemIds: [item.id],
      onChanged: widget.onChanged,
      newSectionId: widget.newSectionId,
    );
    if (mounted) setState(() {});
  }

  // ── moving and copying (D36 §10) ───────────────────────────────────────

  WebworkTodoTransferSource get _source =>
      WebworkTodoTransferSource.section(widget.section);

  List<TomItem> _todos(List<String> ids) => [
    for (final t in _list.items)
      if (ids.contains(t.id)) t,
  ];

  /// [ids] as a move out of this section, with what it would leave behind.
  WebworkTodoTransfer _moveOf(List<String> ids, {VoidCallback? movedOut}) {
    final items = _list.items;
    final moved = _todos(ids);
    final document = widget.section.document;
    return WebworkTodoTransfer(todos: moved, source: _source).asMove(
      links: webworkTodoTransferLinks(moved: moved, remaining: items),
      pins: document == null
          ? const []
          : webworkTodoTransferPins(document, widget.section.id, ids.toSet()),
      removeFromSource: movedOut,
    );
  }

  @override
  Future<void> copy(List<String> ids) => WebworkTodoClipboard.instance.put(
    WebworkTodoTransfer(todos: _todos(ids), source: _source),
  );

  @override
  Future<void> cut(List<String> ids) =>
      WebworkTodoClipboard.instance.put(_moveOf(ids));

  @override
  Future<void> paste({String? after}) async {
    final transfer = await WebworkTodoClipboard.instance.read();
    if (!mounted) return;
    if (transfer == null) {
      tomShowNotice(
        ScaffoldMessenger.maybeOf(context),
        kind: 'todo-clipboard',
        message: 'The clipboard holds no todos.',
      );
      return;
    }
    if (await _receive(transfer, after: after)) {
      WebworkTodoClipboard.instance.pasted();
    }
  }

  @override
  Widget dragHandle({
    required List<String> ids,
    required String label,
    required VoidCallback movedOut,
  }) => WebworkTodoDragHandle(
    key: Key('webwork-todo-drag-${ids.first}'),
    transfer: () => _moveOf(ids, movedOut: movedOut),
    label: label,
  );

  @override
  Widget dropZone({required Widget child, required String? Function() after}) =>
      WebworkTodoDropZone(
        key: Key('webwork-todo-drop-${widget.section.id}'),
        onDrop: (transfer, copy) {
          // Within one list — or from a board card of this list — a plain drag
          // is not a move: the todo is already here. Only a copy lands.
          if (transfer.source.sectionId == widget.section.id && !copy) return;
          unawaited(
            _receive(copy ? transfer.asCopy() : transfer, after: after()),
          );
        },
        child: child,
      );

  /// Puts [transfer]'s todos into this section after [after], once the user
  /// confirmed: one history entry here, and for a dragged move one in the
  /// source as well. Answers whether it landed.
  Future<bool> _receive(WebworkTodoTransfer transfer, {String? after}) async {
    final existing = {for (final t in _list.items) t.id};
    final landed = webworkTodosIntoSection(
      transfer,
      existingIds: existing,
      newId: () => const Uuid().v4(),
    );
    final choice = await showWebworkTodoTransferDialog(
      context,
      transfer: transfer,
      move: transfer.isMove,
      target: _source.label,
      ids: (_, _) => [for (final t in landed) t.id],
    );
    if (choice == null || !mounted) return false;
    final n = landed.length;
    final words =
        '${transfer.isMove ? 'Move' : 'Copy'} '
        '${n == 1 ? 'todo' : '$n todos'} in';
    webworkInsertTodosIntoSection(
      widget.section,
      landed,
      after: after,
      label: ForgeText.literal(words),
    );
    transfer.removeFromSource?.call();
    widget.onChanged?.call();
    setState(() {});
    return true;
  }

  // ── build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) => TomScope.withScope(
    // Constructed under its package name, where the roots mount its texts.
    'tom_todo_ui',
    () => TomTodoChecklist(
      key: Key('webwork-todo-checklist-${widget.section.id}'),
      items: _list.items,
      onEdit: _apply,
      readOnly: widget.readOnly,
      author: widget.author,
      focusItemId: widget.focusItemId,
      onItemFocused: widget.onBlockSelected,
      candidates: () => webworkTodoCandidates(widget.section.document),
      referrersOf: (id) => webworkTodoItemReferences(widget.section, id),
      onPromote: _promote,
      transfer: this,
      agentOffers: webworkTodoAgentOffers(context, widget.section.document),
    ),
  );
}
