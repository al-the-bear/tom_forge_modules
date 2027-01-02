import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_board/tom_board.dart';
import 'package:tom_board_ui/tom_board_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_document_format/tom_document_format.dart'
    show TomDocumentForm;
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show
        EditorCapabilities,
        EditorStateSnapshot,
        StandardEditingActions,
        TomUndoStack;
import 'package:tom_forge_core/tom_forge_core.dart' show FileHandlingResult;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_section_documents/tom_forge_section_documents.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'board_section_kind.dart';

/// The board of a single-section Webwork document — a `.webwork` folder,
/// `.webwork.zip` or `.webwork.kdbx` file holding one kanban section — in the
/// kanban board of `tom_board_ui`, as a Forge editor.
///
/// The board is the section's kanban body, read with `tom_board`'s
/// [BoardCodec]: condition columns (a `match:` condition in
/// [boardMatchGrammar]) and manual columns (pinned cards). The cards are the
/// section's inline items (its light items, D1 §3.7). Adding,
/// renaming and removing columns, editing a condition, pinning a card and
/// dropping a card into a condition column — which changes the item's status
/// or priority so that it matches ([BoardDrop]) and un-pins it — are each
/// one step of the editor's history.
///
/// **Saving.** The editor saves the document itself: *Save* writes the body
/// and the section's items into the same container ([getContent] answers
/// null), as an editor of a multi-part container does.
///
/// **Read.** While the user may only read the document
/// ([authorizationReadOnly]) the board is read-only, and *Undo*, *Redo* and
/// *Save* are refused.
class ForgeBoardEditor extends ForgeEditor implements ForgeEditorOfType {
  ForgeBoardEditor.document(
    ForgeSectionEditorRequest request, {
    ForgeTextScope? textScope,
    DateTime Function()? now,
  }) : uri = request.document.uri,
       module = request.module,
       api = request.api,
       textScope = textScope ?? ForgeTextScope(),
       _section = request,
       _now = now ?? DateTime.now {
    final body = request.document.body;
    _state = _BoardState(
      body: _codec.contentFromBoard(
        _codec.boardFromContent(
          body is Map ? body.cast<String, Object?>() : const {},
        ),
      ),
      children: request.document.children,
    );
    _saved = _state.snapshot;
    authorizationReadOnly.addListener(_changed);
  }

  @override
  final Uri uri;

  /// The module the editor belongs to.
  final ForgeKitModule module;

  /// The application, when the module is activated.
  final ForgeKitApi? api;

  /// The scope the editor's words are read and its grade checked in.
  final ForgeTextScope textScope;

  final ForgeSectionEditorRequest _section;
  final DateTime Function() _now;

  static const _codec = BoardCodec();

  late _BoardState _state;
  late String _saved;

  /// The history: each edit as the state before and after it (a state is
  /// replaced, never changed), undone by taking the one and redone by taking
  /// the other.
  final _history = TomUndoStack<({_BoardState before, _BoardState after})>();
  final _dirty = ValueNotifier<bool>(false);
  final _revision = ValueNotifier<int>(0);
  final _states = StreamController<void>.broadcast();

  late final _title = ValueNotifier<String>(
    uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ??
        textScope.text('editors.boardDocumentEditor.untitledText.label'),
  );
  final _titleExtension = ValueNotifier<String?>(null);

  /// The board as it is now. A pin naming one of the section's items by its
  /// own id (`#<item>`, D1 §7.4) is the item of this section, so
  /// it pins that item's card; it is written back as it was read
  /// ([boardEncodeAnchor]).
  Board get board {
    final board = _codec.boardFromContent(_state.body);
    final sectionId = _section.document.sectionId;
    final itemIds = {for (final item in items) item.id};
    for (final column in board.columns) {
      if (!column.manual) continue;
      for (var i = 0; i < column.order.length; i++) {
        final anchor = column.order[i];
        if (!anchor.isItem && itemIds.contains(anchor.recordId)) {
          column.order[i] = BoardAnchor(
            recordId: sectionId,
            itemId: anchor.recordId,
          );
        }
      }
    }
    return board;
  }

  /// The section's inline items, the cards' items, in their order.
  List<TomItem> get items => [
    for (final child in _state.children)
      if (child is Map && !child.containsKey(r'$ref'))
        TomItem.fromMap(child.cast<String, Object?>()),
  ];

  /// The board projected over the section's items, today.
  BoardProjection get projection => BoardProjection.build(
    board: board,
    source: InMemoryBoardSource([
      BoardRecord(
        id: _section.document.sectionId,
        title: _section.document.title,
        items: [for (final item in items) BoardItem(item)],
      ),
    ]),
    today: _now(),
  );

  @override
  String get editorTypeId => forgeBoardSectionKindId;

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  IconData get icon => Icons.view_kanban_outlined;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  ValueListenable<bool> get isDirty => _dirty;

  bool get _mayEdit => !authorizationReadOnly.value;

  void _changed() {
    _dirty.value = _state.snapshot != _saved;
    _states.add(null);
  }

  /// Makes [next] the state, one step of the history.
  void _apply(_BoardState next) {
    if (next.snapshot == _state.snapshot) return;
    _history.push((before: _state, after: next));
    _state = next;
    _revision.value++;
    _changed();
  }

  /// Runs [edit] on the board (a column added, renamed, removed, its
  /// condition changed, a card pinned): one step.
  void editBoard(void Function(Board board) edit) {
    if (!_mayEdit) return;
    final next = board;
    edit(next);
    _apply(_state.copyWith(body: _codec.contentFromBoard(next)));
  }

  /// Applies an accepted drop of [card] into a condition column: [plan]'s
  /// change on the item and the card un-pinned from every manual column, as
  /// one step.
  void applyDrop(BoardCard card, BoardDropPlan plan) {
    if (!_mayEdit) return;
    final itemId = card.itemId;
    if (itemId == null) return;
    final children = [
      for (final child in _state.children)
        if (child is Map && child['id'] == itemId)
          _dropped(child.cast<String, Object?>(), plan)
        else
          child,
    ];
    final next = board;
    for (final column in next.columns) {
      if (column.manual) column.order.remove(card.anchor);
    }
    _apply(
      _BoardState(body: _codec.contentFromBoard(next), children: children),
    );
  }

  Map<String, Object?> _dropped(
    Map<String, Object?> entry,
    BoardDropPlan plan,
  ) {
    final item = TomItem.fromMap(entry);
    plan.applyTo(item, on: _now());
    return item.toMap();
  }

  @override
  Widget buildMain(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: authorizationReadOnly,
    builder: (context, readOnly, _) => ValueListenableBuilder<int>(
      valueListenable: _revision,
      // The board reads its words below this adapter's scope, where the
      // applications mount tom_board_ui (`<this scope>.tom_board_ui`).
      builder: (context, _, _) => forgeBoardEditorScoped(
        textScope,
        () => TomBoardView(
          key: const Key('forge-board-view'),
          projection: projection,
          grammar: boardMatchGrammar,
          facets: _facets,
          sortKeys: BoardSortKeys.values,
          readOnly: readOnly,
          today: _now(),
          onEditBoard: readOnly ? null : (_, edit) => editBoard(edit),
          onApplyDrop: readOnly
              ? null
              : (card, _, plan) async => applyDrop(card, plan),
        ),
      ),
    ),
  );

  /// The condition editor's rows: the grammar's facets in its order.
  late final List<TomBoardFacetRow> _facets = [
    TomBoardFacetRow(
      facet: BoardMatchKey.type,
      label: textScope.text('board.facets.typeText.label'),
      choices: [for (final type in TomItemType.values) type.wire],
    ),
    TomBoardFacetRow(
      facet: BoardMatchKey.category,
      label: textScope.text('board.facets.categoryText.label'),
      freeText: true,
    ),
    TomBoardFacetRow(
      facet: BoardMatchKey.status,
      label: textScope.text('board.facets.statusText.label'),
      choices: [for (final status in TomTodoStatus.values) status.wire],
    ),
    TomBoardFacetRow(
      facet: BoardMatchKey.priority,
      label: textScope.text('board.facets.priorityText.label'),
      choices: [for (final priority in TomTodoPriority.values) priority.wire],
    ),
    TomBoardFacetRow(
      facet: BoardMatchKey.due,
      label: textScope.text('board.facets.dueText.label'),
    ),
    TomBoardFacetRow(
      facet: BoardMatchKey.tag,
      label: textScope.text('board.facets.tagText.label'),
      freeText: true,
      display: (tag) => '#$tag',
    ),
  ];

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);

  @override
  FileHandlingResult canHandle(Uri uri) => TomDocumentForm.names(uri)
      ? FileHandlingResult.accept
      : FileHandlingResult.reject;

  /// Null: the editor saves the document itself (*Save*).
  @override
  String? getContent() => null;

  /// A single-section document is not text.
  @override
  bool replaceContent(String content) => false;

  @override
  void markClean() {
    _saved = _state.snapshot;
    _changed();
  }

  /// Writes the board and the items into the document; clean once written.
  Future<bool> _save() async {
    final state = _state;
    final saved = await _section.save(state.body, children: state.children);
    if (saved) {
      _saved = state.snapshot;
      _changed();
    }
    return saved;
  }

  // ── Actions ──

  @override
  Set<String> get supportedActionIds => const {
    StandardEditingActions.undoActionId,
    StandardEditingActions.redoActionId,
    StandardEditingActions.saveActionId,
  };

  @override
  EditorCapabilities get capabilities => EditorCapabilities(
    hasTextBuffer: false,
    supportsUndoRedo: true,
    supportsClipboard: false,
    supportsLineEditing: false,
    supportsSelection: false,
    isReadOnly: authorizationReadOnly.value,
  );

  @override
  EditorStateSnapshot get stateSnapshot => EditorStateSnapshot(
    hasContent: true,
    isEditable: _mayEdit,
    canUndo: _mayEdit && _history.canUndo,
    canRedo: _mayEdit && _history.canRedo,
  );

  @override
  bool isActionEnabled(String actionId) => switch (actionId) {
    StandardEditingActions.undoActionId => _mayEdit && _history.canUndo,
    StandardEditingActions.redoActionId => _mayEdit && _history.canRedo,
    StandardEditingActions.saveActionId => _mayEdit,
    _ => false,
  };

  @override
  bool executeAction(String actionId) {
    if (!isActionEnabled(actionId)) return false;
    switch (actionId) {
      case StandardEditingActions.saveActionId:
        unawaited(_save());
      case StandardEditingActions.undoActionId:
        _history.undo((edit) => _state = edit.before);
      default:
        _history.redo((edit) => _state = edit.after);
    }
    _revision.value++;
    _changed();
    return true;
  }

  @override
  Stream<void> get onStateChanged => _states.stream;
}

/// The board's body and the section's children, one state of the history.
@immutable
class _BoardState {
  _BoardState({required this.body, required this.children})
    : snapshot = jsonEncode({'body': body, 'children': children});

  final Map<String, Object?> body;
  final List<Object?> children;

  /// What two states are compared by.
  final String snapshot;

  _BoardState copyWith({Map<String, Object?>? body}) =>
      _BoardState(body: body ?? this.body, children: children);
}

/// Runs [body] in the scope the board reads its words in: `tom_board_ui`
/// below [textScope], the adapter's.
T forgeBoardEditorScoped<T>(ForgeTextScope textScope, T Function() body) =>
    textScope.scope.runInScope(() => TomScope.withScope('tom_board_ui', body));
