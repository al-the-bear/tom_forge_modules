import 'package:tom_formula/tom_formula.dart';
import 'package:tom_sheet/tom_sheet.dart';

import '../serialize/plain_text_emitter.dart';
import '../serialize/section_projection.dart';
import '../serialize/serialized_block.dart';
import 'document.dart';
import 'errors.dart';
import 'mutation.dart';
import 'ref.dart';
import 'rich_text.dart' show WebworkEmbedResolver;
import 'section.dart';
import '../formula/sheet_references.dart';
import 'user_message.dart';

/// How a section cell stores its section: the `$ref` string is a
/// [WebworkRef]. `SheetCodec(embedded: webworkSheetEmbeddedCodec)` is the cell
/// mapping of the Webwork strategy, section 5.3 — exactly one of `value`,
/// `formula` or `$ref`.
final SheetEmbeddedCodec webworkSheetEmbeddedCodec = SheetEmbeddedCodec(
  decode: WebworkRef.parse,
  encode: (embedded) => (embedded as WebworkRef).encode(),
);

/// The section a spreadsheet cell embeds.
extension WebworkSheetCellRef on FormulaCell {
  /// The [WebworkRef] of a section cell, or null for any other cell.
  WebworkRef? get ref => switch (embedded) {
    final WebworkRef ref => ref,
    _ => null,
  };
}

/// Codec between a `tom_sheet` [Sheet] and the spreadsheet `content` map of a
/// section (the Webwork strategy, section 5.3): the module's [SheetCodec] with
/// a section cell's `$ref` read as a [WebworkRef], plus what only a section
/// knows — reading and storing a section's body, and the D5 §7 projection.
///
/// Emission is deterministic (columns in listed order, cells sorted by
/// column-then-row) so saves through [tomEmitYamlDocument] are byte-identical.
class WebworkSheetCodec {
  const WebworkSheetCodec();

  static final SheetCodec _sheets = SheetCodec(
    embedded: webworkSheetEmbeddedCodec,
  );

  /// Reads a D1 §7.2 `content` map.
  ///
  /// D7 §1.1 makes a column's key its positional letters, so a `columns` list
  /// whose keys do not run `A`, `B`, … in order is a malformed body and is
  /// refused with a [WebworkFormatException] naming the column (the module's
  /// [SheetColumnKeyException], worded with the spec's rule) — the key is
  /// what every reader takes the column's address from, and one that disagreed
  /// with the position would show a column under the wrong letters and write
  /// its width to the wrong one. [sheetFromSection] adds the section.
  Sheet sheetFromContent(Map<String, Object?> content) {
    try {
      return _sheets.sheetFromContent(content);
    } on SheetColumnKeyException catch (e) {
      throw WebworkFormatException(
        'spreadsheet column ${e.position + 1} has key "${e.key}"; D7 §1.1 '
        'requires its positional letters "${e.expected}"',
      );
    }
  }

  Sheet sheetFromSection(WebworkSection section) {
    if (section.type != WebworkBodyKind.spreadsheet) {
      throw StateError(
        'Section ${section.id} is ${section.type.name}, not spreadsheet',
      );
    }
    try {
      return sheetFromContent(section.content);
    } on WebworkFormatException catch (e) {
      throw e.at(sectionId: section.id);
    }
  }

  /// Emits [sheet] as a D1 §7.2 `content` map.
  ///
  /// `columns` covers every cell: a column a cell sits in but [sheet] does
  /// not declare is emitted bare (`{key}`), with the ones before it, because a
  /// cell in a column the body does not declare is one no grid draws and no
  /// projection prints (D7 §1.1). The editor shows columns past the declared
  /// ones to type into (§5.1), so this is what a first entry in one of them
  /// writes. Columns past the widest cell are never added.
  Map<String, Object?> contentFromSheet(Sheet sheet) =>
      _sheets.contentFromSheet(sheet);

  /// Replaces [section]'s body with [sheet]'s, through the D2 §2.3 mutation
  /// API. Returns the inverse, or null when the body was already this.
  WebworkSectionEdit? storeSheetInSection(
    WebworkSection section,
    Sheet sheet, {
    ForgeText label = const WebworkCoreText('undo.editSheetText.label'),
  }) {
    if (section.type != WebworkBodyKind.spreadsheet) {
      throw StateError(
        'Section ${section.id} is ${section.type.name}, not spreadsheet',
      );
    }
    return webworkWriteContent(section, contentFromSheet(sheet), label: label);
  }

  /// The D5 §7 projection: a table of **computed values, not formulas**.
  ///
  /// Computing them is the whole reason the formula engine lives in
  /// `tom_webwork_core` rather than in the Flutter spreadsheet package. D5 §7's
  /// single serializer runs headless — in an export backend, in a print job,
  /// in an agent tool — and a serializer that could not evaluate would have had
  /// to emit `=A1*2` and call it a table.
  ///
  /// A cell holding an embedded section is **placed at its cell** (D7 §7,
  /// D5 §1.1), in the one form a table allows: a table cell cannot hold a
  /// block stream, so the cell shows the reference label — `↳ ` and the
  /// section's headline, or the reference as written when it does not resolve
  /// — and the section itself follows **immediately after the table**, as a
  /// [WebworkEmbedBlock] the visitor expands there, before anything else of
  /// the host, in cell order (row-major). The visitor owns the expansion (it
  /// owns the depth budget and the ancestor path); the projection names the
  /// position and stops. Formula errors print as their Excel code (`#DIV/0!`),
  /// because a printed sheet that silently blanks its broken cells is worse
  /// than one that admits them.
  ///
  /// [engine] is supplied by a caller that can resolve D7 §2.3 references —
  /// [projectBody] does — and built over the sheet alone otherwise, in which
  /// case a reference into another sheet prints as `#REF!`. [resolve], when
  /// given, names the section a section cell points at, for the label and the
  /// embed's headline.
  List<WebworkSerializedBlock> project(
    Sheet sheet, {
    SheetEngine? engine,
    WebworkEmbedResolver? resolve,
  }) {
    if (sheet.cells.isEmpty) return const [];
    engine ??= SheetEngine(sheet.cells);
    final maxColumn = sheet.cells.keys
        .map((a) => a.column)
        .reduce((a, b) => a > b ? a : b);
    final rows = <List<String>>[];
    final embeds = <WebworkSerializedBlock>[];
    for (var row = 1; row <= sheet.maxRow; row++) {
      final texts = <String>[];
      for (var column = 0; column <= maxColumn; column++) {
        final address = CellAddress(column, row);
        final cell = sheet.cells[address];
        if (cell?.kind == FormulaCellKind.embedded) {
          final ref = cell!.ref!;
          final target = resolve?.call(ref);
          texts.add(_sectionCellLabel(ref, target));
          embeds.add(
            WebworkEmbedBlock(
              ref: ref,
              sectionId: target?.id ?? '',
              headline: target?.headline ?? '',
              blocks: const [],
            ),
          );
        } else {
          texts.add(_cellText(cell, engine, address));
        }
      }
      rows.add(texts);
    }
    return [WebworkTableBlock(rows), ...embeds];
  }

  /// What a section cell shows in a projected table (D7 §7): `↳ ` and the
  /// headline of [target], or the reference as written when there is none.
  static String _sectionCellLabel(WebworkRef ref, WebworkSection? target) {
    final headline = target?.headline;
    return '↳ ${headline == null || headline.isEmpty ? ref.encode() : headline}';
  }

  /// [project] over a `spreadsheet` section — the [WebworkSectionProjection]
  /// the D5 §7 registry binds. A section cell's target is named through the
  /// context's own document and resolver, as the visitor would name it.
  List<WebworkSerializedBlock> projectBody(WebworkProjectionContext context) =>
      project(
        sheetFromSection(context.section),
        engine: webworkSheetEngine(context.section, resolver: context.resolver),
        resolve: (ref) =>
            context.document.resolveRef(ref, resolver: context.resolver),
      );

  /// The plain-text flavor of [project] — derived, never written twice.
  List<String> plainTextLines(Sheet sheet) =>
      const WebworkPlainTextEmitter().emit(project(sheet));

  static String _cellText(
    FormulaCell? cell,
    SheetEngine engine,
    CellAddress address,
  ) => cell == null ? '' : engine.valueOf(address).display;
}
