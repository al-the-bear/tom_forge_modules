/// A `kanban` section projected over its document (D8 §6), through
/// `tom_board`.
///
/// The board's rules — condition and manual columns, pins leaving condition
/// columns, an empty condition showing nothing, placeholders, sorting — are
/// `tom_board`'s [BoardProjection]. What is Webwork's is what a board projects
/// **over**: the sections the document renders (D8 §6.1, [webworkBoardScope]),
/// each a [BoardRecord] whose items are the item index's entries owned by it —
/// its own todos and the D11 todos anchored on it ([webworkBoardRecord]); the section facets `type` and
/// `category`; the `created` / `updated` sort values a section supplies; and
/// the print projection (D8 §8.1).
library;

import 'package:meta/meta.dart' show visibleForTesting;
import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_board/tom_board.dart';
import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import '../query/index_sections.dart';
import '../categories/category_resolver.dart';
import '../serialize/section_projection.dart';
import '../serialize/serialized_block.dart';
import 'board.dart';
import 'document.dart';
import 'item_index.dart';
import 'ref_resolver.dart';
import 'section.dart';

const _boardCodec = WebworkBoardCodec();

/// The sections a board on [boardSection] projects over (D8 §6.1), keyed by
/// UUID, in **tree order**: every section reachable from [document]'s root
/// through its child slots — embedded or not, internal or transcluded from
/// another document through [documents] — minus the board section itself.
///
/// Reachability is the scope, not membership of the section map: a section the
/// document stores but no slot reaches (an orphan a merge or a broken detach
/// left behind) is not part of what the document renders, so a board does not
/// show it. A transcluded section is part of the rendered tree (D5 §6), so a
/// board does. Keyed by UUID because §5.4 resolves a pinned anchor by UUID
/// over exactly this tree, where UUIDs are unique; the first path that reaches
/// a section wins, which also cuts a `$ref` cycle.
///
/// A reference that does not resolve — a document not loaded, a section gone —
/// contributes nothing; the walk does not load documents, because a projection
/// is synchronous by contract (`WebworkDocumentResolver`).
Map<String, WebworkSection> webworkBoardScope({
  required WebworkDocument document,
  required WebworkSection boardSection,
  WebworkDocumentResolver documents = const WebworkNoExternalDocuments(),
}) {
  final scope = <String, WebworkSection>{};
  final root = document.sections[document.rootId];
  if (root == null) return scope;
  // Iterative pre-order walk: a deep tree must not cost a deep Dart stack.
  final stack = <(WebworkDocument, WebworkSection)>[(document, root)];
  while (stack.isNotEmpty) {
    final (holder, section) = stack.removeLast();
    if (scope.containsKey(section.id)) continue;
    scope[section.id] = section;
    final next = <(WebworkDocument, WebworkSection)>[];
    for (final child in section.children) {
      final ref = child.ref;
      final target = ref.isInternal
          ? holder
          : documents.documentFrom(holder, ref.documentLocator!);
      final reached = target?.sections[ref.sectionId];
      if (target != null && reached != null) next.add((target, reached));
    }
    // Pushed in reverse so the first child is visited first.
    stack.addAll(next.reversed);
  }
  scope.remove(boardSection.id);
  return scope;
}

/// The section facets of the `match:` grammar: the section's type and its
/// effective categories. Every other key reads as unset, which makes an item
/// predicate fail on a section rather than accidentally pass.
TomPropertyLookup webworkSectionLookup(
  WebworkSection section,
  Set<String> categories,
) =>
    (key) => switch (key) {
      WebworkMatchKey.type => [for (final t in section.types()) t.wire],
      WebworkMatchKey.category => categories,
      _ => null,
    };

/// [section] as a board record: titled by its headline, labelled with its
/// effective [categories], its items the item index's [items] owned by it, in
/// the index's order — the section's own todos (origin
/// [WebworkIndexSource.section]) and then the D11 todos anchored on it (origin
/// [WebworkIndexSource.collaboration]). Without [items], the section's own
/// todos ([webworkSectionTodos]).
///
/// Body items first, and that order is the whole of a rule: nothing forbids an
/// anchored todo whose id equals a body item's on the same section — the ids
/// are minted by different subsystems — and a D8 §5.4 anchor cannot say which
/// store it meant, so a pin resolves to the body item, the thing the section
/// itself contains.
///
/// §6.2's "a non-todo section has no items" is about *body* items; a D11 todo
/// hangs off a section of any type, so the anchored todos are read for every
/// section. The store's loaded state only: a bucket not fetched yet is not
/// there and appears on the rebuild its change event triggers.
BoardRecord webworkBoardRecord(
  WebworkSection section,
  Set<String> categories, {
  Iterable<TomIndexEntry<TomItem>>? items,
}) => BoardRecord(
  id: section.id,
  title: section.headline,
  lookup: webworkSectionLookup(section, categories),
  labels: categories,
  payload: section,
  items: [
    if (items == null)
      for (final item in webworkSectionTodos(section))
        BoardItem(item, origin: WebworkIndexSource.section)
    else
      for (final entry in items)
        if (entry.ownerId == section.id)
          BoardItem(entry.payload, origin: entry.origin),
  ],
);

/// The lookup an item of [section] is matched with: the item's properties,
/// then the section facets.
@visibleForTesting
TomPropertyLookup webworkItemLookup(
  WebworkSection section,
  TomItem item,
  Set<String> categories,
) => webworkBoardRecord(section, categories).itemLookup(item);

/// Webwork's sort values: `headline`, `due` and `priority` as every item board
/// has them; `created` and `updated` the section's — an item card borrows its
/// owning section's timestamps, which is what D8 §5.3 specifies (D8 §2.2).
Object? webworkBoardSortValue(BoardCard card, MatchSortKey key) =>
    switch (key) {
      WebworkBoardSortKeys.created => card.section?.created,
      WebworkBoardSortKeys.updated => card.section?.updated,
      _ => boardSortValue(card, key),
    };

/// Projects [boardSection] over [document] (D8 §6.1).
///
/// [documents] resolves the cross-document `$ref`s the tree transcludes; a
/// transcluded section is part of the rendered tree (D5 §6), so it is part of
/// the scope. [today] fixes the day relative `due` windows resolve against
/// (§5.2; default the local date). The cards' items are the item index's
/// (D2 §6a), built over the scope and [annotations], the folder's D11
/// collaboration store: optional because a board must project without a store
/// (a print pass has no shell to get one from), but a board rendered *in the
/// shell* without it silently omits every anchored todo, so the shell always
/// passes one.
BoardProjection webworkBoardProjection({
  required WebworkDocument document,
  required WebworkSection boardSection,
  Board? board,
  DateTime? today,
  WebworkCategoryResolver resolver = const WebworkCategoryResolver(),
  Set<String> documentDefaults = const {},
  TomAnnotationStore? annotations,
  WebworkDocumentResolver documents = const WebworkNoExternalDocuments(),
}) {
  final scope = webworkBoardScope(
    document: document,
    boardSection: boardSection,
    documents: documents,
  );
  // Effective categories per section, resolved inside the document that
  // stores it: a transcluded section's primary path is its own document's
  // (the search index resolves it the same way, D2 §5.1).
  final perDocument = <WebworkDocument, Map<String, Set<String>>>{};
  Set<String> categoriesOf(WebworkSection section) =>
      (perDocument[section.document ?? document] ??= resolver
          .effectiveByPrimaryPath(
            section.document ?? document,
            documentDefaults: documentDefaults,
          ))[section.id] ??
      const <String>{};
  final items = WebworkItemIndex.build(
    sections: scope.values.toList(),
    annotations: annotations,
  ).entries;
  final byOwner = <String, List<TomIndexEntry<TomItem>>>{};
  for (final entry in items) {
    byOwner.putIfAbsent(entry.ownerId, () => []).add(entry);
  }
  return BoardProjection.build(
    board: _resolveItemPins(
      board ?? _boardCodec.boardFromSection(boardSection),
      scope.values,
      items,
    ),
    source: InMemoryBoardSource([
      for (final section in scope.values)
        webworkBoardRecord(
          section,
          categoriesOf(section),
          items: byOwner[section.id] ?? const [],
        ),
    ]),
    today: today,
    sortValue: webworkBoardSortValue,
  );
}

/// The board [boardSection] stores (or [board]), with every pin resolved as
/// the projection resolves it: a pin `#<id>` naming an item of the board's
/// scope (D8 §6.1) becomes the item anchor of the section holding it.
///
/// What an edit of the board must start from: a card carries its resolved
/// anchor, so moving or unpinning it compares against resolved pins; the codec
/// writes an item anchor back as `#<id>` (D1 §7.4).
Board webworkResolvedBoard({
  required WebworkDocument document,
  required WebworkSection boardSection,
  Board? board,
  TomAnnotationStore? annotations,
  WebworkDocumentResolver documents = const WebworkNoExternalDocuments(),
}) {
  final scope = webworkBoardScope(
    document: document,
    boardSection: boardSection,
    documents: documents,
  ).values;
  return _resolveItemPins(
    board ?? _boardCodec.boardFromSection(boardSection),
    scope,
    WebworkItemIndex.build(
      sections: scope.toList(),
      annotations: annotations,
    ).entries,
  );
}

/// [board] with each pin `#<id>` that names an item rather than a section
/// given the section that holds the item (D1 §7.4: a pin names a
/// section and a light item alike), so `tom_board` resolves it as an item pin.
/// An item is a section's inline item or an entry of the item index [items]
/// owned by a section of the scope; an id both name is the inline item's
/// (D8 §6.2's body-first rule). A copy: the caller's board is left as it is.
Board _resolveItemPins(
  Board board,
  Iterable<WebworkSection> scope,
  Iterable<TomIndexEntry<TomItem>> items,
) {
  final holders = <String, String>{};
  final sections = <String>{};
  for (final section in scope) {
    sections.add(section.id);
    for (final child in section.children) {
      if (child.isInline) holders[child.ref.sectionId] = section.id;
    }
  }
  for (final entry in items) {
    if (sections.contains(entry.ownerId)) {
      holders.putIfAbsent(entry.id, () => entry.ownerId);
    }
  }
  BoardAnchor resolve(BoardAnchor anchor) {
    if (anchor.isItem || sections.contains(anchor.recordId)) return anchor;
    final holder = holders[anchor.recordId];
    return holder == null
        ? anchor
        : BoardAnchor(recordId: holder, itemId: anchor.recordId);
  }

  return Board(
    sort: board.sort,
    columns: [
      for (final column in board.columns)
        column.manual
            ? BoardColumn.manual(
                name: column.name,
                milestone: column.milestone,
                order: [for (final a in column.order) resolve(a)],
              )
            : column,
    ],
  );
}

/// What a board card is in Webwork's terms.
extension WebworkBoardCardFacts on BoardCard {
  /// The card's section; null for a placeholder.
  WebworkSection? get section => record?.payload as WebworkSection?;

  /// The section a card names (its anchor's record id).
  String get sectionId => recordId;

  /// Where an item card's todo is stored — a C3 section body or a D11
  /// collaboration bucket — or null for a section card or a placeholder.
  ///
  /// Carried rather than re-derived, and that is the point: the two look
  /// identical on the board (§6.2) and behave differently in two places. D8
  /// §3.4 promotion moves an item **out of `content.items`**, which an
  /// anchored todo was never in, and the undo history is the document's,
  /// which a store write does not reach. A surface that guessed the origin
  /// from `section.type` would be wrong for every todo anchored on a todo
  /// section, which is the ordinary case.
  WebworkIndexSource? get source => origin as WebworkIndexSource?;

  /// The owning section's effective categories (D8 §6.3 chips).
  Set<String> get categories => labels;
}

/// The D8 §8.1 / D5 §7 projection: **one heading per column** at local level 2
/// (the section headline is 1), then the card **titles** as a list. Cards do
/// not expand — printing a projection prints the projection, not copies of
/// what it projects. The heading level is local and un-rebased; D5 §6 rebasing
/// happens in the visitor, which is the only thing that knows the host level.
List<WebworkSerializedBlock> webworkBoardBlocks(BoardProjection projection) => [
  for (final column in projection.columns) ...[
    WebworkHeadingBlock(2, column.column.name),
    for (final card in column.cards)
      WebworkListItemBlock(
        card.title,
        // Only item cards carry a status; a section or placeholder card is a
        // plain bullet, not an unchecked box.
        checked: card.kind == BoardCardKind.item ? card.item!.isDone : null,
      ),
  ],
];

/// The [WebworkSectionProjection] the D5 §7 registry binds for `kanban`.
List<WebworkSerializedBlock> webworkProjectBoardBody(
  WebworkProjectionContext context,
) => webworkBoardBlocks(
  webworkBoardProjection(
    document: context.document,
    boardSection: context.section,
    today: context.today,
    documents: context.resolver,
  ),
);
