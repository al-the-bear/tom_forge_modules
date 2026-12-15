import 'package:tom_formula/tom_formula.dart';
import '../model/dataset.dart';
import '../model/rich_text.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import '../model/section.dart';

/// Extracts the plain, searchable text of a section's body (spec_core_model
/// §5.2). Returns the flattened text **without** the headline — the headline is
/// indexed separately by [WebworkSearch].
///
/// Extractors read the format-defined raw `content` maps directly (format spec
/// §7). They deliberately do **not** import the Flutter content-type packages:
/// `tom_webwork_core` is plain Dart and must not depend on
/// `tom_webwork_documents`/`_spreadsheets`/`_calendars`. Consumers MAY override
/// a type's extractor (e.g. to reuse a richer content-type projection) by
/// passing a custom map to [WebworkSearch].
typedef WebworkSectionTextExtractor = String Function(WebworkSection section);

/// The default per-type text extractors. Password and container sections
/// contribute no body text (only their headline is indexed); passwords MUST
/// never expose UserName/Password/URL to the index.
///
/// **Total over `WebworkBodyKind.values`**, and asserted as such, for the
/// reason the §7 projection registry is: a type absent from the map indexes as
/// the empty string, which is indistinguishable from a body that genuinely has
/// no text. `dataset` and `script` were absent exactly that way — D2 §5.2's
/// table was written before D25 and D33 added their types to the enum, and
/// neither spec amended it — so a script's source and a dataset's rows were the
/// two parts of a document that search could not reach. Contributing *nothing*
/// stays a legitimate answer (`container`, `password`); it is now a decision
/// spelled `_extractNone` rather than an omission.
Map<WebworkBodyKind, WebworkSectionTextExtractor>
webworkDefaultSectionTextExtractors() => {
  WebworkBodyKind.richtext: _extractText,
  WebworkBodyKind.spreadsheet: _extractSpreadsheet,
  WebworkBodyKind.list: _extractTodo,
  WebworkBodyKind.kanban: _extractKanban,
  WebworkBodyKind.calendar: _extractCalendar,
  WebworkBodyKind.dataset: _extractDataset,
  WebworkBodyKind.script: _extractScript,
  WebworkBodyKind.md: _extractMarkdown,
  WebworkBodyKind.mindmap: _extractInlineHeadlines,
  WebworkBodyKind.contacts: _extractContacts,
  // A journal's entries and a smart list's matches are items of their own,
  // found under their own ids; the body holds references and a condition.
  WebworkBodyKind.journal: _extractNone,
  WebworkBodyKind.smartlist: _extractNone,
  WebworkBodyKind.container: _extractNone,
  WebworkBodyKind.password: _extractNone,
  // An opaque section (D6 §1): this build cannot say what its body means, so
  // it says nothing, and the headline is what search finds it by.
  WebworkBodyKind.foreign: _extractNone,
};

String _extractNone(WebworkSection section) => '';

/// Markdown: the text (format spec §7.8).
String _extractMarkdown(WebworkSection section) =>
    (section.content[WebworkTextBody.key] as String?) ?? '';

/// Mindmap: the headlines of the ideas at home in it (§7.10).
String _extractInlineHeadlines(WebworkSection section) => [
  for (final child in section.children)
    if (child.isInline) child.item!.headline,
].join(' ');

/// Contacts: each contact's formatted name (§7.12).
String _extractContacts(WebworkSection section) {
  final contacts = section.content['contacts'];
  if (contacts is! List) return '';
  return [
    for (final contact in contacts)
      if (contact is Map && contact['fn'] is String) contact['fn'] as String,
  ].join(' ');
}

/// Dataset: the stored table — column names and cell values (D25 §2.1).
///
/// Derived from the same table the D5 §7 projection builds, so what a user can
/// read in a print is what a user can find in a search. A §2.3 section-backed
/// dataset contributes nothing: its rows live in the sections it selects, which
/// the index already reaches on their own account, so indexing them here would
/// return the same text twice under two section ids.
String _extractDataset(WebworkSection section) =>
    const WebworkDatasetCodec().searchText(WebworkDataset.fromSection(section));

/// Script: the source (D33 §2).
///
/// Indexed like any other body text and for the plain reason — a user looking
/// for the script that calls `formula.rangeSum` is looking for a string in a
/// document. There is no secrecy argument here as there is for a password: a
/// script section's source is displayed in its own editor.
String _extractScript(WebworkSection section) {
  final source = section.content['source'];
  return source is String ? source : '';
}

/// The plain text of a section body, or of the single anchorable sub-unit named
/// by [blockId] (D2 §4.1).
///
/// This is the projection the D11 §8 annotation panel quotes from, and it is
/// here rather than in the panel for the reason the extractors above are here:
/// reading the raw `content` maps is the only way to project *any* section type
/// from a package that may not depend on the content-type packages.
///
/// It also makes the D10 §7 rule structural rather than presentational. A
/// password section's extractor is [_extractNone], so this returns the empty
/// string for one no matter what is asked of it — hiding the quote affordance in
/// the panel is then the second guarantee, not the only one.
///
/// An unresolvable [blockId] yields the empty string rather than falling back to
/// the whole section: quoting the entire body when the quoted block has been
/// deleted would put text in a comment that the user never selected.
String webworkSectionPlainText(WebworkSection section, {String? blockId}) {
  if (blockId == null) {
    final extractor = webworkDefaultSectionTextExtractors()[section.type];
    return extractor == null ? '' : extractor(section);
  }
  return switch (section.type) {
    WebworkBodyKind.richtext => _textBlockRun(section, blockId),
    WebworkBodyKind.spreadsheet => _cellText(section, blockId),
    WebworkBodyKind.list => _inlineItemText(section, blockId),
    WebworkBodyKind.calendar => _listEntryText(
      section,
      'appointments',
      blockId,
      const ['title', 'description', 'location'],
    ),
    WebworkBodyKind.dataset => _datasetRecordText(section, blockId),
    // The four types with no anchorable unit — see [webworkSectionHasBlock],
    // which is where each is decided. Named rather than defaulted so that a
    // tenth type is a compile-time hole here and there alike.
    WebworkBodyKind.kanban ||
    WebworkBodyKind.script ||
    WebworkBodyKind.container ||
    WebworkBodyKind.password ||
    WebworkBodyKind.md ||
    WebworkBodyKind.journal ||
    WebworkBodyKind.mindmap ||
    WebworkBodyKind.smartlist ||
    WebworkBodyKind.contacts ||
    WebworkBodyKind.foreign => '',
  };
}

/// Whether [blockId] names a sub-unit [webworkSectionPlainText] can actually
/// project — the question an **editor** has to answer before reporting a D2
/// §4.1 block selection.
///
/// It exists because the failure it prevents is silent. An unresolvable id
/// quotes as the empty string (see above), so an anchor naming a unit this
/// section does not hold produces an annotation that looks anchored and yields
/// nothing when quoted. An editor's runtime identity is not automatically the
/// stored one — a `text` body written before block ids were stamped gives its
/// nodes fresh ids on every load, none of which are in `content` — so a
/// reporter that simply forwarded what it had selected would record exactly
/// that anchor.
///
/// It resolves through the same per-type lookups [webworkSectionPlainText]
/// does, deliberately: a predicate that agreed with the projection *today* and
/// was maintained separately would be one edit from disagreeing, and the
/// disagreement is invisible in both directions — a false yes anchors nothing,
/// a false no silently downgrades to a section anchor.
///
/// **Which types have a unit at all** is decided here, per type, and the
/// switch is exhaustive so that a new type has to be decided rather than
/// defaulted. Five have one — a `text` block, a `spreadsheet` cell, a `todo`
/// item, a `calendar` appointment of the section's own, a `dataset` record.
/// Four have none, each for a reason of its own rather than by omission:
///
///  * `kanban` — a board's cards are todos that live in **other** sections
///    (C3 bodies) or in the D11 store; the board holds column definitions and,
///    in a manual column, references *to* them. A card therefore already has
///    an anchor, D8 §5.4's `#<section>!<item>`, and it names the todo's
///    section and not the board. A selection on the board is a selection of
///    something the board does not own, so the board reports nothing and a
///    comment about a card is written from the todo's own editor.
///  * `script` — the body is one block scalar (D33 §2). A line is a position
///    in a string that every edit moves, not a unit with an identity, so there
///    is nothing here a comment could stay attached to.
///  * `container` — its units are its child *sections*, and a section anchors
///    as itself (`sectionId` alone).
///  * `password` — D10 §7: section-level annotations only, and never a field.
///  * `md` — a Markdown text: a line is a position in a string, as in a
///    script, until its editor gives the text blocks with ids.
///  * `journal`, `mindmap`, `smartlist` — their entries and nodes are items
///    of their own, anchored as themselves; a smart list holds none.
///  * `contacts` — a contact is not an item and takes no annotation.
///  * `foreign` — its units are a later build's or another program's (D6 §1).
bool webworkSectionHasBlock(WebworkSection section, String blockId) =>
    switch (section.type) {
      WebworkBodyKind.richtext => _findTextBlock(section, blockId) != null,
      WebworkBodyKind.spreadsheet => _findCell(section, blockId) != null,
      WebworkBodyKind.list => _findInlineItem(section, blockId) != null,
      WebworkBodyKind.calendar =>
        _findListEntry(section, 'appointments', blockId) != null,
      WebworkBodyKind.dataset => _findDatasetRecord(section, blockId) != null,
      WebworkBodyKind.kanban ||
      WebworkBodyKind.script ||
      WebworkBodyKind.container ||
      WebworkBodyKind.password ||
      WebworkBodyKind.md ||
      WebworkBodyKind.journal ||
      WebworkBodyKind.mindmap ||
      WebworkBodyKind.smartlist ||
      WebworkBodyKind.contacts ||
      WebworkBodyKind.foreign => false,
    };

/// Text: the delta runs of the block with [blockId] and of its descendants.
String _textBlockRun(WebworkSection section, String blockId) {
  final block = _findTextBlock(section, blockId);
  if (block == null) return '';
  final runs = <String>[];
  void walk(Object? node) {
    if (node is Map) {
      for (final entry in node.entries) {
        if (entry.key == 'insert' && entry.value is String) {
          runs.add(entry.value as String);
        } else {
          walk(entry.value);
        }
      }
    } else if (node is List) {
      for (final item in node) {
        walk(item);
      }
    }
  }

  walk(block);
  return runs.join(' ');
}

/// The stored block JSON with [blockId], at any depth, or null.
Object? _findTextBlock(WebworkSection section, String blockId) {
  Object? find(Object? node) {
    if (node is Map) {
      if (node['id'] == blockId) return node;
      return find(node['children']);
    }
    if (node is List) {
      for (final item in node) {
        final hit = find(item);
        if (hit != null) return hit;
      }
    }
    return null;
  }

  return find(section.content['blocks']);
}

/// The stored cell map at [cellRef] (an A1 reference), or null.
Map<Object?, Object?>? _findCell(WebworkSection section, String cellRef) {
  final cells = section.content['cells'];
  if (cells is! Map) return null;
  final cell = cells[cellRef];
  return cell is Map ? cell : null;
}

/// The inline light item of [section] whose id is [id], or null (format
/// spec §3.7: a list's items are its inline children).
TomItem? _findInlineItem(WebworkSection section, String id) {
  for (final child in section.children) {
    if (child.isInline && child.ref.sectionId == id) return child.item;
  }
  return null;
}

/// A list item's headline and description.
String _inlineItemText(WebworkSection section, String id) {
  final item = _findInlineItem(section, id);
  if (item == null) return '';
  return [item.headline, ?item.description].join(' ');
}

/// The entry of `content[key]` whose `id` is [id], or null.
Map<Object?, Object?>? _findListEntry(
  WebworkSection section,
  String key,
  String id,
) {
  final list = section.content[key];
  if (list is! List) return null;
  for (final entry in list) {
    if (entry is Map && entry['id'] == id) return entry;
  }
  return null;
}

String _cellText(WebworkSection section, String cellRef) {
  final cell = _findCell(section, cellRef);
  if (cell == null) return '';
  final value = cell['value'];
  if (value != null) return '$value';
  final formula = cell['formula'];
  return formula is String ? formula : '';
}

/// Dataset: one record's stored values, in column order.
///
/// Not [_listEntryText], whose field list is fixed per type — a dataset's
/// fields are whatever its schema declares, so the columns come from the same
/// place the §7 table's do. That is the point of routing it through the codec
/// rather than reading `content['records']` here: a quote and a printed row
/// show the same cells in the same order.
String _datasetRecordText(WebworkSection section, String recordId) {
  final found = _findDatasetRecord(section, recordId);
  return found == null
      ? ''
      : const WebworkDatasetCodec().recordText(found.record, found.dataset);
}

/// Dataset: the stored record with [recordId], or null — membership by id, so
/// a record whose cells are all empty still anchors (its text is '', which is
/// not the same fact as its absence). A section-backed dataset stores no
/// records: its rows are the sections it selects, which anchor as themselves.
({WebworkDataset dataset, WebworkDatasetRecord record})? _findDatasetRecord(
  WebworkSection section,
  String recordId,
) {
  final dataset = WebworkDataset.fromSection(section);
  if (!dataset.wellFormed || dataset.sectionBacked) return null;
  final record = dataset.recordById(recordId);
  return record == null ? null : (dataset: dataset, record: record);
}

String _listEntryText(
  WebworkSection section,
  String key,
  String id,
  List<String> fields,
) {
  final entry = _findListEntry(section, key, id);
  if (entry == null) return '';
  return [
    for (final field in fields)
      if (entry[field] is String) entry[field] as String,
  ].join(' ');
}

/// Text: all delta text runs of all blocks (`content.blocks` in the
/// `appflowy-doc/1` dialect). Collects every string `insert` value found
/// anywhere in the block tree; embed/object inserts (non-string) are skipped.
String _extractText(WebworkSection section) {
  // Through the D5 §7 projection, not a walk of its own. This used to descend
  // the stored block tree looking for `insert` strings and join them with
  // spaces — a second flattening of a body the projection already flattens,
  // and one that put a double space between two runs of a single sentence.
  // Blocks are joined with a space because the index is a bag of words; the
  // line structure a reader wants is `plainTextLines`.
  //
  // An embed contributes the headline of the section it names (D6 §5), which
  // the section's own document resolves; one in a document that is not
  // loaded contributes nothing rather than a reference string nobody types.
  final document = section.document;
  final lines = const WebworkRichTextCodec().textLines(
    section.content,
    resolve: document?.resolveRef,
  );
  return lines.where((line) => line.isNotEmpty).join(' ');
}

/// Spreadsheet: the D7 §7 plain-text projection — literal values and formula
/// **source strings** (sources are what users search for), row-major and
/// tab-separated: one line per row from row 1 to the last row holding text,
/// one tab-separated field per column up to the row's last non-empty one.
/// `$ref` cells contribute nothing (the referenced section is indexed on its
/// own), so they read as empty fields.
///
/// Lenient for the reason [_extractTodo] is: a key that is not an A1 address
/// or a cell that is not a mapping is skipped, never thrown on.
String _extractSpreadsheet(WebworkSection section) {
  final cells = section.content['cells'];
  if (cells is! Map) return '';
  final rows = <int, Map<int, String>>{};
  for (final MapEntry(:key, value: cell) in cells.entries) {
    if (key is! String || cell is! Map) continue;
    final CellAddress address;
    try {
      address = CellAddress.parse(key);
    } on FormatException {
      continue;
    }
    final value = cell['value'];
    final formula = cell['formula'];
    final text = value != null
        ? formulaValueOfLiteral(value).display
        : formula is String
            ? formula
            : null;
    if (text == null || text.isEmpty) continue;
    rows.putIfAbsent(address.row, () => {})[address.column] = text;
  }
  if (rows.isEmpty) return '';
  final lastRow = rows.keys.reduce((a, b) => a > b ? a : b);
  return [
    for (var row = 1; row <= lastRow; row++)
      switch (rows[row]) {
        null => '',
        final fields => [
            for (var column = 0;
                column <= fields.keys.reduce((a, b) => a > b ? a : b);
                column++)
              fields[column] ?? '',
          ].join('\t'),
      },
  ].join('\n');
}

/// List: the headline of each inline item — D8 §3.1 indexes item titles and
/// the section headline, not the other facets.
String _extractTodo(WebworkSection section) => [
  for (final child in section.children)
    if (child.isInline) child.item!.headline,
].join(' ');

/// Kanban: column names (`content.columns[].name`).
String _extractKanban(WebworkSection section) {
  final columns = section.content['columns'];
  if (columns is! List) return '';
  final parts = <String>[];
  for (final column in columns) {
    if (column is Map && column['name'] is String) {
      parts.add(column['name'] as String);
    }
  }
  return parts.join(' ');
}

/// Calendar: appointment titles, descriptions, and locations
/// (`content.appointments[]`).
String _extractCalendar(WebworkSection section) {
  final appointments = section.content['appointments'];
  if (appointments is! List) return '';
  final parts = <String>[];
  for (final appointment in appointments) {
    if (appointment is! Map) continue;
    for (final key in const ['title', 'description', 'location']) {
      final value = appointment[key];
      if (value is String) parts.add(value);
    }
  }
  return parts.join(' ');
}
