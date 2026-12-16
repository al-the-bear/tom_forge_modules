import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:tom_file_system/tom_file_system.dart';
import 'package:yaml/yaml.dart';

/// Where a reviewed node belongs in the eventual document set.
///
/// This is the primary review decision: does this structural node stay only in
/// the document currently being reviewed, become a global (shared) section,
/// become global but with per-document adaptations, or is it not yet decided?
///
/// Ported from the `tom_ai/ai_build/tom_specs_editor` prototype (step 10).
enum ReviewScope {
  none,
  onlyThisDocument,
  global,
  globalWithAdaptations;

  /// The YAML / persistence token for this scope.
  String get token {
    switch (this) {
      case ReviewScope.none:
        return 'none';
      case ReviewScope.onlyThisDocument:
        return 'only_this_document';
      case ReviewScope.global:
        return 'global';
      case ReviewScope.globalWithAdaptations:
        return 'global_with_adaptations';
    }
  }

  static ReviewScope parse(String? raw) {
    switch (raw) {
      case 'only_this_document':
      // `only_pd` is the legacy token (pre-`Dxx` redesign, when the master was
      // called the "Project Definition"). Existing `structure_review.yaml`
      // files still carry it, so map it on read for back-compat.
      case 'only_pd':
        return ReviewScope.onlyThisDocument;
      case 'global':
        return ReviewScope.global;
      case 'global_with_adaptations':
        return ReviewScope.globalWithAdaptations;
      default:
        return ReviewScope.none;
    }
  }
}

/// The review decision recorded against a single structural path.
///
/// A path identifies a node in the *structure* (not a data instance), e.g.
/// `SolutionBlueprint/systemQualityGoals/§item/content`. The three visual
/// instances rendered for a list therefore share one entry.
class ReviewEntry {
  ReviewScope scope;
  bool stopHere;
  bool addDetails;

  /// This node must be modelled as a list.
  bool mustBeList;

  /// This node is only a single entry and should *not* be a list.
  bool singleEntry;

  /// This node must be a plain content string, not a `@Form` field.
  bool mustBeContentString;

  /// A `@Form` field that should be lifted into its own content-string
  /// subsection.
  bool convertFormToContent;

  /// The reviewer has checked this node off as reviewed (progress tracking).
  /// Set via a dedicated checkmark control, independent of the flags above.
  bool reviewed;

  String comment;

  /// Whether the section is collapsed (true) or held open (false) in the
  /// document editor, against the root's [collapseLevel]; null follows the
  /// level (`tom_specs_editor_specification.md` §23.4, DE7). UI state, kept
  /// with the review state (Q10).
  bool? collapsed;

  /// On a root's entry: every section deeper than this level shows its
  /// headline only; null shows every level.
  int? collapseLevel;

  ReviewEntry({
    this.scope = ReviewScope.none,
    this.stopHere = false,
    this.addDetails = false,
    this.mustBeList = false,
    this.singleEntry = false,
    this.mustBeContentString = false,
    this.convertFormToContent = false,
    this.reviewed = false,
    this.comment = '',
    this.collapsed,
    this.collapseLevel,
  });

  /// Whether this entry carries any information worth persisting.
  bool get isEmpty =>
      scope == ReviewScope.none &&
      !stopHere &&
      !addDetails &&
      !mustBeList &&
      !singleEntry &&
      !mustBeContentString &&
      !convertFormToContent &&
      !reviewed &&
      comment.trim().isEmpty &&
      collapsed == null &&
      collapseLevel == null;

  Map<String, Object?> toMap() => {
    'scope': scope.token,
    if (stopHere) 'stop_here': true,
    if (addDetails) 'add_details': true,
    if (mustBeList) 'must_be_list': true,
    if (singleEntry) 'single_entry': true,
    if (mustBeContentString) 'must_be_content_string': true,
    if (convertFormToContent) 'convert_form_to_content': true,
    if (reviewed) 'reviewed': true,
    if (comment.trim().isNotEmpty) 'comment': comment.trim(),
    if (collapsed != null) 'collapsed': collapsed,
    if (collapseLevel != null) 'collapse_level': collapseLevel,
  };

  factory ReviewEntry.fromMap(Map map) => ReviewEntry(
    scope: ReviewScope.parse(map['scope'] as String?),
    stopHere: map['stop_here'] == true,
    addDetails: map['add_details'] == true,
    mustBeList: map['must_be_list'] == true,
    singleEntry: map['single_entry'] == true,
    mustBeContentString: map['must_be_content_string'] == true,
    convertFormToContent: map['convert_form_to_content'] == true,
    reviewed: map['reviewed'] == true,
    comment: (map['comment'] as String?) ?? '',
    collapsed: map['collapsed'] is bool ? map['collapsed'] as bool : null,
    collapseLevel: map['collapse_level'] is int
        ? map['collapse_level'] as int
        : null,
  );
}

/// Holds all review entries and persists them to a YAML file on every edit.
///
/// The store is keyed by structural path so a reviewer's decision can later be
/// mapped straight back onto the object model for rework — folded onto one key
/// per section by the host's [installKeyMapper] where several routes reach the
/// same section. Every mutation is written at once, through the workspace's
/// [TomFileSystem]: the writes run one after the other in the order of the
/// mutations ([saved] completes when the last has landed), so the file always
/// ends at the latest state — the data set is small (one entry per reviewed
/// node) and nothing is lost to a crash between edits.
class ReviewStore extends ChangeNotifier {
  /// A store persisting to [uri] in [fileSystem].
  ReviewStore({required TomFileSystem this.fileSystem, required Uri this.uri});

  /// A store with no file of its own: its entries are the `review:` pass of
  /// the `*.docspecs.yaml` document being edited, saved when the document is
  /// (the per-file spec editor, `SpecFileEditor`).
  ReviewStore.inDocument() : fileSystem = null, uri = null;

  /// The review file's location: [overridePath] when given (the app passes
  /// `TOM_SPECS_REVIEW_FILE`), else `review/structure_review.yaml` in the
  /// workspace [fileSystem]. An absolute [overridePath] is a local file
  /// (`C:\…` on Windows, `/…` elsewhere); a relative one lies below the
  /// workspace.
  factory ReviewStore.resolveDefault(
    TomFileSystem fileSystem, {
    String? overridePath,
  }) {
    final path = overridePath != null && overridePath.isNotEmpty
        ? overridePath
        : 'review/structure_review.yaml';
    return ReviewStore(
      fileSystem: fileSystem,
      // Why: [TomFileSystem.uriOf] takes a path relative to the root with `/`
      // separators; a Windows drive path given to it lands inside a path
      // segment (`…/C:%5CUsers…`), which no file system can open.
      uri: p.isAbsolute(path) ? Uri.file(path) : fileSystem.uriOf(path),
    );
  }

  /// The file system the entries persist through; null for a store whose
  /// entries travel with the document they review ([ReviewStore.inDocument]).
  final TomFileSystem? fileSystem;

  /// The file the entries persist to; null with [fileSystem].
  final Uri? uri;

  final Map<String, ReviewEntry> _entries = {};

  Future<void> _writes = Future.value();

  /// Completes when every write the store has started has landed.
  Future<void> get saved => _writes;

  /// The host's storage-key mapper, or `null` for identity (see
  /// [installKeyMapper]).
  String Function(String path)? _keyMapper;

  /// [path] as this store keys it.
  String _key(String path) => _keyMapper?.call(path) ?? path;

  /// Installs the host's storage-key mapper and **migrates the entries already
  /// held** onto the mapped keys.
  ///
  /// A review decision is about a *section*, not about the route the reviewer
  /// happened to reach it by, so a host whose object model reaches one section
  /// along several routes (the editor's projection roots,
  /// tom_specs_editor_specification.md §14) installs
  /// `SpecDocumentController.storagePathFor` here. Every read and write then
  /// folds onto the one key, so a decision recorded through a projection is the
  /// same entry as the one recorded through the master route.
  ///
  /// Installation is also the **migration for review passes saved before the
  /// re-key**: [load] and [replaceEntries] can run before the model resolves
  /// (the mapper is model-dependent), so whatever route-keyed entries are
  /// already held are re-keyed here. Where two old keys collapse onto one, the
  /// first in sorted-key order wins — they describe the same section, so the
  /// loss is a duplicate, not a decision.
  void installKeyMapper(String Function(String path) mapper) {
    _keyMapper = mapper;
    final migrated = <String, ReviewEntry>{};
    for (final key in _entries.keys.toList()..sort()) {
      migrated.putIfAbsent(mapper(key), () => _entries[key]!);
    }
    if (_mapEquals(migrated, _entries)) return;
    _entries
      ..clear()
      ..addAll(migrated);
    _save();
    notifyListeners();
  }

  bool _mapEquals(Map<String, ReviewEntry> a, Map<String, ReviewEntry> b) =>
      a.length == b.length &&
      a.entries.every((e) => identical(b[e.key], e.value));

  /// Number of non-empty review entries currently held.
  int get count => _entries.length;

  /// An unmodifiable view of every held entry, keyed by storage path — the
  /// source for the `tom_specs_editor_specification.md` §15.1 `review:` pass
  /// when saving a `*.docspecs.yaml`.
  Map<String, ReviewEntry> get entries => Map.unmodifiable(_entries);

  /// Replaces the whole entry set in one shot (used when loading a
  /// `*.docspecs.yaml` restores the review pass). Keys are mapped through the
  /// installed key mapper (first in sorted order wins a collision) and empty
  /// entries are dropped so the store stays tidy; persists once and notifies
  /// unless [persist] is off.
  void replaceEntries(Map<String, ReviewEntry> entries, {bool persist = true}) {
    _entries.clear();
    for (final key in entries.keys.toList()..sort()) {
      final entry = entries[key]!;
      if (!entry.isEmpty) _entries.putIfAbsent(_key(key), () => entry);
    }
    if (persist) _save();
    notifyListeners();
  }

  /// Loads the entries from the review file, when it exists. Called once at
  /// startup, before the store is shown.
  Future<void> load() async {
    final fileSystem = this.fileSystem;
    if (fileSystem == null) return;
    final content = await fileSystem.readTextIfExists(uri!);
    if (content == null || content.trim().isEmpty) return;
    final doc = loadYaml(content);
    if (doc is! YamlMap) return;
    final entries = doc['entries'];
    if (entries is! YamlMap) return;
    _entries.clear();
    for (final key in entries.keys.map((k) => k.toString()).toList()..sort()) {
      final value = entries[key];
      if (value is YamlMap) {
        _entries.putIfAbsent(_key(key), () => ReviewEntry.fromMap(value));
      }
    }
    notifyListeners();
  }

  /// Returns the entry for [path], or `null` if none has been recorded.
  ReviewEntry? entryFor(String path) => _entries[_key(path)];

  /// Returns the entry for [path], creating an empty one if absent. The
  /// returned object is *not* yet stored — call [update] to persist edits.
  ReviewEntry entryOrNew(String path) => _entries[_key(path)] ?? ReviewEntry();

  /// Applies [mutate] to the entry at [path] and persists immediately.
  ///
  /// If the resulting entry is empty it is removed (keeping the file tidy and
  /// the reverse mapping unambiguous).
  void update(String path, void Function(ReviewEntry) mutate) {
    final key = _key(path);
    final entry = _entries[key] ?? ReviewEntry();
    mutate(entry);
    if (entry.isEmpty) {
      _entries.remove(key);
    } else {
      _entries[key] = entry;
    }
    _save();
    notifyListeners();
  }

  /// Writes the entries as they are now, after the writes before it.
  void _save() {
    final fileSystem = this.fileSystem;
    if (fileSystem == null) return;
    final text = _render();
    final uri = this.uri!;
    _writes = _writes.then((_) async {
      try {
        await fileSystem.writeTextMakingFolder(uri, text);
      } on Exception catch (error, stack) {
        // Why: a failed write is reported and the chain goes on, so the next
        // edit's write still runs and can bring the file up to date.
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'tom_specs_editor',
            context: ErrorDescription('while saving the review file $uri'),
          ),
        );
      }
    });
  }

  /// The review file's text for the entries as they are now.
  String _render() {
    final buffer = StringBuffer()
      ..writeln('# TomSpecs structure review.')
      ..writeln(
        '# Keyed by structural path into the specification object '
        'model.',
      )
      ..writeln('# Generated by tom_specs_editor — edit via the app.')
      ..writeln('version: 1')
      ..writeln('entries:');

    final keys = _entries.keys.toList()..sort();
    if (keys.isEmpty) {
      // Keep `entries:` as an empty map for a valid, round-trippable document.
      buffer.writeln('  {}');
    }
    for (final key in keys) {
      final entry = _entries[key]!;
      buffer.writeln('  ${_yamlString(key)}:');
      buffer.writeln('    scope: ${entry.scope.token}');
      if (entry.stopHere) buffer.writeln('    stop_here: true');
      if (entry.addDetails) buffer.writeln('    add_details: true');
      if (entry.mustBeList) buffer.writeln('    must_be_list: true');
      if (entry.singleEntry) buffer.writeln('    single_entry: true');
      if (entry.mustBeContentString) {
        buffer.writeln('    must_be_content_string: true');
      }
      if (entry.convertFormToContent) {
        buffer.writeln('    convert_form_to_content: true');
      }
      if (entry.reviewed) buffer.writeln('    reviewed: true');
      if (entry.comment.trim().isNotEmpty) {
        buffer.writeln('    comment: ${_yamlString(entry.comment.trim())}');
      }
    }

    return buffer.toString();
  }

  /// Double-quotes and escapes a string for safe YAML emission.
  String _yamlString(String value) {
    final escaped = value
        .replaceAll('\\', '\\\\')
        .replaceAll('"', '\\"')
        .replaceAll('\n', '\\n')
        .replaceAll('\t', '\\t');
    return '"$escaped"';
  }
}
