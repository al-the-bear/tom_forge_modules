/// The findings a document holds by itself (D4 §2.11): its unreadable parts,
/// its references that do not resolve and its reference cycles, its cells
/// that evaluate to an error, and its items' dependencies on items that are
/// not there. Recomputed whole for the document each time it changes; the
/// shell sets the result into [WebworkProblems] per source.
library;

import 'package:tom_formula/tom_formula.dart' show FormulaError, SheetEngine;
import 'package:tom_todo_model/tom_todo_model.dart'
    show TomItem, TomItemChild, TomItemInline;

import '../model/document.dart';
import '../model/item_operations.dart';
import '../model/ref_resolver.dart';
import '../model/section.dart';
import '../model/user_message.dart';
import 'problems.dart';

/// The sources [webworkDocumentProblems] answers.
const webworkDocumentProblemSources = {
  WebworkProblemSource.documentParts,
  WebworkProblemSource.references,
  WebworkProblemSource.formulas,
  WebworkProblemSource.items,
};

/// The findings of [document] at [locator], per source (every source of
/// [webworkDocumentProblemSources] answered, an empty list where it found
/// nothing). [resolver] places references into other documents; [sheetFor]
/// is a spreadsheet section's engine, null where none is followed.
Map<WebworkProblemSource, List<WebworkProblem>> webworkDocumentProblems({
  required String locator,
  required WebworkDocument document,
  WebworkDocumentResolver resolver = const WebworkNoExternalDocuments(),
  SheetEngine? Function(WebworkSection section)? sheetFor,
}) => {
  WebworkProblemSource.documentParts: _parts(locator, document),
  WebworkProblemSource.references: [
    ..._unresolved(locator, document, resolver),
    ..._cycles(locator, document, resolver),
  ],
  WebworkProblemSource.formulas: _formulas(locator, document, sheetFor),
  WebworkProblemSource.items: _items(locator, document),
};

String? _headline(WebworkDocument document, String? sectionId) {
  final headline = document.sections[sectionId]?.headline;
  return headline == null || headline.isEmpty ? null : headline;
}

List<WebworkProblem> _parts(String locator, WebworkDocument document) => [
  for (final error in document.partLoadErrors)
    WebworkProblem(
      source: WebworkProblemSource.documentParts,
      severity: WebworkProblemSeverity.error,
      message: WebworkCoreText(
        'problems.partUnreadableText.label',
        params: {'part': error.part, 'cause': error.cause},
      ),
      anchor: WebworkProblemAnchor(
        documentLocator: locator,
        sectionId: error.sectionId,
        line: error.line,
      ),
    ),
];

/// Every reference of the document that does not resolve — but not one into
/// a document that is only closed: a reference out of the loaded set is no
/// finding about what is loaded.
List<WebworkProblem> _unresolved(
  String locator,
  WebworkDocument document,
  WebworkDocumentResolver resolver,
) => [
  for (final section in document.sections.values)
    for (final child in section.children)
      if (!child.isInline)
        if (resolver.unresolvedFrom(document, child.ref) case final miss?
            when miss.reason != WebworkUnresolvedReason.notLoaded)
          WebworkProblem(
            source: WebworkProblemSource.references,
            severity: WebworkProblemSeverity.error,
            message: miss.message,
            anchor: WebworkProblemAnchor(
              documentLocator: locator,
              sectionId: section.id,
            ),
            headline: _headline(document, section.id),
          ),
];

/// The reference cycles the document's tree runs into: each slot that leads
/// back to a section on its own path from the root, as the Explorer cuts
/// them (D5 §6).
List<WebworkProblem> _cycles(
  String locator,
  WebworkDocument document,
  WebworkDocumentResolver resolver,
) {
  final found = <WebworkProblem>[];
  final reported = <(String, String)>{};
  void walk(WebworkDocument holder, WebworkSection section, Set<String> path) {
    for (final child in section.children) {
      if (child.isInline) continue;
      final target = holder.resolveRef(child.ref, resolver: resolver);
      if (target == null) continue;
      if (path.contains(target.id)) {
        // Named in this document: the slot's holder when it is here,
        // else where the walk left the document.
        if (!identical(holder, document)) continue;
        if (!reported.add((section.id, target.id))) continue;
        found.add(
          WebworkProblem(
            source: WebworkProblemSource.references,
            severity: WebworkProblemSeverity.warning,
            message: WebworkCoreText(
              'problems.referenceCycleText.label',
              params: {
                'section': section.headline.isEmpty
                    ? section.id
                    : section.headline,
                'target': target.headline.isEmpty ? target.id : target.headline,
              },
            ),
            anchor: WebworkProblemAnchor(
              documentLocator: locator,
              sectionId: section.id,
            ),
            headline: _headline(document, section.id),
          ),
        );
        continue;
      }
      walk(target.document ?? holder, target, {...path, target.id});
    }
  }

  final root = document.sections[document.rootId];
  if (root != null) walk(document, root, {root.id});
  return found;
}

List<WebworkProblem> _formulas(
  String locator,
  WebworkDocument document,
  SheetEngine? Function(WebworkSection section)? sheetFor,
) {
  if (sheetFor == null) return const [];
  final found = <WebworkProblem>[];
  for (final section in document.sections.values) {
    if (section.type != WebworkBodyKind.spreadsheet) continue;
    final engine = sheetFor(section);
    if (engine == null) continue;
    final addresses = engine.cells.keys.toList()..sort();
    for (final address in addresses) {
      final value = engine.valueOf(address);
      if (value is! FormulaError) continue;
      found.add(
        WebworkProblem(
          source: WebworkProblemSource.formulas,
          severity: WebworkProblemSeverity.error,
          message: WebworkCoreText(
            'problems.formulaErrorText.label',
            params: {'cell': '$address', 'error': value.token},
          ),
          anchor: WebworkProblemAnchor(
            documentLocator: locator,
            sectionId: section.id,
            cell: '$address',
          ),
          headline: _headline(document, section.id),
        ),
      );
    }
  }
  return found;
}

List<WebworkProblem> _items(String locator, WebworkDocument document) {
  final placed = <String, String>{};
  String sectionOf(String itemId) =>
      placed[itemId] ??= _holderSection(document, itemId);
  return [
    for (final (:itemId, :missing) in document.missingDependencies())
      WebworkProblem(
        source: WebworkProblemSource.items,
        severity: WebworkProblemSeverity.warning,
        message: WebworkCoreText(
          'problems.missingDependencyText.label',
          params: {'item': _itemName(document, itemId), 'missing': missing},
        ),
        anchor: WebworkProblemAnchor(
          documentLocator: locator,
          sectionId: sectionOf(itemId),
        ),
        headline: _headline(document, sectionOf(itemId)),
      ),
    for (final itemId in document.ringingWhenDone())
      WebworkProblem(
        source: WebworkProblemSource.items,
        severity: WebworkProblemSeverity.warning,
        message: WebworkCoreText(
          'problems.ringingWhenDoneText.label',
          params: {'item': _itemName(document, itemId)},
        ),
        anchor: WebworkProblemAnchor(
          documentLocator: locator,
          sectionId: sectionOf(itemId),
        ),
        headline: _headline(document, sectionOf(itemId)),
      ),
    for (final cycle in document.dependencyCycles())
      WebworkProblem(
        source: WebworkProblemSource.items,
        severity: WebworkProblemSeverity.info,
        message: WebworkCoreText(
          'problems.dependencyCycleText.label',
          params: {
            'items': [
              for (final id in cycle) _itemName(document, id),
            ].join(' → '),
          },
        ),
        anchor: WebworkProblemAnchor(
          documentLocator: locator,
          sectionId: sectionOf(cycle.first),
        ),
        headline: _headline(document, sectionOf(cycle.first)),
      ),
  ];
}

String _itemName(WebworkDocument document, String itemId) {
  final headline = document.item(itemId)?.headline ?? '';
  return headline.isEmpty ? itemId : headline;
}

/// The section an item is or sits in: itself when it is a section, else the
/// section whose list holds it.
String _holderSection(WebworkDocument document, String itemId) {
  if (document.sections.containsKey(itemId)) return itemId;
  for (final section in document.sections.values) {
    for (final child in section.children) {
      if (child.isInline && _holds(child.item!, itemId)) return section.id;
    }
  }
  return document.rootId;
}

bool _holds(TomItem item, String id) =>
    item.id == id ||
    (item.container?.children ?? const <TomItemChild>[]).any(
      (child) => child is TomItemInline && _holds(child.item, id),
    );
