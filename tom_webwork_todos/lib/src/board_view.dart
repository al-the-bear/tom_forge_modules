/// The C4 board editor (D8 §7): `tom_board_ui`'s [TomBoardView], hosted over
/// a `kanban` section.
///
/// The board widget — the columns, the cards, drag and menu moves, column
/// management and its dialogs — is the module's. What this host adds is what
/// is Webwork's: the projection over the document's sections
/// ([webworkBoardProjection], recomputed on every build, which is what makes a
/// relative `due` window and a condition-directed drop both correct without a
/// refresh step, D8 §6); the board body written back through the D2 §2.3
/// mutation API; a condition-directed drop applied through the D8 §3.3
/// write-through as one undo entry; the §7.2 overlay, promotion and details;
/// moving and copying todos (D36 §10); and the D12 §3.3 card focus.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';
import 'package:uuid/uuid.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';
import 'package:tom_ui_support/tom_ui_support.dart';

import 'agent_offers.dart';
import 'promote_flow.dart';
import 'todo_transfer_ui.dart';
import 'package:tom_board/tom_board.dart';
import 'package:tom_board_ui/tom_board_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;

/// What a drag carries: the card, plus the column it came from and the
/// board it belongs to.
///
/// A **transfer** as well (D36 §10): an item card stored in a C3 section's
/// body carries that todo, so dropping it on a section or a todo file moves
/// or copies it. A section card and an anchored todo carry none — the first
/// is not a todo, the second lives in the folder's collaboration store — and
/// every list refuses a transfer with nothing in it.
class _CardDrag extends WebworkTodoTransfer implements BoardCardDrag {
  _CardDrag(
    this.card,
    this.fromColumn, {
    this.owner,
    WebworkTodoTransferSource? source,
    super.links,
    super.pins,
    super.removeFromSource,
  }) : super(
         todos: _transferable(card) ? [card.item!] : const [],
         source:
             source ??
             (card.section == null
                 ? const WebworkTodoTransferSource(
                     kind: WebworkTodoTransferSourceKind.board,
                     label: 'a board',
                   )
                 : WebworkTodoTransferSource.section(
                     card.section!,
                     board: true,
                   )),
         isMove: true,
       );

  @override
  final BoardCard card;

  @override
  final int fromColumn;

  @override
  final Object? owner;

  static bool _transferable(BoardCard card) =>
      card.kind == BoardCardKind.item &&
      card.source == WebworkIndexSource.section &&
      card.item != null &&
      card.section != null;
}

/// The kanban board editor.
///
/// **It reports no D2 §4.1 block selection, and takes no reporter** — by
/// decision, not by omission. A card is a todo that lives in another section
/// (a C3 body) or in the D11 store; the board owns its columns and, in a manual
/// column, references *to* those todos. So a selected card already has an
/// anchor — D8 §5.4's `#<section>!<item>` — and it names the todo's section,
/// which the shell's tab wiring cannot express (a report from a tab names the
/// tab's own section). A comment about a card is written from the todo's own
/// editor, which is also where D8 §7.2 puts every edit of one.
/// `webworkSectionHasBlock` answers false for a `kanban` section for the same
/// reason, so even a reporter here would have nothing it was allowed to say.
class WebworkBoardView extends StatefulWidget {
  const WebworkBoardView({
    super.key,
    required this.document,
    required this.section,
    required this.scope,
    this.annotations,
    this.itemIndex,
    this.author = TomIdentity.unknownAuthorId,
    this.readOnly = false,
    this.today,
    this.onChanged,
    this.newSectionId,
    this.onActionFocus,
    this.onContextMenu,
    this.onReceiveTodos,
    this.transferSource,
  });

  /// D36 §10: how a dragged or copied card names where its todo came from;
  /// null names the card's C3 section. The todo-file board names its file,
  /// so a card dropped back on the same file's list is recognised as
  /// already there.
  final WebworkTodoTransferSource Function(WebworkSection section)?
  transferSource;

  /// D36 §10: where todos dropped or pasted on the board go, for a host whose
  /// todos are not C3 sections of [document] — the todo-file board, whose
  /// todos land in its file by the file's id rule. Null puts them in a C3
  /// section of [document] the user picks. Answers whether they landed.
  final Future<bool> Function(WebworkTodoTransfer transfer)? onReceiveTodos;

  final WebworkDocument document;

  /// The folder's D11 store, so the board can project — and edit — the
  /// collaboration todos anchored on this document's sections as well as the
  /// ones in section bodies.
  ///
  /// The **same** store reaches the projection and the index, which is what
  /// makes a drop on an anchored card work: the projection is what put the card
  /// on the board, and the index is what routes the write back to the store it
  /// came from. Passing it to one and not the other would produce cards that
  /// cannot be dropped.
  final TomAnnotationStore? annotations;

  /// The D8 §3.3 index a drop routes its write through — the shell's
  /// **converged** one for this document (`WebworkSectionEditorHost.itemIndexFor`), so
  /// the board and the Boards area read one index and cannot give two answers
  /// about one todo (seam S5).
  ///
  /// Null where there is no shell to hold one — a board rendered on its own,
  /// or in a test — and then a drop builds one over [document] and
  /// [annotations], which is the same answer at the cost of parsing every
  /// todo body once per gesture. It must be converged when supplied: a stale
  /// index would route a drop to a section the todo has left, which is why
  /// `byId` is checked before the write.
  final WebworkItemIndex? itemIndex;

  /// Who a write to an **anchored** todo is attributed to (D11 §1.2).
  ///
  /// Beside [annotations] for the reason the two are a pair: a drop on an
  /// anchored card stamps the item's `updated` and `edited_by`, and D11 §7.2
  /// merges on the stamp with `edited_by` as the human-readable answer to
  /// *who*. A board given the store and not the author writes an edit nobody
  /// can be attributed with.
  ///
  /// Unused for a **section** card, whose write is a body mutation of the
  /// document — the same asymmetry the card's `WebworkIndexSource` exists
  /// for.
  final String author;

  /// The `kanban` section holding the board body.
  final WebworkSection section;

  /// Resolves `$ref`s for the D8 §7.2 overlay editor.
  final WebworkRenderScope scope;

  final bool readOnly;

  /// The height the columns take where nothing bounds the board (D6 §1):
  /// [TomBoardView]'s, which the board view draws.
  @visibleForTesting
  static const double embeddedHeight = TomBoardView.embeddedHeight;

  /// Fixes the reference date for relative `due` windows; defaults to today.
  final DateTime? today;

  final VoidCallback? onChanged;

  /// Mints the UUID for a D8 §3.4 promotion's new section — injected for the
  /// reason `WebworkTodoSectionView.newSectionId` is.
  final String Function()? newSectionId;

  /// Reports the card the user is on to the D12 §3.3 action table, with the
  /// `webwork.board.moveCard` this board performs for it — or withdraws the
  /// report with null. `WebworkContentViewContext.onActionFocus`.
  final ValueChanged<WebworkBodyFocus?>? onActionFocus;

  /// A host that draws the card's context menu (D12 §3.3), given the card
  /// and the position — or null, and the board draws it itself.
  /// `WebworkContentViewContext.onContextMenu`.
  final WebworkBodyContextMenu? onContextMenu;

  @override
  State<WebworkBoardView> createState() => _WebworkBoardViewState();
}

class _WebworkBoardViewState extends State<WebworkBoardView> {
  static const _boardCodec = WebworkBoardCodec();

  /// The non-drag move of the board widget, for the D12 §3.3 card focus.
  final TomBoardController _board = TomBoardController();

  /// The board widget a drag of this board names as its owner, so the outer
  /// drop zone leaves this board's own cards to its columns.
  Object? _boardOwner;

  @override
  void dispose() {
    // A card focus names this board; it does not outlive it.
    widget.onActionFocus?.call(null);
    super.dispose();
  }

  /// Writes the board body back through the D2 §2.3 mutation API.
  ///
  /// Board-shape edits (columns, pinning) live in the kanban section; **item**
  /// edits do not — see [_applyDrop]. The write's inverse reaches the
  /// document's recorder on its own; nothing is returned, because a second
  /// handle on the same reversal is the parallel mechanism seam S8 forbids.
  ///
  /// [notify] exists for the one caller that is inside a group: a grouped write
  /// must not announce a change of its own half-way through the gesture, since
  /// the group has not finished happening yet.
  void _mutateBoard(
    String label,
    void Function(Board board) mutate, {
    bool notify = true,
  }) {
    if (widget.readOnly) return;
    // Resolved as the projection resolves it, so an edit that names a card's
    // anchor finds the pin the card came from.
    final board = webworkResolvedBoard(
      document: widget.document,
      boardSection: widget.section,
      annotations: widget.annotations,
      documents: widget.scope.documents,
    );
    mutate(board);
    final undo = _boardCodec.storeBoardInSection(
      widget.section,
      board,
      label: ForgeText.literal(label),
    );
    if (undo == null) return;
    if (notify) widget.onChanged?.call();
    setState(() {});
  }

  /// The sections the board projects over (D8 §6.1).
  Map<String, WebworkSection> get _scope => webworkBoardScope(
    document: widget.document,
    boardSection: widget.section,
    documents: widget.scope.documents,
  );

  // ── moving and copying todos (D36 §10) ─────────────────────────────────

  /// A drag of [card] from [column]: the board's own card drag, and for a
  /// body item a move of its todo as well.
  _CardDrag _dragOf(BoardCard card, int column, Object owner) {
    _boardOwner = owner;
    final section = card.section;
    final item = card.item;
    if (!_CardDrag._transferable(card) || section == null || item == null) {
      return _CardDrag(card, column, owner: owner);
    }
    const codec = WebworkTodoCodec();
    final items = codec.listFromSection(section).items;
    return _CardDrag(
      card,
      column,
      owner: owner,
      source: widget.transferSource?.call(section),
      links: webworkTodoTransferLinks(
        moved: items.where((t) => t.id == item.id),
        remaining: items,
      ),
      pins: webworkTodoTransferPins(widget.document, section.id, {item.id}),
      removeFromSource: () => _removeItem(section, item.id),
    );
  }

  void _removeItem(WebworkSection section, String itemId) {
    if (!mounted) return;
    webworkRemoveTodosFromSection(
      section,
      {itemId},
      label: const ForgeText(
        'tom_webwork_todos.undo.moveTodoOutText.label',
        'Move todo out',
      ),
    );
    widget.onChanged?.call();
    setState(() {});
  }

  /// The C3 sections of this board's document, the places a todo dropped
  /// or pasted on the board can go.
  List<(String, String)> get _todoSections => [
    for (final s in widget.document.sections.values)
      if (s.type == WebworkBodyKind.list) (s.id, s.headline),
  ];

  Future<void> _copyCard(
    BoardCard card,
    int column, {
    required bool cut,
  }) async {
    if (!_CardDrag._transferable(card)) return;
    final drag = _dragOf(card, column, _boardOwner ?? this);
    await WebworkTodoClipboard.instance.put(
      cut ? drag.asMove(links: drag.links, pins: drag.pins) : drag.asCopy(),
    );
    if (cut && mounted) _removeItem(card.section!, card.item!.id);
  }

  Future<void> _paste() async {
    final transfer = await WebworkTodoClipboard.instance.read();
    if (!mounted) return;
    if (transfer == null) {
      _refuse('The clipboard holds no todos.');
      return;
    }
    if (await _receive(transfer)) WebworkTodoClipboard.instance.pasted();
  }

  /// Puts [transfer]'s todos into a C3 section of this board's document the
  /// user picks in the confirmation (D36 §10.1: a board shows todos, it does
  /// not hold them).
  Future<bool> _receive(WebworkTodoTransfer transfer) async {
    if (widget.onReceiveTodos case final receive?) {
      final landed = await receive(transfer);
      if (landed && mounted) setState(() {});
      return landed;
    }
    final sections = _todoSections;
    if (sections.isEmpty) {
      _refuse(
        'This document has no todo list to put the todos in. Add a todo '
        'section first.',
      );
      return false;
    }
    List<TomItem> landed(String? sectionId) {
      final section = widget.document.sections[sectionId ?? sections.first.$1]!;
      const codec = WebworkTodoCodec();
      return webworkTodosIntoSection(
        transfer,
        existingIds: {
          for (final t in codec.listFromSection(section).items) t.id,
        },
        newId: () => const Uuid().v4(),
      );
    }

    final choice = await showWebworkTodoTransferDialog(
      context,
      transfer: transfer,
      move: transfer.isMove,
      target: 'a list of this board',
      ids: (_, sectionId) => [for (final t in landed(sectionId)) t.id],
      sections: sections,
    );
    if (choice == null || !mounted) return false;
    final section =
        widget.document.sections[choice.sectionId ?? sections.first.$1]!;
    final todos = landed(section.id);
    final words =
        '${transfer.isMove ? 'Move' : 'Copy'} '
        '${todos.length == 1 ? 'todo' : '${todos.length} todos'} in';
    webworkInsertTodosIntoSection(
      section,
      todos,
      label: ForgeText.literal(words),
    );
    transfer.removeFromSource?.call();
    widget.onChanged?.call();
    setState(() {});
    return true;
  }

  // ── D8 §7.1 condition-directed drop ─────────────────────────────────────

  /// Why a condition-directed drop of [card] cannot be applied here, before it
  /// is planned; null lets it through.
  String? _refuseConditionDrop(BoardCard card) {
    final section = card.section;
    if (section == null || section.document == null) {
      return 'The card\'s section is no longer in this document.';
    }
    if (!identical(section.document, widget.document)) {
      // A transcluded section (D8 §6.1) is part of what the board shows, and
      // its items are cards — but its writes belong to its own document's
      // history, and a drop is one gesture with one undo entry here. Edited
      // where it lives instead, which the overlay offers.
      return '“${card.title}” lives in another document that this one '
          'transcludes; change it there. Pinning it into a manual column '
          'works here.';
    }
    return null;
  }

  /// Applies a condition-directed drop (D8 §7.1) the board planned: the derived
  /// facet edit on the **item**, and the un-pin from every manual column, as
  /// one group.
  Future<void> _applyDrop(
    BoardCard card,
    int target,
    BoardDropPlan plan,
  ) async {
    if (widget.readOnly) return;
    final column = _boardCodec.boardFromSection(widget.section).columns[target];

    // The facet edit goes through the D8 §3.3 write-through, not straight into
    // the body: a todo has **one** write path, and only the index knows whether
    // the item behind a card lives in a section body or in the folder's
    // collaboration file. A drop and a checklist row therefore cannot drift.
    final index =
        widget.itemIndex ??
        WebworkItemIndex.build(
          sections: widget.document.sections.values.toList(),
          annotations: widget.annotations,
          author: widget.author,
        );
    if (index.byId(card.itemId!) == null) {
      _refuse('The card\'s item is no longer in its section.');
      return;
    }

    // Two sections change: the item's own section (the facet edit) and the
    // board's (the un-pin). One gesture, so **one** undo entry — undoing a drop
    // must not be able to leave the card unpinned with its facets restored.
    //
    // Run inside the document's own async group: both writes go through the
    // D2 §2.3 API, so each reaches the recorder as it lands, and a group the
    // document holds is the only form the undo stack can observe. The D28
    // sync loop, the one async mutator in wave 1, never touches a live
    // document (`webworkMergeDocuments` returns a new object), so nothing
    // unrelated joins the group meanwhile.
    //
    // An anchored card's facet edit lands in the folder's annotation store,
    // which is not a document mutation and so cannot join the document group.
    // It joins the **history** instead: the document's recorder is the undo
    // stack, both kinds of write are recorded on it, and a group opened there
    // commits them as one entry (D2 §7).
    const label = ForgeText(
      'tom_webwork_todos.undo.moveCardText.label',
      'Move card',
    );
    final history = widget.document.recorder;
    TomAnnotationEdit? stored;

    Future<void> gesture() => widget.document.runGroupAsync(label, () async {
      // Null when the derived facets were already the card's. The un-pin
      // below still runs: a card pinned into a manual column and dropped onto
      // its own condition column is asking to be un-pinned. A drop into a
      // `status: completed` column completes the todo as the board's author
      // (D8 §2.1); one that leaves it reopens it.
      final edit = await index.apply(
        card.itemId!,
        (draft) => plan.applyTo(
          draft,
          on: DateTime.now(),
          by: TomIdentity.attributionOf(widget.author),
        ),
        label: label,
      );
      if (edit is WebworkCollaborationTodoEdit) {
        stored = edit.annotationEdit;
        history?.recordAnnotation(stored!);
      }
      if (!mounted) return;
      _mutateBoard('Unpin card', (b) {
        for (final c in b.columns) {
          if (c.manual) c.order.remove(card.anchor);
        }
      }, notify: false);
    });

    try {
      await (history == null ? gesture() : history.group(label, gesture));
    } catch (error) {
      // The document group rolled itself back, so nothing of the gesture is
      // left in the document. An annotation write that landed before the
      // failure stays, and the message says so rather than implying a clean
      // refusal.
      if (mounted) {
        await _explain(
          title: 'The card was not moved',
          message:
              'Moving “${card.item!.headline}” to “${column.name}” failed: '
              '$error.\n\n'
              '${stored == null ? 'Nothing was changed.' : 'The task itself '
                        'was updated in the shared annotations before the failure '
                        'and keeps its new value; the board was left as it was. '
                        'Undo reverses the task.'}',
        );
        if (mounted) setState(() {});
      }
      return;
    }

    // Delivery is a second question (D11 §7.3): the annotation changed here
    // whether or not the change reached the backend.
    final written = stored;
    if (written != null) {
      try {
        await written.store.flush();
      } catch (error) {
        if (mounted) {
          await _explain(
            title: 'Moved here, not yet shared',
            message:
                '“${card.item!.headline}” was moved to “${column.name}” on '
                'this device, and the change could not be sent to the shared '
                'annotations of ${written.store.scope.folder}: $error.\n\n'
                'Other people will not see the move until it is delivered. '
                'It is kept and will be sent again when the backend can be '
                'reached.',
          );
        }
      }
    }
    if (!mounted) return;

    // Announced once, for the whole gesture, even when the document recorded
    // nothing: the item write may have gone to the annotation store, which
    // the document's dirty flag does not cover.
    widget.onChanged?.call();
    setState(() {});
  }

  /// Promotes [card]'s item out of [section] (D8 §3.4), closing the overlay so
  /// the board re-projects against a list the item has left.
  Future<void> _promoteCard(BoardCard card, WebworkSection section) async {
    Navigator.pop(context);
    await runWebworkPromoteTodoItems(
      context,
      host: section,
      itemIds: [card.itemId!],
      onChanged: widget.onChanged,
      newSectionId: widget.newSectionId,
    );
    if (mounted) setState(() {});
  }

  /// Opens the details editor (D8 §4) for [card]'s todo and writes what it
  /// returns through the D8 §3.3 write-through — the one write path that knows
  /// whether the todo lives in a section body or in the folder's
  /// collaboration file, so a body item and an anchored todo are edited alike
  /// and either is one undo entry.
  Future<void> _editCardDetails(BoardCard card) async {
    Navigator.pop(context);
    final index =
        widget.itemIndex ??
        WebworkItemIndex.build(
          sections: widget.document.sections.values.toList(),
          annotations: widget.annotations,
          author: widget.author,
        );
    final entry = index.byId(card.itemId!);
    if (entry == null) {
      _refuse('The card\'s item is no longer in its section.');
      return;
    }
    final edited = await showTomTodoDetails(
      context,
      agentOffers: webworkTodoAgentOffers(context, widget.document)(),
      todo: entry.payload,
      candidates: [
        for (final e in index.entries)
          TomTodoCandidate(
            id: e.payload.id,
            title: e.payload.headline.isEmpty
                ? '(untitled)'
                : e.payload.headline,
            where: widget.document.sections[e.ownerId]?.headline ?? '',
          ),
      ],
      author: TomIdentity.attributionOf(widget.author),
    );
    if (edited == null || !mounted) return;
    try {
      final edit = await index.apply(
        card.itemId!,
        (draft) => tomCopyTodoDetails(edited, draft),
        label: const ForgeText(
          'tom_webwork_todos.undo.editTodoDetailsText.label',
          'Edit todo details',
        ),
      );
      // An anchored todo's write lands in the annotation store, which the
      // document's recorder does not see on its own; recording it there is
      // what puts it in the same history as every other edit (D2 §7).
      final history = widget.document.recorder;
      if (edit is WebworkCollaborationTodoEdit) {
        history?.recordAnnotation(edit.annotationEdit);
      }
    } on Object catch (error) {
      if (!mounted) return;
      await _explain(
        title: 'The todo was not changed',
        message:
            'Saving the details of "${entry.payload.headline}" failed: '
            '$error',
      );
      return;
    }
    widget.onChanged?.call();
    if (mounted) setState(() {});
  }

  /// A failure, as a dialog: what was attempted, why it failed and what it
  /// left behind. A notice is for a refusal the user caused and can read in
  /// passing; this is for something they have to know happened.
  Future<void> _explain({required String title, required String message}) =>
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          key: const Key('webwork-board-failure'),
          scrollable: true,
          title: Text(title),
          content: Text(message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );

  void _refuse(String reason) {
    tomShowNotice(
      ScaffoldMessenger.maybeOf(context),
      kind: 'board-refused',
      message: reason,
    );
  }

  // ── the condition editor's rows and the pin picker ──────────────────────

  /// The D8 §5.2 grammar's facets as the condition editor's rows.
  static final List<TomBoardFacetRow> _facetRows = [
    // `type` names item types (D1 §3.1 field 2), the stored ones and
    // those computed from a membership or an extension alike.
    TomBoardFacetRow(
      facet: WebworkMatchKey.type,
      label: 'Item type',
      choices: [for (final type in TomItemType.values) type.wire],
    ),
    const TomBoardFacetRow(
      facet: WebworkMatchKey.category,
      label: 'Category',
      freeText: true,
    ),
    TomBoardFacetRow(
      facet: WebworkMatchKey.status,
      label: 'Status',
      choices: [for (final status in TomTodoStatus.values) status.wire],
    ),
    TomBoardFacetRow(
      facet: WebworkMatchKey.priority,
      label: 'Priority',
      choices: [for (final priority in TomTodoPriority.values) priority.wire],
    ),
    const TomBoardFacetRow(facet: WebworkMatchKey.due, label: 'Due'),
    TomBoardFacetRow(
      facet: WebworkMatchKey.tag,
      label: 'Tag',
      freeText: true,
      display: (tag) => '#$tag',
    ),
  ];

  /// What the condition editor offers beside a row's choices: the effective
  /// categories of the board's scope — each with its ancestors, since
  /// `category:` expands (D2 §3.2) and `docs` is a meaningful condition when
  /// only `docs/api` is assigned — and the tags its todo items carry.
  Map<String, Set<String>> _knownValues() {
    const resolver = WebworkCategoryResolver();
    const todoCodec = WebworkTodoCodec();
    final effective = <WebworkDocument, Map<String, Set<String>>>{};
    final categories = <String>{};
    final tags = <String>{};
    for (final section in _scope.values) {
      final owner = section.document ?? widget.document;
      final paths =
          (effective[owner] ??= resolver.effectiveByPrimaryPath(
            owner,
            documentDefaults: widget.scope.categoryDefaults,
          ))[section.id] ??
          const <String>{};
      for (final path in paths) {
        final parts = path.split('/');
        for (var i = 1; i <= parts.length; i++) {
          categories.add(parts.take(i).join('/'));
        }
      }
      if (section.type == WebworkBodyKind.list) {
        for (final item in todoCodec.listFromSection(section).items) {
          tags.addAll(item.tags);
        }
      }
    }
    return {WebworkMatchKey.category: categories, WebworkMatchKey.tag: tags};
  }

  /// The sections "Pin…" offers (D8 §7.1): the board's scope, password sections
  /// left out.
  List<BoardRecord> _pinCandidates() => [
    for (final section in _scope.values)
      if (section.type != WebworkBodyKind.password)
        webworkBoardRecord(section, const {}),
  ];

  // ── D12 §3.3 card focus and menu ────────────────────────────────────────

  /// The card as the D12 §3.3 focus: its anchor, and the move this board
  /// performs for it.
  WebworkBodyFocus _cardFocus(BoardCard card, int column) => WebworkBodyFocus(
    kind: WebworkFocusKind.card,
    unit: card.anchor.encode(),
    perform: {webworkBoardMoveCardId: () => _board.moveCard(card, column)},
  );

  /// A host that draws the card's context menu (D12 §3.3) is asked first.
  Future<bool> _hostCardMenu(BoardCard card, int column, Offset at) async {
    final host = widget.onContextMenu;
    if (host == null) return false;
    return host(_cardFocus(card, column), at, const []);
  }

  /// D36 §10: a body item's todo goes on the todo clipboard.
  List<TomBoardCardMenuEntry> _cardMenuEntries(BoardCard card) => [
    if (_CardDrag._transferable(card)) ...const [
      TomBoardCardMenuEntry(
        key: Key('webwork-card-cut'),
        value: 'cut',
        child: Text('Cut todo'),
      ),
      TomBoardCardMenuEntry(
        key: Key('webwork-card-copy'),
        value: 'copy',
        child: Text('Copy todo'),
      ),
    ],
  ];

  // ── D8 §7.2 overlay editor ──────────────────────────────────────────────

  Future<void> _openCard(BoardCard card) async {
    if (card.kind == BoardCardKind.placeholder) {
      _refuse('This card\'s target no longer exists: ${card.rawReference}');
      return;
    }
    final section = card.section;
    if (section == null) return;
    // D8 §7.2: an item card opens its todo section *with the item focused*.
    // Only a body item is a row of that section; an anchored todo hangs on the
    // section from outside and has no row to focus.
    final focus =
        card.kind == BoardCardKind.item &&
            card.source == WebworkIndexSource.section
        ? card.itemId
        : null;
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720, maxHeight: 600),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppBar(
                title: Text(
                  section.headline.isEmpty
                      ? section.type.name
                      : section.headline,
                ),
                automaticallyImplyLeading: false,
                actions: [
                  // D8 §3.4 from the §7.2 overlay, on the same terms as the
                  // §4 row: offered only for an item card **stored in a body**,
                  // read off the card's own origin, never off `section.type`
                  // (an anchored todo on a todo section is the ordinary case).
                  if (!widget.readOnly &&
                      card.kind == BoardCardKind.item &&
                      card.source == WebworkIndexSource.section)
                    IconButton(
                      key: const Key('webwork-board-promote'),
                      icon: const Icon(Icons.call_split),
                      tooltip: 'Promote to section',
                      onPressed: () => _promoteCard(card, section),
                    ),
                  // The details editor for an item card, whichever store
                  // the item lives in: the write goes through the index.
                  if (!widget.readOnly && card.kind == BoardCardKind.item)
                    IconButton(
                      key: const Key('webwork-board-details'),
                      icon: const Icon(Icons.edit_note),
                      tooltip: 'Details',
                      onPressed: () => _editCardDetails(card),
                    ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: WebworkSectionView(
                    key: Key('webwork-board-overlay-${card.anchor.encode()}'),
                    section: section,
                    depth: 1,
                    scope: widget.scope,
                    focusBlockId: focus,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // The overlay edits the section directly, so the board re-projects on
    // close (D8 §7.2) — that is the whole of "re-project", since the projection
    // is computed in build.
    if (mounted) setState(() {});
  }

  // ── build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final projection = webworkBoardProjection(
      document: widget.document,
      boardSection: widget.section,
      annotations: widget.annotations,
      today: widget.today,
      documentDefaults: widget.scope.categoryDefaults,
      documents: widget.scope.documents,
    );
    // Constructed under its package name, where the roots mount its texts.
    return TomScope.withScope(
      'tom_board_ui',
      () => TomBoardView(
        key: Key('webwork-board-${widget.section.id}'),
        projection: projection,
        grammar: webworkMatchGrammar,
        facets: _facetRows,
        sortKeys: WebworkBoardSortKeys.values,
        readOnly: widget.readOnly,
        today: widget.today,
        controller: _board,
        onEditBoard: (label, edit) => _mutateBoard(label, edit),
        onApplyDrop: _applyDrop,
        refuseConditionDrop: _refuseConditionDrop,
        onOpenCard: (card) => unawaited(_openCard(card)),
        pinCandidates: _pinCandidates,
        describeRecord: (record) =>
            (record.payload as WebworkSection?)?.typeName ?? '',
        knownValues: _knownValues,
        dragOf: _dragOf,
        cardMenuEntries: _cardMenuEntries,
        onCardMenuSelected: (card, column, value) =>
            unawaited(_copyCard(card, column, cut: value == 'cut')),
        onCardMenu: _hostCardMenu,
        onFocusCard: (card, column) =>
            widget.onActionFocus?.call(_cardFocus(card, column)),
        recordLeading: (card) => Icon(_typeIcon(card.section!.type), size: 16),
        toolbar: [
          IconButton(
            key: const Key('webwork-board-paste'),
            tooltip: 'Paste todos into a list of this board',
            icon: const Icon(Icons.content_paste, size: 18),
            onPressed: () => unawaited(_paste()),
          ),
        ],
        wrapColumns: widget.readOnly
            ? null
            : (columns) => WebworkTodoDropZone(
                key: Key('webwork-board-drop-${widget.section.id}'),
                // A card of this board moves within it, column to column.
                accepts: (t) =>
                    t is! _CardDrag || !identical(t.owner, _boardOwner),
                onDrop: (t, copy) => unawaited(_receive(copy ? t.asCopy() : t)),
                child: columns,
              ),
      ),
    );
  }

  static IconData _typeIcon(WebworkBodyKind type) => switch (type) {
    WebworkBodyKind.richtext => Icons.article_outlined,
    WebworkBodyKind.spreadsheet => Icons.grid_on,
    WebworkBodyKind.list => Icons.checklist,
    WebworkBodyKind.kanban => Icons.view_column_outlined,
    WebworkBodyKind.calendar => Icons.calendar_month,
    WebworkBodyKind.password => Icons.lock_outline,
    WebworkBodyKind.container => Icons.folder_outlined,
    WebworkBodyKind.script => Icons.code,
    WebworkBodyKind.dataset => Icons.table_rows_outlined,
    WebworkBodyKind.md => Icons.notes,
    WebworkBodyKind.journal => Icons.menu_book_outlined,
    WebworkBodyKind.mindmap => Icons.account_tree_outlined,
    WebworkBodyKind.smartlist => Icons.filter_list,
    WebworkBodyKind.contacts => Icons.contacts_outlined,
    WebworkBodyKind.foreign => Icons.extension_off_outlined,
  };
}
