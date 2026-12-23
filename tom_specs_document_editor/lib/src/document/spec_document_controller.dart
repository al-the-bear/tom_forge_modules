import 'dart:async';
import 'dart:convert' show LineSplitter, utf8;

import 'package:crypto/crypto.dart' show sha256;

import 'package:flutter/foundation.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show forgeTypingPause;
import 'package:tom_forge_core/tom_forge_undo.dart'
    show DefaultUndoManager, UndoEntry;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show
        NotationReadingModes,
        SpecNodeCreator,
        SpecReadableHeader,
        SpecStripMerge,
        SpecStripMergeResult,
        SomMetaTree,
        SpecDocumentMarkdown,
        SpecSectionIdCollision,
        SpecValidationError,
        buildSomMetaTree,
        generateListItemSectionId,
        validateDocument;

import '../structure/review_store.dart';
import '../structure/spec_model.dart';
import 'docspecs_file.dart';
import 'markdown_document.dart';
import 'spec_change_log.dart';
import 'spec_diagnostics.dart';
import 'spec_document.dart';
import 'spec_search_hit.dart';
import '../specs_document_editor_texts.dart';
import '../specs_document_editor_trail.dart';

/// A node located by [SpecDocumentController.resolve]: the structural meaning of
/// a section-ID path against the `SpecModel` graph.
class ResolvedNode {
  /// The full section-ID path this node was resolved from.
  final String path;

  /// The render kind of the node (the field's kind, or [SpecFieldKind.complex]
  /// for a document root / list element class).
  final SpecFieldKind kind;

  /// The class/element type name this node carries, when it has one.
  final String? type;

  /// The field this node corresponds to (null for a document root).
  final SpecField? field;

  /// The class this node *is* (for roots, complex fields, and list elements).
  final SpecClass? cls;

  /// Whether this node is an individual element of a list (a `-N` suffix).
  final bool isListItem;

  ResolvedNode({
    required this.path,
    required this.kind,
    this.type,
    this.field,
    this.cls,
    this.isListItem = false,
  });
}

/// A projection anchor found along a structural path
/// (`tom_specs_editor_specification.md` §14, N12): the section id of the
/// deepest annotated class on the path, and the index of the segment it was
/// found at. Shared by [SpecDocumentController.canonicalPathFor] (which
/// re-roots on the id) and [SpecDocumentController.storagePathFor] (which
/// re-roots on the master's structural path), so the two can never disagree
/// about *which* section a path names.
class _PathAnchor {
  const _PathAnchor(this.sectionId, this.index);

  final String sectionId;
  final int index;
}

/// The single document controller shared by the UI and the agent tools
/// (`tom_specs_editor_specification.md` §8).
///
/// It wraps the read-only [SpecModel] (schema), the live sparse [SpecDocument]
/// (instance values), and the [ReviewStore] (structural review). Every mutation
/// the agent tools perform routes through here so the UI and the tools see the
/// same state; edits [notifyListeners] so the document editor re-renders.
///
/// The model is supplied as a [Future] so the host can construct the controller
/// synchronously during bootstrap; callers [ensureLoaded] before touching
/// schema-dependent operations.
class SpecDocumentController extends ChangeNotifier {
  SpecDocumentController({
    required Future<SpecModel> modelFuture,
    required this.review,
    SpecDocument? document,
    this.defaultOutlineDepth = 2,
    SpecChangeLog? changeLog,
    int maxSnapshots = 50,
    bool strictHeadlineEditing = true,
    bool strictValidation = false,
    NotationReadingModes readingModes = const NotationReadingModes(),
    SpecDocumentTexts? texts,
  }) : _modelFuture = modelFuture,
       texts = texts ?? SpecDocumentTexts(),
       document = document ?? SpecDocument(),
       changeLog = changeLog ?? SpecChangeLog(),
       strictHeadlineEditing = ValueNotifier<bool>(strictHeadlineEditing),
       strictValidation = ValueNotifier<bool>(strictValidation),
       readingModes = ValueNotifier<NotationReadingModes>(readingModes),
       _undo = DefaultUndoManager(maxEntries: maxSnapshots) {
    _savedState = this.document.captureState();
    _savedFingerprint = _savedState.fingerprint;
    readOnly.addListener(_onReadOnlyChanged);
  }

  /// The editor's texts and grades, read under the scope this controller was
  /// constructed in: an application constructs it inside the scope it mounts
  /// `tom_specs_document_editor`'s texts and authorization declarations
  /// under (by default the package's name), and every view of the document
  /// reads through it.
  final SpecDocumentTexts texts;

  /// Whether the document takes no edit: set by the host while the user may
  /// only read it (Forge's authorization grade `read`,
  /// `tom_specs_editor_specification.md` §4.5). While it is true every
  /// mutator of this controller refuses with a [SpecDocumentReadOnlyError] —
  /// content, form fields, headlines, item ids, list items, children, review
  /// entries, typing, the Markdown import, undo and redo do nothing — whoever
  /// calls it, the UI or an agent's tool; the tree shows its fields read-only
  /// and its changing controls disabled. Reading, navigating, searching,
  /// validating, exporting, selecting and copying keep working, and so does
  /// loading a document from outside (a reload is no edit).
  final ValueNotifier<bool> readOnly = ValueNotifier<bool>(false);

  /// Whether [readOnly] is set.
  bool get isReadOnly => readOnly.value;

  void _onReadOnlyChanged() {
    // A typing gesture in progress ends as it stands: what was typed before
    // the switch stays one undo entry.
    if (readOnly.value) endTyping();
    notifyListeners();
  }

  /// Throws a [SpecDocumentReadOnlyError] naming [what] while [readOnly] is
  /// set.
  void _refuseWhileReadOnly(String what) {
    if (readOnly.value) throw SpecDocumentReadOnlyError(what);
  }

  final Future<SpecModel> _modelFuture;

  /// Editor "strict" mode (YRD9): when `true`, headline/id editing is offered
  /// only on list-entry sections; fixed sections show their effective default
  /// headline read-only. When `false`, headlines are editable everywhere. The
  /// document tree listens to this notifier so a preference change re-renders
  /// the header controls without rebuilding the controller. It gates *writes*
  /// only — no document/format change of its own.
  final ValueNotifier<bool> strictHeadlineEditing;

  /// Editor "strict mode" for **document validation** (csmc9): when `true`, the
  /// document editor runs the canonical runtime document validator
  /// ([validateDocument]) over the live document on load and after every edit,
  /// and surfaces each [SpecValidationError] as a diagnostic badge on the
  /// section it anchors on (including `oneOfCaseMismatch` and the
  /// cross-registry `danglingReference`). When `false`, no
  /// validation runs and no diagnostics show. It is a pure read-only overlay —
  /// it never blocks or mutates an edit. Distinct from [strictHeadlineEditing],
  /// which gates headline/id *writes* (YRD9).
  final ValueNotifier<bool> strictValidation;

  /// The reader's reading modes (`tom_specs_editor_specification.md` §13):
  /// the mode each kind of the reading notation is shown in by a value's read
  /// view, and the *show all marked text* switch. The host keeps them in its
  /// preferences and listens here for the toolbar switch; they are never part
  /// of the document or its review state.
  final ValueNotifier<NotationReadingModes> readingModes;

  /// Sets the *show all marked text* switch of [readingModes].
  void setReadingShowAll(bool value) {
    readingModes.value = readingModes.value.withShowAll(value);
  }

  /// The structural-review store (shared with the structure browser).
  final ReviewStore review;

  /// The live, sparse document instance.
  final SpecDocument document;

  /// Default recursion depth for [outline] when the caller omits one.
  final int defaultOutlineDepth;

  /// The agent change log (`tom_specs_editor_specification.md` §9): records
  /// every mutation; resets on save.
  final SpecChangeLog changeLog;

  /// The snapshot-based undo stack (`tom_specs_editor_specification.md` §10),
  /// capped at `maxSnapshots` entries.
  final DefaultUndoManager _undo;

  /// The document state as of the last save (or load) — the review's base pane
  /// (`baseAtLastSave`, `tom_specs_editor_specification.md` §9) and the dirty
  /// reference (`tom_specs_editor_specification.md` §10).
  late SpecDocumentState _savedState;
  late String _savedFingerprint;

  /// The active agent turn id, or `null` when the user is editing freely. Edits
  /// made during a turn share this id so the change log groups them and the
  /// undo stack collapses them into one step
  /// (`tom_specs_editor_specification.md` §9, §10).
  String? _currentTurnId;

  /// Per-edit counter feeding synthetic turn ids for free user edits.
  int _editSeq = 0;

  /// Monotonic id source for change-log entries.
  int _entrySeq = 0;

  SpecModel? _model;

  /// The resolved model. Only valid after [ensureLoaded] has completed.
  SpecModel get model => _model!;

  /// Whether the model future has resolved — synchronous callers (e.g. the
  /// `${file}` placeholder provider, OE-12) check this before touching
  /// schema-dependent operations like [exportMarkdown].
  bool get isModelLoaded => _model != null;

  /// Loads and caches the model future on first use, then binds both stores to
  /// [storagePathFor] so every projection route folds onto one entry
  /// (`tom_specs_editor_specification.md` §14).
  ///
  /// The binding waits for the model because the mapping is derived from it.
  /// Both stores tolerate being written before that: [storagePathFor] is the
  /// identity while the model is unresolved (there is nothing to fold before a
  /// model exists), and both stores re-key whatever they already hold when the
  /// mapper arrives.
  Future<SpecModel> ensureLoaded() async {
    if (_model != null) return _model!;
    _model = await _modelFuture;
    document.installPathNormalizer(storagePathFor);
    review.installKeyMapper(storagePathFor);
    return _model!;
  }

  // --- `tom_specs_editor_specification.md` §14 root navigation (step 20) -----

  /// The section id / type name of the document root the editor renders, or
  /// `null` for the default (the Solution Blueprint master). Driven by the
  /// `tom_specs_editor_specification.md` §14 root navigator; the editor
  /// projects the *same* shared [document] through the chosen root, so
  /// switching roots never copies or forks data.
  String? _activeRootType;

  /// The active root selector (section id or type name), or `null` for default.
  String? get activeRootType => _activeRootType;

  /// Selects the active document root by section id or type name (`null` =
  /// default). A no-op when unchanged; otherwise [notifyListeners] so the
  /// navigator highlight and the document tree re-render together over the one
  /// shared document.
  void setActiveRoot(String? rootType) {
    if (_activeRootType == rootType) return;
    _activeRootType = rootType;
    specsDocumentEditorTrail('root ${rootType ?? '(first)'}');
    notifyListeners();
  }

  // --- `tom_specs_editor_specification.md` §14 cross-projection
  // --- identity (N12, OE-18) -------------------------------------------------

  /// Whether [rootSeg] names a *projection* root — one of the thirteen roots
  /// that project over the Solution Blueprint (the twelve Phase-3
  /// `@Document(basedOn: [SolutionBlueprint])` documents plus
  /// `D13CodeSpecsProjection`, the Phase-4 code-generation projection) —
  /// rather than the Solution Blueprint master itself.
  ///
  /// Solution Blueprint (`type == 'SolutionBlueprint'` or `sectionId == 'SBP'`)
  /// is the source of truth; every other root projects a subset of the
  /// blueprint's sections. Returns `false` for an unknown [rootSeg].
  bool isProjectionRoot(String rootSeg) {
    final root = _rootBySeg(rootSeg);
    if (root == null) return false;
    return !(root.type == 'SolutionBlueprint' || root.sectionId == 'SBP');
  }

  /// Maps a structural [path] to its **canonical** form, anchored on the deepest
  /// section that carries a stable section id *and* a projection annotation
  /// (`@MapsTo` / `@DetailedIn`) — the N12 projection→PD binding.
  ///
  /// A projection root (e.g. `RequirementsSpecification`) aggregates the *same*
  /// SBP00 classes the master uses. When such an aggregated class is annotated,
  /// its unique class section id identifies the one shared underlying section
  /// regardless of which root the editor reached it through. So
  /// `RSP/functionalRequirements` and `SBP/systemOverview/requirements/
  /// functionalRequirements` both canonicalize to `FR/…`, naming the identical
  /// node.
  ///
  /// Segments *below* the anchor are preserved verbatim, so list items and
  /// nested fields keep their relative position under the shared section. A path
  /// whose deepest annotated+section-id'd class is the root itself (or that has
  /// none — purely structural, unannotated classes) is returned unchanged: those
  /// stay route-local, which is what keeps per-document instances of an
  /// *unannotated* shared class (e.g. each document's own `DocumentHeader`)
  /// distinct rather than conflated.
  ///
  /// This is the **identity** primitive — it answers "are these two routes the
  /// same section?" in a root-independent name. It is not the storage key:
  /// values and reviews are keyed by [storagePathFor], which resolves the same
  /// anchor but re-roots it on the master's structural path (so the store stays
  /// a prefix-consistent tree).
  String canonicalPathFor(String path) {
    final segs = path.split('/');
    final anchor = _anchorOf(segs);
    if (anchor == null) return path;
    final below = segs.sublist(anchor.index + 1);
    return [anchor.sectionId, ...below].join('/');
  }

  /// Maps a structural [path] to the **storage key** the value store and the
  /// [ReviewStore] hold it under: the same anchor [canonicalPathFor] finds, but
  /// re-rooted on where that anchored section sits in the **Solution Blueprint
  /// master** tree.
  ///
  /// So `RSP/functionalRequirements` and
  /// `SBP/systemOverview/requirements/functionalRequirements` both store as the
  /// latter — one entry, edited identically from either route
  /// (`tom_specs_editor_specification.md` §14, N12). A path with no anchor (a
  /// route-local unannotated class such as each document's own
  /// `DocumentHeader`, or a bare root segment) is returned unchanged and stays
  /// route-local.
  ///
  /// **Why the master path and not the bare anchor id.** The store's emptiness
  /// and purge logic is a prefix scan, so its key space has to be a tree: a
  /// subtree of paths must map to a subtree of keys. Anchor-id-rooted canonical
  /// paths are *not* — everything above the anchor is replaced, so
  /// `hasValuesUnder('SBP/systemOverview')` would stop seeing a value stored
  /// under `FR/…`. Master structural paths are the fixed point of that
  /// requirement: the rewrite is the identity on the master route, every
  /// projection route folds *into* the master tree rather than out of it, and
  /// prefix scans keep working untouched. It is also the key space the
  /// `*.docspecs.yaml` codec, the document validator, the markdown codec and
  /// [SpecNodeCreator] already walk, so they all see projection edits for free.
  ///
  /// Idempotent and prefix-preserving, as [SpecDocument.pathNormalizer]
  /// requires. Before the model resolves there is nothing to fold, so the
  /// mapping is the identity; [ensureLoaded] re-keys both stores once it can
  /// answer properly. Memoized from then on — the model is immutable once
  /// loaded, so a path's key never changes again.
  String storagePathFor(String path) {
    if (!isModelLoaded) return path;
    return _storagePathCache[path] ??= _computeStoragePath(path);
  }

  final Map<String, String> _storagePathCache = {};

  String _computeStoragePath(String path) {
    final segs = path.split('/');
    final anchor = _anchorOf(segs);
    if (anchor == null) return path;
    final masterBase = _masterPathBySectionId()[anchor.sectionId];
    // No master home (a projection-local annotated class — a
    // `tom_specs_editor_specification.md` §14 pure-projection invariant
    // violation): keep the path route-local rather than invent a key outside
    // the structural tree.
    if (masterBase == null) return path;
    final below = segs.sublist(anchor.index + 1);
    return [masterBase, ...below].join('/');
  }

  /// The deepest projection anchor along [segs] — the last segment whose
  /// resolved class carries **both** a section id and a projection annotation
  /// (`@MapsTo` / `@DetailedIn`) — or `null` when the path has none.
  ///
  /// The scan **stops at the first list item**. Below an item, identity is
  /// positional (which item), not class-level: anchoring there would collapse
  /// every item of the list onto one key. The item's own suffix is instead
  /// carried verbatim under the anchor that owns the list.
  _PathAnchor? _anchorOf(List<String> segs) {
    if (segs.isEmpty) return null;
    _PathAnchor? anchor;
    var acc = '';
    for (var i = 0; i < segs.length; i++) {
      acc = i == 0 ? segs[0] : '$acc/${segs[i]}';
      final node = resolve(acc);
      if (node == null) break;
      if (node.isListItem) break;
      final cls = node.cls;
      if (cls != null &&
          cls.sectionId != null &&
          (cls.mapsTo != null || cls.detailedIn != null)) {
        anchor = _PathAnchor(cls.sectionId!, i);
      }
    }
    return anchor;
  }

  Map<String, String>? _masterPathIndex;

  /// Section id → its structural path in the **Solution Blueprint master**
  /// tree, built once per model. Only single-valued (root and complex) field
  /// steps are walked: a list element class has no fixed path (its identity is
  /// the `-N` item suffix), and [_anchorOf] never anchors below an item, so
  /// such a class can never be looked up here.
  Map<String, String> _masterPathBySectionId() =>
      _masterPathIndex ??= _buildMasterPathIndex();

  Map<String, String> _buildMasterPathIndex() {
    final index = <String, String>{};
    final master = model.roots.firstWhere(
      (r) => r.type == 'SolutionBlueprint' || r.sectionId == 'SBP',
      orElse: () => model.roots.first,
    );
    // Visited classes are never revisited: the first (document-order) path a
    // class is reached by is its home, and every class beneath it was recorded
    // from there. That also bounds the walk linearly over a shared DAG.
    final visited = <String>{};
    void walk(SpecClass? cls, String path) {
      if (cls == null || !visited.add(cls.name)) return;
      final id = cls.sectionId;
      // First occurrence wins: `@SectionId` is globally unique
      // (`tom_specs_model_rules.md` §10.2), so a second hit would be a model
      // defect, not a legitimate second home.
      if (id != null) index.putIfAbsent(id, () => path);
      for (final f in cls.fields) {
        if (f.kind != SpecFieldKind.complex) continue;
        walk(model.classNamed(f.type), '$path/${_segOf(f)}');
      }
    }

    walk(model.classNamed(master.type), _rootSeg(master));
    return index;
  }

  // --- Layer A: schema lookups -----------------------------------------------

  /// The class identified by [id], which may be a class name or a section id.
  SpecClass? classById(String id) {
    final byName = model.classes[id];
    if (byName != null) return byName;
    for (final c in model.classes.values) {
      if (c.sectionId == id) return c;
    }
    return null;
  }

  // --- Path resolution -------------------------------------------------------

  String _segOf(SpecField f) => f.sectionId ?? f.name;
  String _rootSeg(SpecRoot r) => r.sectionId ?? r.type;

  SpecRoot? _rootBySeg(String seg) {
    for (final r in model.roots) {
      if (_rootSeg(r) == seg || r.type == seg) return r;
    }
    return null;
  }

  /// Resolves a section-ID [path] to its structural meaning, or `null` if no
  /// such node exists. The first segment is a document root; each subsequent
  /// segment is a field's section id/name, or a `<listSeg>-<n>` list item.
  ResolvedNode? resolve(String path) {
    final segs = path.split('/');
    if (segs.isEmpty) return null;
    final root = _rootBySeg(segs.first);
    if (root == null) return null;

    SpecClass? cur = model.classNamed(root.type);
    var node = ResolvedNode(
      path: segs.first,
      kind: SpecFieldKind.complex,
      type: root.type,
      cls: cur,
    );
    var acc = segs.first;

    for (final seg in segs.skip(1)) {
      if (cur == null) return null;
      SpecField? field;
      String? itemSuffix;

      for (final f in cur.fields) {
        if (_segOf(f) == seg) {
          field = f;
          break;
        }
      }
      if (field == null) {
        final dash = seg.lastIndexOf('-');
        if (dash > 0) {
          final base = seg.substring(0, dash);
          final suffix = seg.substring(dash + 1);
          if (int.tryParse(suffix) != null) {
            for (final f in cur.fields) {
              if (_segOf(f) == base && f.kind == SpecFieldKind.list) {
                field = f;
                itemSuffix = suffix;
                break;
              }
            }
          }
        }
      }
      if (field == null) return null;

      acc = '$acc/$seg';
      if (itemSuffix != null) {
        cur = model.classNamed(field.elementType);
        node = ResolvedNode(
          path: acc,
          kind: SpecFieldKind.complex,
          type: field.elementType,
          field: field,
          cls: cur,
          isListItem: true,
        );
      } else {
        switch (field.kind) {
          case SpecFieldKind.complex:
            cur = model.classNamed(field.type);
            node = ResolvedNode(
              path: acc,
              kind: field.kind,
              type: field.type,
              field: field,
              cls: cur,
            );
          case SpecFieldKind.list:
            cur = null; // a deeper segment must use a `-n` item suffix
            node = ResolvedNode(
              path: acc,
              kind: field.kind,
              type: field.elementType,
              field: field,
            );
          default:
            cur = null;
            node = ResolvedNode(
              path: acc,
              kind: field.kind,
              type: field.type ?? field.contentType,
              field: field,
            );
        }
      }
    }
    return node;
  }

  // --- Layer B: live outline -------------------------------------------------

  /// A compact outline of the live document beneath [rootId] (a root section id
  /// or type name), to [depth] levels. Each node carries its path, kind, type,
  /// and — for lists — the live item count and item children.
  Map<String, Object?>? outline(String rootId, {int? depth}) {
    final root = _rootBySeg(rootId);
    if (root == null) return null;
    final cls = model.classNamed(root.type);
    final maxDepth = depth ?? defaultOutlineDepth;
    return {
      'id': _rootSeg(root),
      'type': root.type,
      'kind': SpecFieldKind.complex.name,
      if (cls != null)
        'children': _outlineClass(cls, _rootSeg(root), maxDepth, {root.type}),
    };
  }

  List<Map<String, Object?>> _outlineClass(
    SpecClass cls,
    String parentPath,
    int depth,
    Set<String> seenTypes,
  ) {
    final out = <Map<String, Object?>>[];
    for (final f in cls.fields) {
      final path = '$parentPath/${_segOf(f)}';
      final node = <String, Object?>{
        'id': path,
        'name': f.name,
        'kind': f.kind.name,
      };
      switch (f.kind) {
        case SpecFieldKind.list:
          final items = document.listItems(path);
          node['count'] = items.length;
          if (f.elementType != null) node['elementType'] = f.elementType;
          final elem = model.classNamed(f.elementType);
          if (depth > 1 && elem != null && items.isNotEmpty) {
            final nextSeen = {...seenTypes};
            final recursive = !nextSeen.add(f.elementType!);
            node['items'] = [
              for (final itemPath in items)
                {
                  'id': itemPath,
                  'kind': SpecFieldKind.complex.name,
                  'type': f.elementType,
                  if (recursive)
                    'recursive': true
                  else
                    'children': _outlineClass(
                      elem,
                      itemPath,
                      depth - 1,
                      nextSeen,
                    ),
                },
            ];
          }
        case SpecFieldKind.complex:
          final nested = model.classNamed(f.type);
          if (f.type != null) node['type'] = f.type;
          if (depth > 1 && nested != null) {
            final nextSeen = {...seenTypes};
            if (nextSeen.add(f.type!)) {
              node['children'] = _outlineClass(
                nested,
                path,
                depth - 1,
                nextSeen,
              );
            } else {
              node['recursive'] = true;
            }
          }
        case SpecFieldKind.form:
          node['fields'] = [for (final ff in f.formFields) ff.name];
        case SpecFieldKind.enumValue:
          node['enumValues'] = f.enumValues;
        case SpecFieldKind.content:
        case SpecFieldKind.section:
        case SpecFieldKind.scalar:
          if (f.type != null) node['type'] = f.type;
      }
      out.add(node);
    }
    return out;
  }

  /// Cardinality/identity metadata for the node at [path] (Layer B, no body).
  Map<String, Object?>? sectionMeta(String path) {
    final node = resolve(path);
    if (node == null) return null;
    final meta = <String, Object?>{
      'id': node.path,
      'kind': node.kind.name,
      if (node.type != null) 'type': node.type,
    };
    final f = node.field;
    if (f != null) {
      meta['name'] = f.name;
      if (f.kind == SpecFieldKind.list) {
        meta['count'] = document.listItems(node.path).length;
        if (f.elementType != null) meta['elementType'] = f.elementType;
      }
      if (f.kind == SpecFieldKind.form) {
        meta['fields'] = [for (final ff in f.formFields) ff.name];
      }
      if (f.kind == SpecFieldKind.enumValue) {
        meta['enumValues'] = f.enumValues;
      }
    }
    return meta;
  }

  // --- csmc9 strict-mode document validation ---------------------------------

  /// Runs the canonical runtime document validator ([validateDocument]) over the
  /// live [document] against the resolved [model], returning every
  /// [SpecValidationError] in the runtime's stable order. Returns an empty list
  /// when the model has not resolved yet (validation is schema-dependent) — the
  /// caller [ensureLoaded]s before relying on it, but the guard keeps a
  /// pre-load call safe. The full result covers every [SpecValidationCode]
  /// (`danglingPath`, `kindMismatch`, `unknownFormField`, `minItems`,
  /// `oneOfCaseMismatch`).
  List<SpecValidationError> validate() {
    if (_model == null) return const [];
    return validateDocument(_model!, document);
  }

  /// The [validate] result grouped by the section path each error anchors on,
  /// so the document editor can slice out the diagnostics for a single section
  /// header in one lookup. The `oneOfCaseMismatch` for a mis-selected subsection
  /// is keyed on that subsection's path, so it surfaces on the offending node.
  Map<String, List<SpecValidationError>> validationByPath() {
    final byPath = <String, List<SpecValidationError>>{};
    for (final err in validate()) {
      (byPath[err.path] ??= <SpecValidationError>[]).add(err);
    }
    return byPath;
  }

  /// The reading notation's findings in every value of the document (each
  /// content value and form field, [notationDiagnostics]); counted with
  /// [validate]'s findings by the strict-mode switch.
  List<SpecDiagnostic> notationFindings() => [
    for (final path in document.contentPaths)
      ...notationDiagnostics(path, document.content(path)),
    for (final path in document.formPaths)
      for (final field in document.formFieldNames(path))
        ...notationDiagnostics(
          path,
          document.formField(path, field),
          field: field,
        ),
  ];

  /// Toggles strict-mode document validation (csmc9). Notifies listeners so the
  /// document tree re-renders with (or without) the diagnostics overlay; the
  /// [strictValidation] notifier itself also fires for direct listeners.
  void setStrictValidation(bool value) {
    if (strictValidation.value == value) return;
    strictValidation.value = value;
    notifyListeners();
  }

  // --- Layer C: content + mutations ------------------------------------------

  /// The tool-call id to stamp on the next recorded change, when a mutation
  /// originates from an agent tool. Cleared per turn by [endTurn].
  String? activeToolCallId;

  /// The content value at [path], or `null`.
  String? content(String path) => document.content(path);

  /// Whether any value exists at [path] or beneath it — the structural
  /// emptiness test the compact tree uses to decide chip-vs-expanded
  /// (`tom_specs_editor_specification.md` §13.1, D4). An untouched node is
  /// empty and renders as a clickable chip.
  bool hasValuesUnder(String path) => document.hasValuesUnder(path);

  /// The child sections of [path] that hold no value, each with its path and
  /// its title, in model order: what a reading view shows as chips
  /// (`tom_specs_editor_specification.md` §23.5). Empty for a path that is no
  /// section or has no class.
  List<(String, String)> emptyChildSections(String path) => [
    for (final c in childSections(path))
      if (!hasValuesUnder(c.$1)) c,
  ];

  /// The child sections of [path], each with its path and title, in model
  /// order; empty for a path that is no section or has no class.
  List<(String, String)> childSections(String path) {
    if (!isModelLoaded) return const [];
    final node = resolve(path);
    // A section field carries its class by type only.
    final cls = node?.cls ?? model.classNamed(node?.type);
    if (cls == null) return const [];
    return [
      for (final f in cls.fields)
        (
          '$path/${_segOf(f)}',
          headline('$path/${_segOf(f)}') ??
              effectiveDefaultHeadline('$path/${_segOf(f)}'),
        ),
    ];
  }

  /// The ordered item paths of the list at [listPath] (empty when none).
  List<String> listItems(String listPath) => document.listItems(listPath);

  /// The form [field] value at [path], or `null`.
  String? formField(String path, String field) =>
      document.formField(path, field);

  // --- YRD9 headline + list-item section id ----------------------------------

  /// The stored headline at [path], or `null` when the section renders its
  /// effective default (YRD3 store). Editors compose this with
  /// [effectiveDefaultHeadline] to show the current title.
  String? headline(String path) => document.headline(path);

  /// The effective default headline of the node at [path] — the title shown
  /// when no headline is stored (YRD4 precedence: `@Headline` default, else the
  /// derived Title-Case name / list-item stem). Returns the empty string when
  /// [path] does not resolve.
  ///
  /// This is the *default*, not the stored value: [headline] wins over it. New
  /// sections prefill their headline field from this (YRD9 item 4), and strict
  /// mode shows it read-only for fixed sections.
  String effectiveDefaultHeadline(String path) {
    final node = resolve(path);
    if (node == null) return '';
    if (node.isListItem) {
      final elem = node.cls;
      return elem?.headline ??
          SpecDocumentMarkdown.itemTitleStem(node.type ?? 'item');
    }
    final field = node.field;
    if (field != null) {
      return field.headline ?? SpecDocumentMarkdown.titleCase(field.name);
    }
    // A document root: its title, else the Title-Case type name.
    final root = _rootBySeg(node.path.split('/').first);
    if (root != null) {
      final title = root.title;
      if (title.isNotEmpty) return title;
      return SpecDocumentMarkdown.titleCase(root.type);
    }
    return SpecDocumentMarkdown.titleCase(node.type ?? node.path);
  }

  /// Sets the stored headline at [path]. To keep untouched documents
  /// byte-stable (YRD3, SOM §11.7), a value equal to the
  /// [effectiveDefaultHeadline]
  /// *clears* the stored headline rather than storing a redundant copy. Routes
  /// through the undo/dirty machinery (no change-log entry — headlines are not
  /// part of the agent change log).
  void setHeadline(String path, String value) {
    _refuseWhileReadOnly('set the headline of $path');
    final effective = value.trim() == effectiveDefaultHeadline(path).trim()
        ? ''
        : value;
    if (document.headline(path) == (effective.isEmpty ? null : effective)) {
      return;
    }
    final before = _beforeEdit();
    document.setHeadline(path, effective);
    _commitDocMutation(before);
  }

  /// The stored section id of the list item at [itemPath], or `null` when it
  /// carries only its positional pattern id (AA1 read path).
  String? itemSectionId(String itemPath) => document.itemSectionId(itemPath);

  /// Overrides the section id of the list item at [itemPath] (AA1 criterion 5),
  /// routed through undo/dirty. Returns `false` (mutating nothing) when [id] is
  /// empty, unchanged, or collides with another id in the same list — the
  /// editor re-seeds its field to the stored value on a rejected edit.
  bool setItemSectionId(String itemPath, String id) {
    _refuseWhileReadOnly('set the section id of $itemPath');
    if (id.isEmpty || document.itemSectionId(itemPath) == id) return false;
    final before = _beforeEdit();
    try {
      document.setItemSectionId(itemPath, id);
    } on SpecSectionIdCollision {
      return false;
    } on ArgumentError {
      return false;
    }
    _commitDocMutation(before);
    return true;
  }

  /// Sets the content at [path]. Snapshots + records the change unless it is a
  /// no-op (`tom_specs_editor_specification.md` §9, §10).
  ///
  /// The change log is keyed by [storagePathFor], like the store itself, so two
  /// routes to one section produce one section's history
  /// (`tom_specs_editor_specification.md` §14) — and the `baseAtLastSave`
  /// lookup hits the raw snapshot map with the right key.
  void setContent(String path, String value) {
    _refuseWhileReadOnly('set the content of $path');
    final key = storagePathFor(path);
    final before = _beforeEdit();
    final beforeVal = document.content(path);
    document.setContent(path, value);
    _commit(
      before,
      () => SpecChange(
        id: _nextEntryId(),
        sectionId: key,
        kind: SpecChangeKind.content,
        turnId: _turnIdForEdit(),
        beforeThisEdit: beforeVal,
        afterThisEdit: value.isEmpty ? null : value,
        baseAtLastSave: _savedState.contentAt(key),
        toolCallId: activeToolCallId,
      ),
    );
  }

  /// Sets the form [field] at [path]. Snapshots + records the change unless it
  /// is a no-op.
  void setFormField(String path, String field, String value) {
    _refuseWhileReadOnly('set the form field $field of $path');
    final key = storagePathFor(path);
    final before = _beforeEdit();
    final beforeVal = document.formField(path, field);
    document.setFormField(path, field, value);
    _commit(
      before,
      () => SpecChange(
        id: _nextEntryId(),
        sectionId: key,
        kind: SpecChangeKind.formField,
        field: field,
        turnId: _turnIdForEdit(),
        beforeThisEdit: beforeVal,
        afterThisEdit: value.isEmpty ? null : value,
        baseAtLastSave: _savedState.formFieldAt(key, field),
        toolCallId: activeToolCallId,
      ),
    );
  }

  /// Appends a list item at [listPath] and returns its new path.
  ///
  /// When the owning list field carries a `@SectionIdPattern`, the new item is
  /// prefilled with a generated section id (YRD9 item 4 / AA1) built from the
  /// pattern, the current date, and the list's existing ids. The id is stored
  /// but editable per the editor mode; generation is skipped for lists without
  /// a pattern (they keep their positional id).
  String addListItem(String listPath) {
    _refuseWhileReadOnly('add an item to $listPath');
    final before = _beforeEdit();
    final generatedId = _generatedItemSectionId(listPath);
    final itemPath = document.addListItem(listPath, sectionId: generatedId);
    _commit(
      before,
      () => SpecChange(
        id: _nextEntryId(),
        sectionId: itemPath,
        kind: SpecChangeKind.listAdd,
        turnId: _turnIdForEdit(),
        afterThisEdit: itemPath,
        toolCallId: activeToolCallId,
      ),
    );
    return itemPath;
  }

  /// Removes the list item at [itemPath]; returns whether one was removed.
  bool removeListItem(String itemPath) {
    _refuseWhileReadOnly('remove the item $itemPath');
    final before = _beforeEdit();
    final removed = document.removeListItem(itemPath);
    if (removed) {
      _commit(
        before,
        () => SpecChange(
          id: _nextEntryId(),
          sectionId: itemPath,
          kind: SpecChangeKind.listRemove,
          turnId: _turnIdForEdit(),
          beforeThisEdit: itemPath,
          toolCallId: activeToolCallId,
        ),
      );
    }
    return removed;
  }

  /// Adds the model-permitted child [childSegment] under [parentPath] — the SOM §13
  /// constrained-creation gate — returning the new node's path.
  ///
  /// The add is validated against the meta-model by [SpecNodeCreator]; an
  /// illegal add throws `SpecCreationError` (`tom_som_dart_runtime`) and mutates
  /// nothing. A **list** child appends a fresh item and records a change-log
  /// entry + undo snapshot, exactly like [addListItem]; a **single-valued**
  /// child returns its path *without* mutating the sparse store (the caller sets
  /// its value next), so it records nothing until that value is set — the no-op
  /// rule of [_commit]. This is the mutation the engine's `spec` scope binds to
  /// (plan step 18), so a script add and a tool add land in the one change log.
  String addChild(String parentPath, String childSegment, {String? itemId}) {
    _refuseWhileReadOnly('add $childSegment under $parentPath');
    final before = _beforeEdit();
    final childPath = SpecNodeCreator(
      model,
      document,
    ).add(parentPath, childSegment, itemId: itemId);
    _commit(
      before,
      () => SpecChange(
        id: _nextEntryId(),
        sectionId: childPath,
        kind: SpecChangeKind.listAdd,
        turnId: _turnIdForEdit(),
        afterThisEdit: childPath,
        toolCallId: activeToolCallId,
      ),
    );
    return childPath;
  }

  /// Applies a structural-review decision at [path], routed through the shared
  /// [ReviewStore] (which persists immediately).
  ///
  /// Review decisions live in the [ReviewStore], not the [SpecDocument], so a
  /// review is **recorded** in the change log (it is a mutation,
  /// `tom_specs_editor_specification.md` §9) but is not part of the
  /// snapshot/undo stack (`tom_specs_editor_specification.md` §10) — undoing a
  /// review is a separate concern owned by the review store.
  void setReview(String path, void Function(ReviewEntry) mutate) {
    _refuseWhileReadOnly('review $path');
    review.update(path, mutate);
    changeLog.record(
      SpecChange(
        id: _nextEntryId(),
        sectionId: storagePathFor(path),
        kind: SpecChangeKind.review,
        turnId: _turnIdForEdit(),
        toolCallId: activeToolCallId,
      ),
    );
    notifyListeners();
  }

  // --- `tom_specs_editor_specification.md` §9 change log & review ------------

  /// Resolves the live current value at [entry]'s section, for the review's
  /// pane-3 ("current") column.
  String? currentValueFor(SpecChange entry) =>
      entry.kind == SpecChangeKind.formField
      ? document.formField(entry.sectionId, entry.field!)
      : document.content(entry.sectionId);

  /// Applies a **pick-a-pane** resolution (`tom_specs_editor_specification.md`
  /// §9, M1): the chosen [pane]'s value becomes the section's new value. This
  /// is an ordinary edit — it routes through [setContent]/[setFormField], so
  /// picking a *different* value **creates a new undo entry**; picking the
  /// current value is a no-op.
  void applyPanePick(SpecChange entry, SpecReviewPane pane) {
    final value = entry.valueForPane(pane, current: currentValueFor(entry));
    if (entry.kind == SpecChangeKind.formField) {
      setFormField(entry.sectionId, entry.field!, value ?? '');
    } else {
      setContent(entry.sectionId, value ?? '');
    }
  }

  // --- `tom_specs_editor_specification.md` §10 Undo / redo -------------------

  /// Begins an agent [turnId]: edits until [endTurn] share the turn (change-log
  /// grouping, `tom_specs_editor_specification.md` §9) and collapse into a
  /// single undo step (`tom_specs_editor_specification.md` §10).
  void beginTurn(String turnId) {
    endTyping();
    _currentTurnId = turnId;
    _undo.beginUndoGroup(label: 'Agent turn $turnId');
  }

  /// Ends the active agent turn, committing its edits as one undo step.
  void endTurn() {
    _undo.endUndoGroup();
    _currentTurnId = null;
    activeToolCallId = null;
  }

  /// Whether there is an edit to undo — typing still in progress included.
  bool get canUndo => _undo.undoCount > 0 || isTyping;

  /// Whether there is an undone edit to redo (none while typing: typing ends
  /// the redo future).
  bool get canRedo => _undo.redoCount > 0 && !isTyping;

  /// Whether the document differs from its last-saved state
  /// (`tom_specs_editor_specification.md` §10).
  bool get isDirty => document.captureState().fingerprint != _savedFingerprint;

  /// Undoes the most recent edit (or agent turn); typing in progress is
  /// ended first, so it is what is undone.
  Future<void> undo() {
    if (readOnly.value) return Future<void>.value();
    specsDocumentEditorTrail('undo (canUndo $canUndo)');
    endTyping();
    _restoredCaret = null;
    return _undo.undo();
  }

  /// Redoes the most recently undone edit (or agent turn).
  Future<void> redo() {
    if (readOnly.value) return Future<void>.value();
    specsDocumentEditorTrail('redo (canRedo $canRedo)');
    endTyping();
    _restoredCaret = null;
    return _undo.redo();
  }

  // --- typing: one undo entry per gesture ------------------------------------

  _TypingTarget? _typing;
  SpecDocumentState? _typingBefore;
  String? _typingStartValue;
  int? _typingCaretBefore;
  int? _typingCaretAfter;
  Timer? _typingPause;

  /// Where the last undo or redo of a typing gesture left the caret.
  _RestoredCaret? _restoredCaret;

  /// The caret offset an undo or redo of a typing gesture left in the field
  /// that shows [path] (its form [field], or its headline) — the caret before
  /// the gesture after an undo, after it after a redo — or null when the last
  /// undo or redo was not of that field's typing (the field then keeps the
  /// caret at the end of the value it adopts). It stands until the next
  /// typing or the next undo or redo, so every view of the field reads it.
  int? restoredCaretFor(String path, {String? field, bool headline = false}) {
    final restored = _restoredCaret;
    if (restored == null) return null;
    final target = _TypingTarget(
      headline
          ? _TypingKind.headline
          : field != null
          ? _TypingKind.formField
          : _TypingKind.content,
      path,
      field,
    );
    return restored.target == target ? restored.offset : null;
  }

  /// Whether typing in a field has not yet made its undo entry.
  bool get isTyping => _typing != null;

  /// Typing in the content field at [path]: the value is written at once,
  /// and the typing is one undo entry and one change-log entry per gesture —
  /// ended by [endTyping] (a caret move, a blur), by the typing pause, by
  /// typing in another field, or by any other edit, undo, redo or save.
  ///
  /// [caretBefore] and [caret] are the field's caret before and after this
  /// keystroke: the gesture keeps the first and the last, and its undo puts
  /// the caret back before the edit, its redo after it ([restoredCaretFor]).
  void typeContent(String path, String value, {int? caretBefore, int? caret}) =>
      _type(
        _TypingTarget(_TypingKind.content, path),
        value,
        caretBefore: caretBefore,
        caret: caret,
      );

  /// Typing in the form [field] at [path], as [typeContent] does for content:
  /// one undo entry and one change-log entry per gesture.
  void typeFormField(
    String path,
    String field,
    String value, {
    int? caretBefore,
    int? caret,
  }) => _type(
    _TypingTarget(_TypingKind.formField, path, field),
    value,
    caretBefore: caretBefore,
    caret: caret,
  );

  /// Typing in the headline at [path]: one undo entry per gesture, and — like
  /// [setHeadline] — no change-log entry (headlines are not part of the agent
  /// change log). At the gesture's end a headline equal to the
  /// [effectiveDefaultHeadline] is cleared, as [setHeadline] clears it.
  void typeHeadline(
    String path,
    String value, {
    int? caretBefore,
    int? caret,
  }) => _type(
    _TypingTarget(_TypingKind.headline, path),
    value,
    caretBefore: caretBefore,
    caret: caret,
  );

  void _type(
    _TypingTarget target,
    String value, {
    int? caretBefore,
    int? caret,
  }) {
    _refuseWhileReadOnly('type in ${target.path}');
    if (_typing != null && _typing != target) endTyping();
    if (_typing == null) {
      if (_valueAt(target) == value) return;
      _typing = target;
      _typingBefore = document.captureState();
      _typingStartValue = _valueAt(target);
      _typingCaretBefore = caretBefore;
    }
    _typingCaretAfter = caret;
    _restoredCaret = null;
    _write(target, value);
    _typingPause?.cancel();
    _typingPause = Timer(forgeTypingPause, endTyping);
    notifyListeners();
  }

  /// The value [target] holds now, as the field shows it.
  String _valueAt(_TypingTarget target) => switch (target.kind) {
    _TypingKind.content => document.content(target.path) ?? '',
    _TypingKind.formField =>
      document.formField(target.path, target.field!) ?? '',
    _TypingKind.headline => document.headline(target.path) ?? '',
  };

  void _write(_TypingTarget target, String value) {
    switch (target.kind) {
      case _TypingKind.content:
        document.setContent(target.path, value);
      case _TypingKind.formField:
        document.setFormField(target.path, target.field!, value);
      case _TypingKind.headline:
        document.setHeadline(target.path, value);
    }
  }

  /// Ends the typing in progress, making it one undo entry — none when the
  /// value came back to where it started.
  void endTyping() {
    _typingPause?.cancel();
    _typingPause = null;
    final target = _typing;
    final before = _typingBefore;
    if (target == null || before == null) return;
    _typing = null;
    _typingBefore = null;
    final start = _typingStartValue;
    final carets = (
      target: target,
      before: _typingCaretBefore,
      after: _typingCaretAfter,
    );
    _typingCaretBefore = null;
    _typingCaretAfter = null;
    final key = storagePathFor(target.path);
    switch (target.kind) {
      case _TypingKind.headline:
        final value = document.headline(target.path) ?? '';
        if (value.trim() == effectiveDefaultHeadline(target.path).trim()) {
          document.setHeadline(target.path, '');
        }
        _commitDocMutation(before, carets: carets);
      case _TypingKind.content:
        final value = _valueAt(target);
        _commit(
          before,
          carets: carets,
          () => SpecChange(
            id: _nextEntryId(),
            sectionId: key,
            kind: SpecChangeKind.content,
            turnId: _turnIdForEdit(),
            beforeThisEdit: (start?.isEmpty ?? true) ? null : start,
            afterThisEdit: value.isEmpty ? null : value,
            baseAtLastSave: _savedState.contentAt(key),
            toolCallId: activeToolCallId,
          ),
        );
      case _TypingKind.formField:
        final field = target.field!;
        final value = _valueAt(target);
        _commit(
          before,
          carets: carets,
          () => SpecChange(
            id: _nextEntryId(),
            sectionId: key,
            kind: SpecChangeKind.formField,
            field: field,
            turnId: _turnIdForEdit(),
            beforeThisEdit: (start?.isEmpty ?? true) ? null : start,
            afterThisEdit: value.isEmpty ? null : value,
            baseAtLastSave: _savedState.formFieldAt(key, field),
            toolCallId: activeToolCallId,
          ),
        );
    }
  }

  /// Drops typing in progress without an entry (a load replaces the document).
  void _discardTyping() {
    _typingPause?.cancel();
    _typingPause = null;
    _typing = null;
    _typingBefore = null;
    _typingCaretBefore = null;
    _typingCaretAfter = null;
  }

  /// The state before an edit: typing in progress becomes its own entry first.
  SpecDocumentState _beforeEdit() {
    endTyping();
    return document.captureState();
  }

  /// Save-point bookkeeping (`tom_specs_editor_specification.md` §9, §10): the
  /// saved state becomes the new base, the change log resets, and dirty clears.
  /// The undo stack is deliberately **kept** so post-save undo still works
  /// (`tom_specs_editor_specification.md` §9, N6).
  void save() {
    specsDocumentEditorTrail('save point');
    endTyping();
    _savedState = document.captureState();
    _savedFingerprint = _savedState.fingerprint;
    changeLog.reset();
    notifyListeners();
  }

  // --- `tom_specs_editor_specification.md` §15.1 `*.docspecs.yaml` I/O -------

  /// Serializes the document + review state to [uri] in [fileSystem] as a
  /// two-pass
  /// `*.docspecs.yaml` (`tom_specs_editor_specification.md` §15.1), then
  /// re-baselines as a save point.
  ///
  /// The agent change log is **not** serialized (it resets on save, M2); the
  /// optional [sessionId] is written to a `<file>.session` sidecar (A2), never
  /// into the document YAML. The undo stack is kept (post-save undo still
  /// works, N6), matching [save]'s contract.
  Future<void> saveDocSpecs(
    TomFileSystem fileSystem,
    Uri uri, {
    String? sessionId,
  }) async {
    await ensureLoaded();
    await fileSystem.writeTextMakingFolder(uri, encodeDocSpecs());
    await DocSpecsFile.writeSessionId(fileSystem, uri, sessionId);
    save();
  }

  /// The document + review state as `*.docspecs.yaml` text
  /// (`tom_specs_editor_specification.md` §15.1) — what [saveDocSpecs]
  /// writes, for a host that writes it itself (the per-file editor saves
  /// through the shell's file system). The model must be loaded
  /// ([ensureLoaded]).
  String encodeDocSpecs() => DocSpecsFile.encode(
    document: document,
    tree: _masterTree(),
    review: review.entries,
  );

  /// Loads document + review state from the two-pass `*.docspecs.yaml` at
  /// [uri] in [fileSystem] (`tom_specs_editor_specification.md` §15.1),
  /// restoring the full UI state. Returns the SDK session id from the
  /// sidecar, or `null` when absent.
  Future<String?> loadDocSpecs(TomFileSystem fileSystem, Uri uri) async {
    await loadDocSpecsText(await fileSystem.readText(uri));
    return await DocSpecsFile.readSessionId(fileSystem, uri);
  }

  /// Loads document + review state from `*.docspecs.yaml` [text].
  ///
  /// A load is a fresh save point: the change log resets, the undo stack is
  /// cleared (there is nothing before the loaded document to undo to), and the
  /// loaded state becomes the dirty reference.
  Future<void> loadDocSpecsText(String text) async {
    await ensureLoaded();
    replaceDocSpecsText(text);
  }

  /// [loadDocSpecsText] once the model is loaded, synchronously: the document
  /// and review state become [text], a fresh save point with nothing to undo
  /// — content that arrived from outside the history (a reload, an external
  /// change, a revision restore). [text] is decoded before anything changes,
  /// so text that is no spec document throws and leaves the document as it
  /// was.
  void replaceDocSpecsText(String text) {
    if (!isModelLoaded) {
      throw StateError('replaceDocSpecsText before the model is loaded');
    }
    final parsed = DocSpecsFile.decode(text, _masterTree());
    specsDocumentEditorTrail('load: ${text.length} characters');
    _discardTyping();
    document.restoreState(parsed.document.captureState());
    review.replaceEntries(parsed.review);
    _undo.clear();
    changeLog.reset();
    _savedState = document.captureState();
    _savedFingerprint = _savedState.fingerprint;
    notifyListeners();
  }

  /// The metadata tree of the Solution Blueprint master root — the
  /// tree-driven `*.docspecs.yaml` codec walks it to place every document value
  /// at its hierarchical section-id path. Solution Blueprint (`type ==
  /// 'SolutionBlueprint'` or `sectionId == 'SBP'`) is the source of truth; the
  /// twelve Phase-3 roots project subsets of it. Falls back to the first root
  /// for models that carry no explicit master (e.g. single-root test models).
  SomMetaTree _masterTree() {
    final master = model.roots.firstWhere(
      (r) => r.type == 'SolutionBlueprint' || r.sectionId == 'SBP',
      orElse: () => model.roots.first,
    );
    return buildSomMetaTree(model, rootType: master.type);
  }

  // --- `tom_specs_editor_specification.md` §15.2 markdown import / export ----

  /// Renders the populated subtree of the root identified by [rootSeg] (a root
  /// section id or type name) as a schema-conformant markdown document with a
  /// `<!-- docspec: -->` header (`tom_specs_editor_specification.md` §15.2).
  /// Throws [ArgumentError] for an unknown root.
  String exportMarkdown(String rootSeg) {
    final root = _rootBySeg(rootSeg);
    if (root == null) {
      throw ArgumentError('No document root for "$rootSeg"');
    }
    return MarkdownDocument(this).exportRoot(root);
  }

  /// The last section a reveal asked the authoring tree to show
  /// (`tom_specs_editor_specification.md` §23.4, DE10): the tree expands what
  /// hides it, scrolls to it and emphasises it.
  final revealRequests = ValueNotifier<SpecRevealRequest?>(null);

  /// The search hit shown, whose matched text the tree's fields and the
  /// reading view highlight (§23.4); null when no hit is shown.
  final searchHit = ValueNotifier<SpecSearchHit?>(null);
  var _revealSerial = 0;

  /// Asks the authoring tree to reveal the section at [path].
  void requestReveal(String path) {
    specsDocumentEditorTrail('reveal $path');
    revealRequests.value = SpecRevealRequest(path, ++_revealSerial);
  }

  /// Runs [edit] on the document as one review step
  /// (`tom_specs_editor_specification.md` §23.2): an answer, a comment, a mark
  /// decision, a tracked change, a conflict decision — whatever
  /// `SpecReviewAnnotations` writes. The step is undoable and recorded in the
  /// change log at [sectionId] (the value's path); an edit that changes nothing
  /// records nothing. Answers what [edit] answers; when it throws, the document
  /// is left as it was.
  T reviewEdit<T>(String sectionId, T Function(SpecDocument document) edit) {
    final before = _beforeEdit();
    final T result;
    try {
      result = edit(document);
    } catch (_) {
      document.restoreState(before);
      rethrow;
    }
    _commit(
      before,
      () => SpecChange(
        id: _nextEntryId(),
        sectionId: sectionId,
        kind: SpecChangeKind.review,
        turnId: _turnIdForEdit(),
        toolCallId: activeToolCallId,
      ),
    );
    return result;
  }

  /// Imports [text] as a **full overwrite** of the covered root scope
  /// (`tom_specs_editor_specification.md` §15.2, IO1): the parsed values
  /// replace everything under the imported root(s), applied as a single
  /// undoable step. Returns the parse report — unmapped or malformed blocks are
  /// listed in [MarkdownImportResult.rejections], never silently dropped.
  MarkdownImportResult importMarkdown(String text) {
    _refuseWhileReadOnly('import Markdown');
    final result = MarkdownDocument(this).parse(text);
    specsDocumentEditorTrail(
      'import markdown: ${result.rejections.length} rejection(s)',
    );
    _applyMarkdownImport(result);
    return result;
  }

  /// The readable header of [text] when it is a stripped rendition (SOM
  /// §11.1: `<!-- readable: drop=…; of=…@…; commit=… -->`), else null.
  static SpecReadableHeader? readableHeaderOf(String text) {
    for (final line in const LineSplitter().convert(text)) {
      final header = SpecReadableHeader.parse(line);
      if (header != null) return header;
    }
    return null;
  }

  /// The revision of the open document: the sha256 of its `*.docspecs.yaml`
  /// text ([encodeDocSpecs]) — what the spec tools name a document's revision
  /// and a readable header records (`of=<file>@<revision>`). It equals the
  /// file's while the document is unchanged since it was read or saved, and
  /// differs once it is edited.
  String documentRevision() =>
      sha256.convert(utf8.encode(encodeDocSpecs())).toString();

  /// [text], a `*.docspecs.yaml`, as a document — the base of a stale merge
  /// back ([mergeReadableMarkdown]), e.g. the document at a readable header's
  /// commit. Throws when [text] is no spec document. The model must be
  /// loaded.
  SpecDocument decodeDocSpecsDocument(String text) =>
      DocSpecsFile.decode(text, _masterTree()).document;

  /// Merges [text], an edited stripped rendition (a readable header with its
  /// switches), back onto the open document with the runtime's
  /// [SpecStripMerge.merge] (SOM §11.10): every piece the strip removed is
  /// put back, so nothing the rendition dropped is lost.
  ///
  /// The open document is stale when the header's revision is not its
  /// [documentRevision]; the merge is then three ways from [base], the
  /// document as it was at the export (refused without one). All or nothing:
  /// a result with conflicts or refusals changes nothing; a merged one
  /// replaces the document as one undo entry. Throws a `SpecStripUsageError`
  /// when the header cannot be read.
  SpecStripMergeResult mergeReadableMarkdown(
    String text, {
    SpecDocument? base,
  }) {
    _refuseWhileReadOnly('merge a readable rendition');
    final roots = MarkdownDocument(this).parse(text).rootPrefixes;
    final root = model.roots
        .where((r) => roots.contains(r.sectionId ?? r.type))
        .firstOrNull;
    final result = SpecStripMerge.merge(
      document,
      text,
      model: model,
      rootType: root?.type,
      currentRevision: documentRevision(),
      base: base,
    );
    specsDocumentEditorTrail(
      'merge readable: ${result.merged.length} merged, '
      '${result.conflicts.length} conflict(s), '
      '${result.refusals.length} refusal(s)',
    );
    final merged = result.document;
    if (result.ok && merged != null) _replaceDocument(merged);
    return result;
  }

  /// Replaces the document with [next] as one undo entry.
  void _replaceDocument(SpecDocument next) {
    final before = _beforeEdit();
    document.restoreState(next.captureState());
    final after = document.captureState();
    if (before.fingerprint == after.fingerprint) return;
    _undo.push(
      UndoEntry(
        undo: () async {
          document.restoreState(before);
          notifyListeners();
        },
        redo: () async {
          document.restoreState(after);
          notifyListeners();
        },
      ),
    );
    notifyListeners();
  }

  /// Replaces every value under [MarkdownImportResult.rootPrefixes] with the
  /// parsed values, as one undo entry.
  ///
  /// The apply itself is the runtime's [SpecDocument.applyMarkdownResult]: it
  /// purges the covered roots through every store and merges the parsed
  /// values, mapping their structural paths through the installed path
  /// normalizer ([storagePathFor]) — list item paths and stored ids included.
  /// Rejected blocks are allowed here: the import reports them to the user
  /// instead of refusing the whole document.
  void _applyMarkdownImport(MarkdownImportResult result) {
    if (result.rootPrefixes.isEmpty) return;
    final before = _beforeEdit();

    document.applyMarkdownResult(result, allowRejections: true);

    final after = document.captureState();
    if (before.fingerprint == after.fingerprint) return;
    _undo.push(
      UndoEntry(
        undo: () async {
          document.restoreState(before);
          notifyListeners();
        },
        redo: () async {
          document.restoreState(after);
          notifyListeners();
        },
      ),
    );
    notifyListeners();
  }

  // --- internals -------------------------------------------------------------

  String _nextEntryId() => 'c${++_entrySeq}';

  String _turnIdForEdit() => _currentTurnId ?? 'u${++_editSeq}';

  /// The section id to prefill a new item of the list at [listPath] with, or
  /// `null` when the list field has no `@SectionIdPattern` (YRD9 item 4 / AA1).
  String? _generatedItemSectionId(String listPath) {
    final field = resolve(listPath)?.field;
    final pattern = field?.sectionIdPattern;
    if (pattern == null || pattern.isEmpty) return null;
    return generateListItemSectionId(
      pattern,
      DateTime.now(),
      document.listItemSectionIds(listPath),
    );
  }

  /// Pushes a before→after undo snapshot for a document mutation that is *not*
  /// part of the agent change log (headline / list-item id edits, YRD9). Undo,
  /// redo, and dirty tracking work exactly as for content edits; only the
  /// change-log/turn machinery is skipped. A no-op edit snapshots nothing.
  void _commitDocMutation(SpecDocumentState before, {_GestureCarets? carets}) {
    final after = document.captureState();
    if (before.fingerprint == after.fingerprint) return;
    specsDocumentEditorTrail('document mutation');
    _undo.push(_snapshotEntry(before, after, carets));
    notifyListeners();
  }

  /// The undo entry that restores [before] or [after]; for a typing gesture
  /// ([carets]) it also records where the caret goes in its field.
  UndoEntry _snapshotEntry(
    SpecDocumentState before,
    SpecDocumentState after,
    _GestureCarets? carets,
  ) => UndoEntry(
    undo: () async {
      document.restoreState(before);
      _restoredCaret = _RestoredCaret.of(carets?.target, carets?.before);
      notifyListeners();
    },
    redo: () async {
      document.restoreState(after);
      _restoredCaret = _RestoredCaret.of(carets?.target, carets?.after);
      notifyListeners();
    },
  );

  /// Pushes the before→after snapshot pair and records [makeEntry] — unless the
  /// edit changed nothing (no-op edits don't snapshot or record,
  /// `tom_specs_editor_specification.md` §10).
  void _commit(
    SpecDocumentState before,
    SpecChange Function() makeEntry, {
    _GestureCarets? carets,
  }) {
    final after = document.captureState();
    if (before.fingerprint == after.fingerprint) return;
    _undo.push(_snapshotEntry(before, after, carets));
    final entry = makeEntry();
    specsDocumentEditorTrail(
      '${entry.kind.name} ${entry.sectionId}'
      '${entry.field == null ? '' : ' / ${entry.field}'} (turn ${entry.turnId})',
    );
    changeLog.record(entry);
    notifyListeners();
  }

  var _version = 0;

  /// Counts every change of the controller (an edit, a load, a root switch):
  /// a cheap key for what is computed from the document.
  int get version => _version;

  @override
  void notifyListeners() {
    _version++;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _discardTyping();
    readOnly
      ..removeListener(_onReadOnlyChanged)
      ..dispose();
    strictHeadlineEditing.dispose();
    strictValidation.dispose();
    readingModes.dispose();
    _undo.dispose();
    changeLog.dispose();
    revealRequests.dispose();
    searchHit.dispose();
    super.dispose();
  }
}

/// An edit refused because the document is read-only
/// ([SpecDocumentController.readOnly]): nothing changed.
class SpecDocumentReadOnlyError extends StateError {
  /// The refusal of [what] (for example `set the content of SBP/…`).
  SpecDocumentReadOnlyError(String what)
    : super('The document is read-only: cannot $what.');
}

enum _TypingKind { content, formField, headline }

/// A typing gesture's field and its caret before and after.
typedef _GestureCarets = ({_TypingTarget target, int? before, int? after});

/// Where an undo or redo of a typing gesture left the caret.
class _RestoredCaret {
  const _RestoredCaret(this.target, this.offset);

  final _TypingTarget target;
  final int offset;

  static _RestoredCaret? of(_TypingTarget? target, int? offset) =>
      target == null || offset == null ? null : _RestoredCaret(target, offset);
}

/// The value typing writes to: a content, form-field or headline value.
@immutable
class _TypingTarget {
  const _TypingTarget(this.kind, this.path, [this.field]);

  final _TypingKind kind;
  final String path;

  /// The form field, for [_TypingKind.formField].
  final String? field;

  @override
  bool operator ==(Object other) =>
      other is _TypingTarget &&
      other.kind == kind &&
      other.path == path &&
      other.field == field;

  @override
  int get hashCode => Object.hash(kind, path, field);
}

/// A request to reveal the section at [path]; [serial] tells two requests of
/// one path apart.
@immutable
class SpecRevealRequest {
  /// The request.
  const SpecRevealRequest(this.path, this.serial);

  /// The section to show.
  final String path;

  /// Its number.
  final int serial;

  @override
  bool operator ==(Object other) =>
      other is SpecRevealRequest && other.serial == serial;

  @override
  int get hashCode => serial;
}
