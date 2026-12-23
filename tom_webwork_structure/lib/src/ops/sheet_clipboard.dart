/// Copy, paste and fill of spreadsheet cells (D7 §2.2, §5.4).
///
/// The operations themselves are `tom_sheet`'s — [SheetClip],
/// [sheetFillWrites], [sheetClearWrites], [sheetShiftFormula] — and what moves
/// is a cell's **source**: a literal verbatim, a formula with its relative
/// references shifted by the offset and its `$`-absolute parts kept, and a
/// section cell as another transclusion of the same section (D5 §3.2 —
/// shared, not copied). What this file adds is the section's part: the child
/// slots a pasted section cell needs, the refusals, and the locators a paste
/// into another document rebases. Structural rewriting — a row or column inserted or
/// deleted — is the other consumer of the `$` markers and lives in
/// `formula_rewrite.dart` / `sheet_structure.dart`; the difference is that a
/// structural rewrite keeps *every* reference on its cell, while a copy keeps
/// only the absolute ones.
///
/// Every write here is one D2 §2.3 group: the body and the child slots a
/// pasted section cell needs are one undo step, and a refused paste writes
/// nothing.
library;

import 'package:tom_formula/tom_formula.dart';
import 'package:tom_sheet/tom_sheet.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'reference.dart';
import '../texts/structure_text.dart';

/// A [SheetClip] copied in a Webwork document: the cells, their source and
/// the plain-text flavor, plus the document they came from — what a paste
/// into another document rebases their locators from.
class WebworkSheetClip extends SheetClip {
  /// The document the cells were copied in.
  final WebworkDocument? document;

  /// [document]'s locator, when the copier knew it.
  final String? locator;

  const WebworkSheetClip({
    required super.source,
    required super.cells,
    required super.text,
    this.document,
    this.locator,
  });
}

/// Copies [rect] of [section], a spreadsheet section.
///
/// The cells travel as sources ([WebworkSheetClip.cells]); [WebworkSheetClip.text]
/// is what a target that is not a spreadsheet gets (D7 §5.4 → D5 §8): the
/// computed values of [engine] (one is built over the section when none is
/// given), and for a section cell the section's own plain text, as the
/// serializer expands an embed in place. One cell is its bare value; a larger
/// range is the projection's table, through the one plain-text emitter.
WebworkSheetClip webworkCopySheetCells(
  WebworkSection section,
  CellRect rect, {
  SheetEngine? engine,
  WebworkDocumentResolver resolver = const WebworkNoExternalDocuments(),
}) {
  final sheet = const WebworkSheetCodec().sheetFromSection(section);
  final evaluate = engine ?? webworkSheetEngine(section, resolver: resolver);
  final document = section.document;
  String textOf(CellAddress address) {
    final cell = sheet.cells[address]!;
    if (cell.kind == FormulaCellKind.embedded) {
      final target = document?.resolveRef(cell.ref!, resolver: resolver);
      return target == null
          ? cell.ref!.encode()
          : webworkSectionPlainText(target).trim();
    }
    return evaluate.valueOf(address).display;
  }

  final rows = [
    for (var r = rect.topLeft.row; r <= rect.bottomRight.row; r++)
      [
        for (var c = rect.topLeft.column; c <= rect.bottomRight.column; c++)
          sheet.cells[CellAddress(c, r)] == null
              ? ''
              : textOf(CellAddress(c, r)),
      ],
  ];
  final clip = SheetClip.copy(
    sheet,
    rect,
    textOf: textOf,
    text: rect.width == 1 && rect.height == 1
        ? rows.single.single
        : const WebworkPlainTextEmitter().emitText([WebworkTableBlock(rows)]),
  );
  return WebworkSheetClip(
    source: clip.source,
    cells: clip.cells,
    text: clip.text,
    document: document,
    locator: document == null ? null : resolver.locatorOf(document),
  );
}

/// Pastes [clip] into [host] with its top-left cell at [at] (D7 §5.4), and
/// returns the rectangle written.
///
/// Every cell of the clip's rectangle is written, the empty ones as empty, so
/// a paste replaces what was under it. Formulas shift by the offset from the
/// clip's top-left to [at] ([sheetShiftFormula]); a section cell becomes
/// another transclusion of the same section, and [host] gains an embedded
/// child slot for a section it held no slot for — the cell is a place of the
/// reference, and a reference without its slot is not one (D5 §3.2).
///
/// [clip] is a [WebworkSheetClip] when it was copied in a document, or a
/// [SheetClip] read from text that came from outside ([SheetClip.fromText]).
/// Into **another document** the locators are rebased: a reference keeps
/// naming the section it named, written relative to the document it now sits
/// in (format spec §4.1). That needs both documents' locators — from [clip]
/// and from [resolver] — and where either is unknown the references are
/// written as they were.
///
/// Refused with a [WebworkReferenceRefused], before anything is written, when
/// a pasted section cell would make [host] embed itself, or when a rebased
/// locator crosses a storage backend (D3 §2.2). One undo group, labelled
/// [label].
CellRect webworkPasteSheetCells({
  required WebworkSection host,
  required SheetClip clip,
  required CellAddress at,
  WebworkDocumentResolver resolver = const WebworkNoExternalDocuments(),
  ForgeText label = const WebworkStructureText('undo.pasteCellsText.label'),
}) {
  final document = _documentOf(host);
  final rebase = clip is WebworkSheetClip
      ? _rebaser(clip, document, resolver)
      : null;
  _write(
    host,
    clip.pasteWrites(at, move: _mover(rebase)),
    resolver: resolver,
    label: label,
  );
  return clip.pastedAt(at);
}

/// Fills [range] of [host] from its first row ([SheetFill.down]) or
/// first column ([SheetFill.right]), shifting formulas by each target's
/// distance from its source exactly as a paste would (D7 §2.2).
///
/// Returns whether anything changed; a range one row high filled down (or one
/// column wide filled right) has nothing to fill and records nothing. One undo
/// group.
bool webworkFillSheetCells({
  required WebworkSection host,
  required CellRect range,
  required SheetFill direction,
  WebworkDocumentResolver resolver = const WebworkNoExternalDocuments(),
  ForgeText? label,
}) {
  final writes = sheetFillWrites(
    const WebworkSheetCodec().sheetFromSection(host),
    range,
    direction,
    move: _mover(null),
  );
  if (writes.isEmpty) return false;
  return _write(
    host,
    writes,
    resolver: resolver,
    label:
        label ??
        (direction == SheetFill.down
            ? const WebworkStructureText('undo.fillDownText.label')
            : const WebworkStructureText('undo.fillRightText.label')),
  );
}

/// Empties every cell of [range] in [host] (D7 §5.3 *Clear cell*).
///
/// A section cell loses its `$ref` and nothing else: the section itself and
/// [host]'s child slot for it stay, so the section is still in the document,
/// still in the tree, and drawn after the body where the cell no longer places
/// it (D5 §1.1). Returns whether anything changed. One undo entry.
bool webworkClearSheetCells(
  WebworkSection host,
  CellRect range, {
  ForgeText label = const WebworkStructureText('undo.clearCellsText.label'),
}) => _write(host, sheetClearWrites(range), label: label);

/// Writes [height] as row [row]'s D7 §1.1 `rows:` override in [host] — what
/// dragging the row divider sets. Null removes the override, so the row goes
/// back to the §6 default. Returns whether the body changed. One undo entry.
bool webworkSetSheetRowHeight(
  WebworkSection host,
  int row,
  double? height, {
  ForgeText? label,
}) {
  const codec = WebworkSheetCodec();
  final sheet = codec.sheetFromSection(host);
  sheet.setRowHeight(row, height);
  return codec.storeSheetInSection(
        host,
        sheet,
        label:
            label ??
            WebworkStructureText(
              'undo.rowHeightText.label',
              params: {'row': row},
            ),
      ) !=
      null;
}

/// Writes [width] as column [column]'s (0-based) `columns.width` in [host] —
/// what resizing the column sets. Returns whether the body changed. One undo
/// entry. A column past the declared ones is declared, with those before it,
/// since the editor shows and resizes columns no cell has reached yet
/// (D7 §5.1).
bool webworkSetSheetColumnWidth(
  WebworkSection host,
  int column,
  double width, {
  ForgeText? label,
}) {
  const codec = WebworkSheetCodec();
  final sheet = codec.sheetFromSection(host);
  sheet.setColumnWidth(column, width);
  final key = sheet.columns[column].key;
  return codec.storeSheetInSection(
        host,
        sheet,
        label:
            label ??
            WebworkStructureText(
              'undo.columnWidthText.label',
              params: {'column': key},
            ),
      ) !=
      null;
}

WebworkDocument _documentOf(WebworkSection host) {
  if (host.type != WebworkBodyKind.spreadsheet) {
    throw StateError(
      'Section ${host.id} is ${host.type.name}, not spreadsheet',
    );
  }
  final document = host.document;
  if (document == null) throw StateError('Section ${host.id} has no document');
  return document;
}

/// The [SheetCellMover] of a Webwork paste or fill: a formula shifted
/// ([sheetShiftFormula]), and — pasted into another document — a section
/// cell's reference and every cross-section reference in a formula rewritten
/// through [rebase].
SheetCellMover _mover(WebworkRef Function(WebworkRef ref)? rebase) =>
    (cell, {required columns, required rows}) => switch (cell.kind) {
      FormulaCellKind.value => cell,
      FormulaCellKind.embedded =>
        rebase == null ? cell : FormulaCell.embedded(rebase(cell.ref!)),
      FormulaCellKind.formula => FormulaCell.formula(
        sheetShiftFormula(
          cell.formula!,
          columns: columns,
          rows: rows,
          sheet: rebase == null
              ? null
              : (written) {
                  final WebworkRef ref;
                  try {
                    ref = WebworkRef.parse(written);
                  } on FormatException {
                    return null;
                  }
                  return rebase(ref).encode();
                },
        ),
      ),
    };

/// How a reference copied in [clip]'s document is written in [target], or
/// null when nothing changes: the same document, or a document pair whose
/// locators are not both known.
WebworkRef Function(WebworkRef ref)? _rebaser(
  WebworkSheetClip clip,
  WebworkDocument target,
  WebworkDocumentResolver resolver,
) {
  final source = clip.document;
  if (source == null || identical(source, target)) return null;
  final from = clip.locator ?? resolver.locatorOf(source);
  final to = resolver.locatorOf(target);
  if (from == null || to == null) return null;
  return (ref) {
    final written = ref.documentLocator;
    final named = written == null
        ? from
        : webworkAbsoluteLocator(base: from, ref: written);
    if (named == to) return ref.toInternal();
    return ref.toExternal(webworkRelativeLocator(from: to, to: named));
  };
}

/// Writes [writes] (null empties the cell) into [host] with the slots the
/// section cells among them need, as one group. Refuses before writing.
bool _write(
  WebworkSection host,
  Map<CellAddress, FormulaCell?> writes, {
  WebworkDocumentResolver resolver = const WebworkNoExternalDocuments(),
  required ForgeText label,
}) {
  final document = _documentOf(host);
  const codec = WebworkSheetCodec();
  final sheet = codec.sheetFromSection(host);

  final slotted = {for (final child in host.children) child.ref};
  final newSlots = <WebworkRef>[];
  for (final cell in writes.values) {
    final ref = cell?.ref;
    if (ref == null || slotted.contains(ref) || newSlots.contains(ref)) {
      continue;
    }
    webworkCheckReferenceBackend(
      holder: document,
      ref: ref,
      resolver: resolver,
    );
    final cycle = webworkReferenceCycle(
      host: host,
      ref: ref,
      resolver: resolver,
    );
    if (cycle != null) {
      final names = [
        for (final section in cycle)
          section.headline.isNotEmpty ? section.headline : section.id,
      ];
      throw WebworkReferenceRefused(
        WebworkReferenceRefusal.cycle,
        WebworkStructureText(
          'reference.pasteCycleMessage.text',
          params: {'cycle': names},
        ),
        cycle: names,
      );
    }
    newSlots.add(ref);
  }

  // A paste past the last column brings the columns it lands in with it —
  // the codec declares every column a cell sits in.
  sheet.write(writes);

  var changed = false;
  document.runGroup(label, () {
    changed = codec.storeSheetInSection(host, sheet, label: label) != null;
    for (final ref in newSlots) {
      document.insertChild(host.id, null, ref, embedded: true, label: label);
      changed = true;
    }
  });
  return changed;
}
