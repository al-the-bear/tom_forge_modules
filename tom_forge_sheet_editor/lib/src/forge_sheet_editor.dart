import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show EditorCapabilities, EditorStateSnapshot, StandardEditingActions;
import 'package:tom_forge_core/tom_forge_core.dart' show FileHandlingResult;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_sheet/tom_sheet.dart';
import 'package:tom_sheet_ui/tom_sheet_ui.dart';

import 'sheet_editor_type.dart';

/// A CSV file in the sheet grid of `tom_sheet_ui`, as a Forge editor: the
/// file's comma-separated values read into a [Sheet] (`SheetCsvCodec`), every
/// edit of the grid one step of the editor's history, and the sheet written
/// back as CSV when the application saves ([getContent]).
///
/// **History.** The grid edits the sheet in place; the editor keeps the sheet
/// as it was before each edit, so *Undo* puts that back and *Redo* the one
/// undone. Both are the kit's standard editing actions.
///
/// **Read.** While the user may only read the file
/// ([authorizationReadOnly]) the grid has no editor: cells show and select,
/// nothing changes, and *Undo* and *Redo* are refused.
class ForgeSheetEditor extends ForgeEditor implements ForgeEditorOfType {
  ForgeSheetEditor({
    required this.uri,
    required String content,
    required this.module,
    this.api,
    ForgeTextScope? textScope,
    this.codec = const SheetCsvCodec(),
  }) : textScope = textScope ?? ForgeTextScope() {
    _sheet = codec.decode(content);
    _before = _sheet.copy();
    _saved = codec.encode(_sheet);
    _grid = TomSheetMemoryEditor(_sheet, onChanged: _edited);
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

  /// How the file's text becomes a sheet and back.
  final SheetCsvCodec codec;

  late final Sheet _sheet;
  late final TomSheetMemoryEditor _grid;

  /// The sheet before the latest edit: what that edit's undo puts back.
  late Sheet _before;

  /// The file's text as last saved (or read), to tell whether the sheet
  /// differs from it.
  late String _saved;

  final _undo = <Sheet>[];
  final _redo = <Sheet>[];
  final _dirty = ValueNotifier<bool>(false);
  final _revision = ValueNotifier<int>(0);
  final _states = StreamController<void>.broadcast();

  late final _title = ValueNotifier<String>(
    uri.pathSegments.isEmpty
        ? textScope.text('editors.sheetEditor.untitledText.label')
        : uri.pathSegments.last,
  );

  /// The sheet shown — the one the grid edits in place.
  Sheet get sheet => _sheet;

  @override
  String get editorTypeId => forgeSheetEditorTypeId;

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;
  final _titleExtension = ValueNotifier<String?>(null);

  @override
  IconData get icon => Icons.grid_on_outlined;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  ValueListenable<bool> get isDirty => _dirty;

  bool get _mayEdit => !authorizationReadOnly.value;

  /// The grid edited the sheet: the state before is one undo step.
  void _edited() {
    _undo.add(_before);
    _redo.clear();
    _before = _sheet.copy();
    _changed();
  }

  void _changed() {
    _dirty.value = codec.encode(_sheet) != _saved;
    _states.add(null);
  }

  /// Puts [state] into the sheet the grid holds, in place, and redraws.
  void _restore(Sheet state) {
    _sheet.cells
      ..clear()
      ..addAll(state.cells);
    _sheet.columns
      ..clear()
      ..addAll(state.columns);
    _sheet.rows
      ..clear()
      ..addAll(state.rows);
    _before = _sheet.copy();
    _revision.value++;
    _changed();
  }

  @override
  Widget buildMain(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: authorizationReadOnly,
    builder: (context, readOnly, _) => ValueListenableBuilder<int>(
      valueListenable: _revision,
      // The grid reads its words below this adapter's scope, where the
      // applications mount tom_sheet_ui (`<this scope>.tom_sheet_ui`).
      builder: (context, revision, _) => forgeSheetEditorScoped(
        textScope,
        () => TomSheetGrid(
          key: const Key('forge-sheet-grid'),
          sheet: _sheet,
          revision: revision,
          editor: readOnly ? null : _grid,
        ),
      ),
    ),
  );

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);

  @override
  FileHandlingResult canHandle(Uri uri) => forgeExtensionOf(uri) == '.csv'
      ? FileHandlingResult.accept
      : FileHandlingResult.reject;

  /// The sheet as comma-separated values: what the application saves.
  @override
  String? getContent() => codec.encode(_sheet);

  /// The file as read again (changed outside the editor): the new sheet,
  /// with a fresh history.
  @override
  bool replaceContent(String content) {
    _undo.clear();
    _redo.clear();
    _restore(codec.decode(content));
    _saved = codec.encode(_sheet);
    _changed();
    return true;
  }

  @override
  void markClean() {
    _saved = codec.encode(_sheet);
    _changed();
  }

  // ── Actions ──

  @override
  Set<String> get supportedActionIds => const {
    StandardEditingActions.undoActionId,
    StandardEditingActions.redoActionId,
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
    hasContent: _sheet.cells.isNotEmpty,
    isEditable: _mayEdit,
    canUndo: _mayEdit && _undo.isNotEmpty,
    canRedo: _mayEdit && _redo.isNotEmpty,
  );

  @override
  bool isActionEnabled(String actionId) => switch (actionId) {
    StandardEditingActions.undoActionId => _mayEdit && _undo.isNotEmpty,
    StandardEditingActions.redoActionId => _mayEdit && _redo.isNotEmpty,
    _ => false,
  };

  @override
  bool executeAction(String actionId) {
    if (!isActionEnabled(actionId)) return false;
    if (actionId == StandardEditingActions.undoActionId) {
      _redo.add(_sheet.copy());
      _restore(_undo.removeLast());
    } else {
      _undo.add(_sheet.copy());
      _restore(_redo.removeLast());
    }
    return true;
  }

  @override
  Stream<void> get onStateChanged => _states.stream;
}

/// Runs [body] in the scope the grid reads its words in: `tom_sheet_ui`
/// below [textScope], the adapter's.
T forgeSheetEditorScoped<T>(ForgeTextScope textScope, T Function() body) =>
    textScope.scope.runInScope(() => TomScope.withScope('tom_sheet_ui', body));
