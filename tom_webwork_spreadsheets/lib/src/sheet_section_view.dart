import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pluto_grid/pluto_grid.dart' show PlutoGridStateManager;
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_formula/tom_formula.dart';
import 'package:tom_sheet/tom_sheet.dart';
import 'package:tom_sheet_ui/tom_sheet_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_structure/tom_webwork_structure.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'texts/spreadsheets_text.dart';

/// The headlines of the sheets [formula] reads through D7 §2.3 references,
/// each as `'<reference>' → <headline>`, in source order and without repeats.
///
/// What the editor shows beside a cross-section reference (D7 §2.3: "display
/// uses the target's headline as a tooltip; the stored form is always the
/// UUID reference"). [resolve] is the render scope's resolver; a reference it
/// cannot place is named [notFound] rather than vanishing from the list.
List<String> webworkFormulaReferenceHeadlines(
  String formula,
  WebworkSection? Function(WebworkRef ref) resolve, {
  required String notFound,
}) {
  if (!formula.startsWith('=')) return const [];
  final out = <String>[];
  final seen = <String>{};
  for (final node in formulaReferences(formula)) {
    final sheet = switch (node) {
      CellReference(:final sheet) => sheet,
      RangeReference(:final sheet) => sheet,
      _ => null,
    };
    if (sheet == null || !seen.add(sheet)) continue;
    WebworkSection? target;
    try {
      target = resolve(WebworkRef.parse(sheet));
    } on FormatException {
      target = null;
    }
    final name = target == null
        ? notFound
        : target.headline.isEmpty
        ? target.id
        : target.headline;
    out.add("'$sheet' → $name");
  }
  return out;
}

/// A Webwork spreadsheet section (strategy section 5.3 body) in
/// `tom_sheet_ui`'s grid.
///
/// The grid draws and computes; this binding is the section's part: it reads
/// the body through [WebworkSheetCodec] — or takes the sheet and engine from
/// the shell's [WebworkSheetEngines], so an edit here reaches every open
/// sheet that reads this one (D7 §2.3) — and it is the grid's
/// [TomSheetEditor], writing every change through core's operations, each one
/// undo group. A section cell (D7 §5.2) is drawn by [WebworkEmbedView] at
/// strategy section 3.7 depth 3 and opened as a tab; *Embed section in cell…*
/// runs the shell's flow; the grid's commands are the frame's overflow menu
/// (D7 §5.3) and its row and column commands the D12 §3.3 `webwork.sheet.*`
/// actions.
class WebworkSheetSectionView extends StatefulWidget {
  const WebworkSheetSectionView({
    this.onBlockSelected,
    super.key,
    required this.section,
    required this.scope,
    this.rowCount,
    this.onChanged,
    this.readOnly = false,
    this.onEmbedSection,
    this.onFrameCommands,
    this.onActionFocus,
    this.onContextMenu,
  });

  /// The spreadsheet section (type must be [WebworkBodyKind.spreadsheet]).
  final WebworkSection section;

  /// Resolves `$ref`s for section-in-cell rendering.
  final WebworkRenderScope scope;

  /// Number of grid rows; null to size the grid from the sheet.
  final int? rowCount;

  /// Called after every edit that actually changed the body.
  final VoidCallback? onChanged;

  /// Reports the selected cell as a D2 §4.1 block anchor, or clears it.
  ///
  /// The id is the cell's **A1 reference**, because that is what
  /// `webworkSectionPlainText` resolves against `content.cells` — a row index
  /// or a PlutoGrid row key would name nothing.
  final ValueChanged<String?>? onBlockSelected;

  /// Renders the sheet without cell editing — the D5 §5 merge panes, which
  /// show a version of a section rather than offer it for editing. The grid
  /// keeps scrolling and selection: a merge pane the user cannot scroll is a
  /// merge pane they cannot read.
  final bool readOnly;

  /// The shell's D6 §3.2 *Embed section…* flow for this section, called with
  /// the cell's A1 address — `WebworkContentViewContext.onEmbedSection`.
  /// Null where there is no shell, and then *Embed section in cell…* is not
  /// offered.
  final Future<void> Function(String? afterBlockId)? onEmbedSection;

  /// Hands the section frame this grid's commands for its overflow menu
  /// (D7 §5.3) — `WebworkContentViewContext.onFrameCommands`.
  final VoidCallback Function(WebworkFrameCommandSource source)?
  onFrameCommands;

  /// Reports the current cell to the D12 §3.3 action table, with the sheet's
  /// row and column actions performed here. A sheet always has a current
  /// cell for the commands, A1 until one is chosen.
  final ValueChanged<WebworkBodyFocus?>? onActionFocus;

  /// A host that draws the cell's context menu (D12 §3.3), or null, and the
  /// grid draws it itself.
  final WebworkBodyContextMenu? onContextMenu;

  @override
  State<WebworkSheetSectionView> createState() =>
      WebworkSheetSectionViewState();
}

class WebworkSheetSectionViewState extends State<WebworkSheetSectionView>
    implements TomSheetEditor {
  static const _codec = WebworkSheetCodec();

  final _grid = GlobalKey<TomSheetGridState>();
  final _controller = TomSheetGridController();

  /// The scope this package's own texts are read under — taken in
  /// [initState], outside every callback the grid runs under its own.
  late final TomScope _scope;
  late final TomTexts _texts;

  late Sheet _sheet;
  late SheetEngine _engine;
  int _revision = 0;

  /// The body [_sheet] was read from. A body the section holds that is not
  /// this one was written by something else — an undo, a merge, a script, a
  /// D7 §6 row or column operation — and the view reloads rather than go on
  /// showing, and then writing back, a sheet the section no longer holds.
  Map<String, Object?>? _seen;

  /// Why the body could not be read — a D7 §1.1 violation such as a column
  /// key that is not its position's letters — or null.
  WebworkFormatException? _formatError;

  /// The registry's [WebworkSheetEngines.recalculated], while there is one.
  StreamSubscription<WebworkSheetRecalculation>? _recalculations;

  /// Withdraws this grid's commands from the frame's overflow menu.
  VoidCallback? _withdrawFrameCommands;

  /// The cell last reported to the D12 §3.3 action table.
  CellAddress? _current;

  /// The block id last reported.
  String? _reported;

  TomSheetGridState get _gridState => _grid.currentState!;

  /// The engine driving this sheet (exposed for tests and toolbars).
  SheetEngine get engine => _engine;

  /// The grid's active cell — what the formula bar shows and the commands
  /// act on.
  ValueNotifier<CellAddress?> get active => _gridState.active;

  /// The grid's state manager once loaded (test hook).
  @visibleForTesting
  PlutoGridStateManager? get stateManager => _gridState.stateManager;

  /// The grid's selection.
  CellRect? get selection => _gridState.selection;

  /// The height row [row] is drawn at.
  @visibleForTesting
  double heightOf(int row) => _gridState.heightOf(row);

  @override
  void initState() {
    super.initState();
    _scope = TomScope.withScope(
      'tom_webwork_spreadsheets',
      () => TomScope.current,
    );
    _texts = TomTexts(_scope);
    _load();
    _listen();
    _registerFrameCommands();
    _reportActionFocus();
    widget.scope.host?.addListener(_onHost);
    _revealSoon();
  }

  /// A cell a jump asked for (D4 §2.11: Problems jumps to a formula's
  /// cell), taken from the host once the grid has loaded and applied over
  /// the next frames: the grid fills its rows after it loads, and a cell
  /// selected before that is dropped.
  void _revealSoon([int attempts = 10]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final manager = _grid.currentState?.stateManager;
      if (manager != null) {
        _pendingReveal ??= _takeReveal();
        final pending = _pendingReveal;
        if (pending != null) _select(manager, pending);
      }
      if (attempts > 0 && (manager == null || _pendingReveal != null)) {
        _revealSoon(attempts - 1);
        // A post-frame callback alone draws no frame.
        WidgetsBinding.instance.scheduleFrame();
      } else {
        _pendingReveal = null;
      }
    });
  }

  /// The cell a jump asked for, while it is being applied.
  CellAddress? _pendingReveal;

  void _onHost() => _revealSoon();

  CellAddress? _takeReveal() {
    // Only the section's own tab shows a jump: an embedded copy of the sheet
    // (a container rendering it, a cell) leaves it to the tab. A body gets
    // the frame's commands only in a tab.
    if (widget.onFrameCommands == null) return null;
    final host = widget.scope.host;
    final document = widget.section.document;
    final locator = document == null ? null : host?.locatorOf(document);
    if (host == null || locator == null) return null;
    final cell = host.takeBlockReveal(
      WebworkSectionTarget(locator, widget.section.id),
    );
    if (cell == null) return null;
    try {
      return CellAddress.parse(cell);
    } on FormatException {
      return null;
    }
  }

  void _select(PlutoGridStateManager manager, CellAddress address) {
    final row = address.row - 1;
    if (row < 0 || row >= manager.rows.length) return;
    final field = CellAddress.lettersFromColumnIndex(address.column);
    if (manager.currentCellPosition?.rowIdx == row &&
        manager.currentColumnField == field) {
      return;
    }
    final target = manager.rows[row].cells[field];
    if (target == null) return;
    manager.setCurrentCell(target, row, notify: true);
  }

  /// The cell the commands act on: the current one, or A1.
  CellAddress get _commandCell => _current ?? const CellAddress(0, 1);

  void _reportActionFocus() {
    final report = widget.onActionFocus;
    if (report == null) return;
    if (widget.readOnly) {
      report(null);
      return;
    }
    report(_focusFor(_commandCell));
  }

  /// [cell] as the D12 §3.3 focus: its address, and the sheet's row and
  /// column actions performed here, so the grid redraws at once.
  WebworkBodyFocus _focusFor(CellAddress cell) => WebworkBodyFocus(
    kind: WebworkFocusKind.cell,
    unit: cell.encode(),
    perform: {
      for (final action in webworkActionsIn(WebworkActionGroup.sheet))
        action.id: () => restructure(webworkSheetShiftFor(action.id, cell)!),
    },
  );

  void _registerFrameCommands() {
    _withdrawFrameCommands?.call();
    _withdrawFrameCommands = widget.readOnly
        ? null
        : widget.onFrameCommands?.call(() => commandsAt(_commandCell));
  }

  /// Takes the engine from the shell's registry where there is one;
  /// without one builds its own, resolving a cross-document reference
  /// through the scope's open set.
  void _load() {
    _seen = widget.section.content;
    final engines = widget.scope.sheetEngines;
    final shared = engines?.engineFor(widget.section);
    if (shared != null) {
      _engine = shared;
      _sheet = engines!.sheetFor(widget.section)!;
      _formatError = null;
      return;
    }
    try {
      _sheet = _codec.sheetFromSection(widget.section);
      _formatError = null;
    } on WebworkFormatException catch (e) {
      _formatError = e;
      _sheet = Sheet(columns: const []);
    }
    _engine = webworkSheetEngine(
      widget.section,
      sheet: _sheet,
      resolver: widget.scope.documents,
    );
  }

  /// Repaints when another sheet's edit changed a cell of this one.
  void _listen() {
    unawaited(_recalculations?.cancel());
    _recalculations = widget.scope.sheetEngines?.recalculated.listen((event) {
      if (!mounted ||
          event.sectionId != widget.section.id ||
          !identical(event.document, widget.section.document)) {
        return;
      }
      setState(() => _revision++);
    });
  }

  @override
  void didUpdateWidget(WebworkSheetSectionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.scope.host, oldWidget.scope.host)) {
      oldWidget.scope.host?.removeListener(_onHost);
      widget.scope.host?.addListener(_onHost);
    }
    if (!identical(widget.scope.sheetEngines, oldWidget.scope.sheetEngines)) {
      _listen();
    }
    if (widget.onFrameCommands != oldWidget.onFrameCommands ||
        widget.readOnly != oldWidget.readOnly) {
      _registerFrameCommands();
    }
    // Re-reported only when read-only changes. The callback itself is a new
    // closure on every parent build, and re-reporting on that would make the
    // report, the shell's rebuild and this update chase each other.
    if (widget.readOnly != oldWidget.readOnly) _reportActionFocus();
    if (!identical(widget.section, oldWidget.section) ||
        !identical(widget.section.content, _seen) ||
        !identical(widget.scope.sheetEngines, oldWidget.scope.sheetEngines)) {
      _load();
    }
  }

  /// Shows what a write through core left in the section, and reports it.
  void _afterWrite({bool changed = true}) {
    if (!mounted) return;
    setState(_load);
    if (changed) widget.onChanged?.call();
  }

  // -------------------------------------------------------------------------
  // Commands (D7 §5.3)

  /// Every command for the cell at [address], in menu order — the grid's
  /// ([TomSheetGridState.commandsAt]) with this section's *Embed section in
  /// cell…* and *Open section* among them, the row and column commands as
  /// the D12 §3.3 `webwork.sheet.*` actions. The cell's context menu and the
  /// section frame's overflow menu both draw this list.
  @visibleForTesting
  List<WebworkFrameCommand> commandsAt(CellAddress address) => [
    for (final command in _gridState.commandsAt(address))
      WebworkFrameCommand(
        id: _actionIdOf(command.id),
        label: command.label,
        enabled: command.enabled,
        run: command.run,
      ),
  ];

  /// A grid command's id as the shell knows it: a row or column command is
  /// its `webwork.sheet.*` action.
  static String _actionIdOf(String id) =>
      tomSheetShiftCommands.contains(id) ? 'webwork.$id' : id;

  /// This section's commands of a cell: *Embed section in cell…* and *Open
  /// section*.
  List<TomSheetCommand> _hostCommands(CellAddress address, CellRect range) {
    final cell = _sheet.cells[address];
    final ref = cell?.ref;
    return _scope.runInScope(
      () => [
        if (!widget.readOnly && widget.onEmbedSection != null)
          _command(
            'cell.embed',
            () => _embedSectionAt(address),
            tomId: 'commands.embedMenuItem',
            enabled: cell == null,
          ),
        if (ref != null && widget.scope.onOpenSection != null)
          _command(
            'cell.open',
            () async => _openSectionAt(address),
            tomId: 'commands.openMenuItem',
          ),
      ],
    );
  }

  TomSheetCommand _command(
    String id,
    Future<void> Function() run, {
    required String tomId,
    bool enabled = true,
  }) {
    final path = TomCtr.resolvePath(tomId, _scope);
    final labels = _texts;
    return TomSheetCommand(
      id: id,
      label: labels.text('$tomId.label'),
      enabled:
          enabled &&
          (path == null || TomAuthorization.resolveAuth(path).isInteractive),
      run: run,
    );
  }

  Future<bool> _contextMenu(
    CellAddress cell,
    Offset position,
    List<TomSheetCommand> commands,
  ) async {
    final host = widget.onContextMenu;
    if (host == null) return false;
    return host(_focusFor(cell), position, [
      for (final command in commands)
        WebworkFrameCommand(
          id: _actionIdOf(command.id),
          label: command.label,
          enabled: command.enabled,
          run: command.run,
        ),
    ]);
  }

  /// D7 §5.3 *Embed section in cell…*, through the shell's picker and its
  /// cycle refusal.
  Future<void> _embedSectionAt(CellAddress address) async {
    final embed = widget.onEmbedSection;
    if (embed == null || widget.readOnly) return;
    final section = widget.section;
    final before = section.content;
    await embed(address.encode());
    if (!mounted) return;
    _afterWrite(changed: !identical(before, section.content));
  }

  /// Opens the section a section cell at [address] embeds as a tab (D7 §5.2).
  void _openSectionAt(CellAddress address) {
    final ref = _sheet.cells[address]?.ref;
    final open = widget.scope.onOpenSection;
    if (ref == null || open == null) return;
    final target = widget.scope.resolver(ref);
    if (target != null) open(target);
  }

  Future<void> _refuse(String reason) => _scope.runInScope(
    () => TomDialogs.showDialog<void>(
      context: context,
      builder: (context) => _scope.runInScope(
        () => TomAlertDialog(
          key: const Key('webwork-sheet-refused'),
          tomId: 'refused.notPastedDialog',
          content: TomText(
            tomId: 'refused.reasonText',
            params: {'reason': reason},
          ),
          actions: [
            TomTextButton(
              tomId: 'refused.okButton',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    ),
  );

  // -------------------------------------------------------------------------
  // The grid's editor: every change written through core

  /// Applies a raw edit as typing would; see [TomSheetGridState.applyRawEdit].
  @visibleForTesting
  bool applyRawEdit(CellAddress address, String raw) =>
      _gridState.applyRawEdit(address, raw);

  /// Copies [range] (D7 §5.4).
  Future<void> copy(CellRect range) => _gridState.copy(range);

  /// Pastes the clipboard with its top-left at [at].
  @visibleForTesting
  Future<bool> pasteAt(CellAddress at) => _gridState.paste(at);

  /// Fills [range] from its first row or column.
  bool fillRange(CellRect range, SheetFill direction) =>
      _gridState.fill(range, direction);

  @override
  bool storeCellEdit(CellAddress address) {
    // Neither captures an inverse nor stamps `updated` — the D2 §2.3 mutation
    // the codec performs owns both.
    final undo = _codec.storeSheetInSection(
      widget.section,
      _sheet,
      label: WebworkSpreadsheetsText(
        'undo.editCellText.label',
        params: {'cell': address.encode()},
      ),
    );
    // Null means the recalculated sheet serialized to the body already
    // stored: retyping a cell's existing value is a keystroke, not an edit.
    _seen = widget.section.content;
    if (undo == null) return false;
    widget.onChanged?.call();
    return true;
  }

  @override
  Future<bool> paste(SheetClip clip, CellAddress at) async {
    final before = widget.section.content;
    try {
      webworkPasteSheetCells(
        host: widget.section,
        clip: clip,
        at: at,
        resolver: widget.scope.documents,
      );
    } on WebworkReferenceRefused catch (refused) {
      // The answer is known now; the dialog only reports it, so the paste
      // does not wait for it to be dismissed.
      if (mounted) unawaited(_refuse(webworkResolveText(refused.reason)));
      return false;
    }
    final changed = !identical(before, widget.section.content);
    _afterWrite(changed: changed);
    return changed;
  }

  @override
  bool fill(CellRect range, SheetFill direction) {
    final changed = webworkFillSheetCells(
      host: widget.section,
      range: range,
      direction: direction,
      resolver: widget.scope.documents,
    );
    if (changed) _afterWrite();
    return changed;
  }

  /// D7 §5.2 *Clear cell*: a section cell loses its `$ref` and the section
  /// itself stays where it is.
  @override
  bool clear(CellRect range) {
    final changed = webworkClearSheetCells(widget.section, range);
    if (changed) _afterWrite();
    return changed;
  }

  /// Applies a D7 §6 row or column operation — through the shell when there
  /// is one, so that the other open documents and the annotation anchors
  /// follow and the whole of it is one Undo; through core alone otherwise.
  @override
  Future<void> restructure(SheetShift shift) async {
    final viaShell = widget.scope.restructureSheet;
    if (viaShell != null) {
      await viaShell(widget.section, shift);
    } else {
      webworkRestructureSheet(widget.section, shift);
    }
    _afterWrite();
  }

  @override
  bool setRowHeight(int row, double height) {
    final changed = webworkSetSheetRowHeight(widget.section, row, height);
    if (changed) _afterWrite();
    return changed;
  }

  @override
  bool setColumnWidths(List<(int, double)> widths) {
    final document = widget.section.document;
    void write() {
      for (final (index, width) in widths) {
        webworkSetSheetColumnWidth(widget.section, index, width);
      }
    }

    if (document == null || widths.length == 1) {
      write();
    } else {
      document.runGroup(
        const WebworkSpreadsheetsText('undo.resizeColumnsText.label'),
        write,
      );
    }
    _afterWrite();
    return true;
  }

  // -------------------------------------------------------------------------
  // Reports

  void _onActiveCell(CellAddress? address) {
    if (address != null && address != _current) {
      _current = address;
      _reportActionFocus();
    }
    String? id;
    if (address != null) {
      // An empty cell has no entry in `content.cells`, so its reference
      // resolves to nothing and must not be reported — selecting blank space
      // is not selecting a block.
      final ref = address.encode();
      if (webworkSectionHasBlock(widget.section, ref)) id = ref;
    }
    if (id == _reported) return;
    _reported = id;
    widget.onBlockSelected?.call(id);
  }

  // -------------------------------------------------------------------------
  // Build

  @override
  Widget build(BuildContext context) {
    final formatError = _formatError;
    if (formatError != null) {
      return _scope.runInScope(
        () => Padding(
          padding: const EdgeInsets.all(8),
          child: TomText(
            key: const Key('webwork-sheet-format-error'),
            tomId: 'sheet.formatErrorText',
            params: {'reason': formatError.message},
          ),
        ),
      );
    }
    final pick = widget.scope.pickSheetReference;
    final clipboard =
        widget.scope.host?.clipboard ?? const WebworkSystemTextClipboard();
    return TomScope.withScope(
      // Constructed under its package name, where the roots mount its texts.
      'tom_sheet_ui',
      () => TomSheetGrid(
        key: _grid,
        sheet: _sheet,
        engine: _engine,
        revision: _revision,
        editor: widget.readOnly ? null : this,
        rowCount: widget.rowCount,
        controller: _controller,
        clipboard: _WebworkClipboard(clipboard),
        copyClip: (range) => webworkCopySheetCells(
          widget.section,
          range,
          engine: _engine,
          resolver: widget.scope.documents,
        ),
        // A section lays out at its natural height, scrolling within the
        // cell; through the embed view, so a cell that names an unloaded
        // document loads it (D3 §2.4) and one that cannot resolve says why.
        // Cells are a compact host context, so embeds start at depth 3.
        embeddedCellBuilder: (context, address, embedded) => WebworkEmbedView(
          refString: (embedded as WebworkRef).encode(),
          depth: 3,
          scope: widget.scope,
        ),
        embeddedText: (embedded) => (embedded as WebworkRef).encode(),
        // D7 §2.3: a cross-section reference is stored as its UUID and shown
        // by its target's headline.
        referencesOf: (formula) => webworkFormulaReferenceHeadlines(
          formula,
          widget.scope.resolver,
          notFound: _texts.text('references.notFoundText.label'),
        ),
        hostCommands: _hostCommands,
        onOpenEmbedded: widget.scope.onOpenSection == null
            ? null
            : _openSectionAt,
        onPickReference: pick == null
            ? null
            : () async => (await pick(context, widget.section))?.encode(),
        onActiveCell: _onActiveCell,
        onContextMenu: widget.onContextMenu == null ? null : _contextMenu,
      ),
    );
  }

  @override
  void dispose() {
    widget.scope.host?.removeListener(_onHost);
    // This runs only when the view itself goes away — clearing an anchor
    // that would otherwise outlive the section showing it.
    widget.onBlockSelected?.call(null);
    widget.onActionFocus?.call(null);
    _withdrawFrameCommands?.call();
    unawaited(_recalculations?.cancel());
    super.dispose();
  }
}

/// The host's plain-text clipboard as the grid takes it.
class _WebworkClipboard implements TomSheetTextClipboard {
  const _WebworkClipboard(this.clipboard);

  final WebworkTextClipboard clipboard;

  @override
  Future<String?> getText() => clipboard.getText();

  @override
  Future<void> setText(String text) => clipboard.setText(text);
}
