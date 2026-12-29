// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import '../document/spec_document_controller.dart';
import '../specs_document_editor_trail.dart';

/// How the secondary prose — the kinds `tomspecs :spec-readable` strips
/// (provenance, trace, editorial, aside) — is shown in a reading view.
enum SpecSecondaryProse {
  /// As written, its markers shown.
  shown,

  /// Its markers removed, its text kept.
  unmarked,

  /// Left out.
  hidden,
}

/// What a reading view shows (`tom_specs_editor_specification.md` §23.5):
/// never what is stored.
@immutable
class SpecReadingOptions {
  /// The options.
  const SpecReadingOptions({
    this.showEmpty = false,
    this.showAnnotations = true,
    this.secondary = SpecSecondaryProse.shown,
    this.readingColumn = true,
    this.fontScale = 1.0,
  });

  /// Reads [json] (what [toJson] wrote); unknown keys are ignored.
  factory SpecReadingOptions.fromJson(Map<String, Object?> json) =>
      SpecReadingOptions(
        showEmpty: json['showEmpty'] == true,
        showAnnotations: json['showAnnotations'] != false,
        secondary: SpecSecondaryProse.values.firstWhere(
          (v) => v.name == json['secondary'],
          orElse: () => SpecSecondaryProse.shown,
        ),
        readingColumn: json['readingColumn'] != false,
        fontScale: (json['fontScale'] as num?)?.toDouble() ?? 1.0,
      );

  /// Whether empty sections are shown, as chips under their parent.
  final bool showEmpty;

  /// Whether the review annotations are shown; else the document reads as
  /// if every mark were accepted and every comment and question removed.
  final bool showAnnotations;

  /// How the secondary prose is shown.
  final SpecSecondaryProse secondary;

  /// Whether the text stands in a reading column, else the panel's width.
  final bool readingColumn;

  /// The font size, as a factor.
  final double fontScale;

  /// Whether the view takes answers, comments and decisions: only while it
  /// shows the annotations and the secondary prose as written (a write
  /// would otherwise lose what is hidden).
  bool get editable => showAnnotations && secondary == SpecSecondaryProse.shown;

  /// These options with the given ones changed.
  SpecReadingOptions copyWith({
    bool? showEmpty,
    bool? showAnnotations,
    SpecSecondaryProse? secondary,
    bool? readingColumn,
    double? fontScale,
  }) => SpecReadingOptions(
    showEmpty: showEmpty ?? this.showEmpty,
    showAnnotations: showAnnotations ?? this.showAnnotations,
    secondary: secondary ?? this.secondary,
    readingColumn: readingColumn ?? this.readingColumn,
    fontScale: fontScale ?? this.fontScale,
  );

  /// The options as JSON, for a host's memory.
  Map<String, Object?> toJson() => {
    'showEmpty': showEmpty,
    'showAnnotations': showAnnotations,
    'secondary': secondary.name,
    'readingColumn': readingColumn,
    'fontScale': fontScale,
  };

  @override
  bool operator ==(Object other) =>
      other is SpecReadingOptions &&
      other.showEmpty == showEmpty &&
      other.showAnnotations == showAnnotations &&
      other.secondary == secondary &&
      other.readingColumn == readingColumn &&
      other.fontScale == fontScale;

  @override
  int get hashCode => Object.hash(
    showEmpty,
    showAnnotations,
    secondary,
    readingColumn,
    fontScale,
  );
}

/// Where a host remembers the reading options per document.
abstract interface class SpecReadingOptionsMemory {
  /// The options remembered for the document [documentKey], or null.
  SpecReadingOptions? optionsOf(String documentKey);

  /// Remembers [options] for [documentKey].
  void rememberOptions(String documentKey, SpecReadingOptions options);
}

/// A [SpecReadingOptionsMemory] in memory, for a host without its own.
class SpecReadingOptionsMap implements SpecReadingOptionsMemory {
  /// The options remembered, by document.
  final options = <String, SpecReadingOptions>{};

  @override
  SpecReadingOptions? optionsOf(String documentKey) => options[documentKey];

  @override
  void rememberOptions(String documentKey, SpecReadingOptions options) =>
      this.options[documentKey] = options;
}

/// The scheme of the links the reading view writes for empty sections.
const kSpecEmptySectionScheme = 'tomspecs-empty:';

/// The reading view and review mode of a document
/// (`tom_specs_editor_specification.md` §23.1, §23.5, §23.6): the active
/// root read as its rendition in the MD Browser component, which renders the
/// review notation natively and takes answers, options, proposed answers,
/// comments, inline comments, mark decisions, tracked edits and conflict
/// decisions. Every write lands in the document on its YAML form: the edited
/// rendition is read back by the runtime (`SpecDocumentMarkdown.parse`) and
/// applied to the root's values as one review step — so a round in the
/// reading view leaves the same document as the same round through the
/// runtime on the YAML form. No rendition is written to disk.
///
/// Links inside the specification open here, each jump an entry of the
/// history ([back], [forward]); a link to an external Markdown document goes
/// to [onExternalMarkdown]; any other link to [onLink].
class SpecReadingController extends ChangeNotifier {
  /// The reading view of [controller]'s document, writing as [author] (a
  /// review member id) at [clock]'s time.
  SpecReadingController({
    required this.controller,
    this.author,
    String Function()? clock,
    this.documentKey = 'document',
    this.memory,
    MdBrowserReviewTeam? team,
    bool reviewing = true,
    MdBrowserTrackingMemory? trackingMemory,
    this.onExternalMarkdown,
    this.onLink,
    this.onOpenEmptySection,
    this.documentFolder,
  }) : clock = clock ?? systemReviewTime {
    _options = memory?.optionsOf(documentKey) ?? const SpecReadingOptions();
    final root = _root();
    _render(root);
    browser = TomScope.withScope(
      'tom_md_browser_editor',
      () => MdBrowserController(
        text: _shown,
        path: root == null ? null : pathOf(root),
        store: _RenditionStore(this),
        author: author,
        clock: this.clock,
        readOnly: _readOnly,
        reviewing: reviewing,
        trackingMemory: trackingMemory,
        team: team,
        resolver: _SpecLinkResolver(this),
        onLink: _onLink,
      ),
    );
    controller.addListener(_onDocument);
    controller.searchHit.addListener(_highlightSearchHit);
    controller.readOnly.addListener(_onReadOnly);
    browser.addListener(_onBrowser);
    browser.readingPosition.addListener(_onReadingPosition);
  }

  /// The document's controller.
  final SpecDocumentController controller;

  /// The member id answers, comments, marks and tracked edits are signed with.
  final String? author;

  /// The change time written with every write.
  final String Function() clock;

  /// The document's key for [memory] (its path or URI).
  final String documentKey;

  /// Where the reading options are remembered, or null.
  final SpecReadingOptionsMemory? memory;

  /// Opens an external Markdown document (`*.md` outside the specification)
  /// at [anchor], in the MD Browser component in the host's window for it.
  final void Function(String path, String? anchor)? onExternalMarkdown;

  /// Opens any other link (a web address, a file of another kind).
  final void Function(MdBrowserLink link)? onLink;

  /// Opens an empty section shown as a chip (for authoring it).
  final void Function(String path)? onOpenEmptySection;

  /// The folder of the document's file: what a relative link to an external
  /// Markdown document is resolved against; null resolves it against the
  /// rendition's own (virtual) folder.
  final String? documentFolder;

  /// Whether nothing is typed in the view: while the options hide what a
  /// write would lose, or the document is read-only (its marks stay
  /// decidable, `tom_specs_editor_specification.md` §23.2).
  bool get _readOnly => !_options.editable || controller.isReadOnly;

  void _onReadOnly() => browser.setReadOnly(_readOnly);

  /// The MD Browser component showing the rendition.
  late final MdBrowserController browser;

  late SpecReadingOptions _options;
  String _shown = '';
  String _full = '';
  Map<int, String> _headingPaths = const {};

  /// For each shown line, the rendition line it is, or -1 for an inserted
  /// line (the chips of empty sections).
  List<int> _lineMap = const [];
  var _writing = false;
  final _readingPath = ValueNotifier<String?>(null);

  /// The options shown.
  SpecReadingOptions get options => _options;

  set options(SpecReadingOptions value) {
    if (value == _options) return;
    _options = value;
    memory?.rememberOptions(documentKey, value);
    specsDocumentEditorTrail('reading options ${value.toJson()}');
    browser.setReadOnly(_readOnly);
    _refresh();
    notifyListeners();
  }

  /// The path of the section in view (the reading position).
  ValueListenable<String?> get readingPath => _readingPath;

  /// The rendition as shown.
  String get shownText => _shown;

  /// The virtual path of [root]'s rendition.
  static String pathOf(SpecRoot root) =>
      '/tomspecs/${fileOf(root.sectionId ?? root.type)}';

  /// The file name the rendition of the root [rootSeg] is linked by.
  static String fileOf(String rootSeg) => '$rootSeg.tomspecs.md';

  SpecRoot? _root() {
    if (!controller.isModelLoaded) return null;
    final roots = controller.model.roots;
    if (roots.isEmpty) return null;
    final selector = controller.activeRootType;
    for (final r in roots) {
      if (selector != null && (r.type == selector || r.sectionId == selector)) {
        return r;
      }
    }
    return roots.first;
  }

  SpecRoot? _rootOfPath(String? path) {
    if (path == null || !controller.isModelLoaded) return null;
    final name = p.posix.basename(path);
    for (final r in controller.model.roots) {
      if (fileOf(r.sectionId ?? r.type) == name) return r;
    }
    return null;
  }

  SpecDocumentMarkdown _codec(SpecDocument document) => SpecDocumentMarkdown(
    controller.model,
    document,
    documentFiles: {
      for (final r in controller.model.roots)
        r.sectionId ?? r.type: fileOf(r.sectionId ?? r.type),
    },
  );

  /// Renders [root] as the options say: the full rendition (what writes
  /// apply to), and the text shown with its line map.
  void _render(SpecRoot? root) {
    if (root == null) {
      _full = _shown = '';
      _lineMap = const [];
      _headingPaths = const {};
      return;
    }
    var document = controller.document;
    if (!_options.showAnnotations ||
        _options.secondary != SpecSecondaryProse.shown) {
      const kinds = specStripNotationKinds;
      document = SpecDocumentStrip.strip(
        controller.document,
        SpecStripOptions.fromNames(
          drop: [
            if (!_options.showAnnotations) 'comments',
            if (_options.secondary == SpecSecondaryProse.hidden) ...kinds,
          ],
          unmark: [
            if (_options.secondary == SpecSecondaryProse.unmarked) ...kinds,
          ],
        ),
        model: controller.model,
        rootType: root.type,
      ).document;
    }
    final rendition = _codec(document).exportRootWithMap(root);
    _full = rendition.markdown;
    final lines = _full.split('\n');
    // The runtime counts lines from 1; the MD Browser component from 0.
    _headingPaths = {
      for (final e in rendition.headingPaths.entries)
        (e.key > 0 &&
                    e.key - 1 < lines.length &&
                    lines[e.key - 1].startsWith('#')
                ? e.key - 1
                : e.key):
            e.value,
    };
    final shown = <String>[];
    final map = <int>[];
    for (var i = 0; i < lines.length; i++) {
      // The chips of a section's empty children stand before the next
      // heading (or at the end).
      if (_options.showEmpty && lines[i].startsWith('#')) {
        _addChips(shown, map, i);
      }
      shown.add(lines[i]);
      map.add(i);
    }
    if (_options.showEmpty) _addChips(shown, map, lines.length);
    _shown = shown.join('\n');
    _lineMap = map;
  }

  /// The chips of the empty children of the section whose heading stands
  /// last before line [before].
  void _addChips(List<String> shown, List<int> map, int before) {
    String? path;
    for (var l = before - 1; l >= 0; l--) {
      if (_headingPaths.containsKey(l)) {
        path = _headingPaths[l];
        break;
      }
    }
    if (path == null) return;
    final empty = controller.emptyChildSections(path);
    if (empty.isEmpty) return;
    final chips = [
      for (final (child, label) in empty)
        '[$label](<$kSpecEmptySectionScheme$child>)',
    ].join(' · ');
    // A paragraph of its own: a blank line before and after.
    shown
      ..add('')
      ..add('*$chips*')
      ..add('');
    map
      ..add(-1)
      ..add(-1)
      ..add(-1);
  }

  void _refresh() {
    final root = _rootOfPath(browser.path) ?? _root();
    _render(root);
    browser.setText(_shown);
    // Its sections may have moved: the hit's section is found again.
    if (controller.searchHit.value != null) _highlightSearchHit();
  }

  void _onDocument() {
    if (_writing) return;
    // An edit elsewhere (the authoring tree, an agent, undo): shown again.
    _refresh();
  }

  void _onBrowser() {
    // A jump to another root's rendition selects that root.
    final root = _rootOfPath(browser.path);
    if (root == null) return;
    final seg = root.sectionId ?? root.type;
    final active = _root();
    if (active != null && (active.sectionId ?? active.type) != seg) {
      controller.setActiveRoot(root.type);
    }
  }

  void _onReadingPosition() {
    final heading = browser.readingPosition.value;
    _readingPath.value = heading == null ? null : pathAtShownLine(heading.line);
  }

  /// The section path a shown line stands under, or null.
  String? pathAtShownLine(int line) {
    for (var l = line; l >= 0; l--) {
      final full = l < _lineMap.length ? _lineMap[l] : -1;
      if (full >= 0 && _headingPaths.containsKey(full)) {
        return _headingPaths[full];
      }
    }
    return null;
  }

  /// The shown line of the heading of [path], or of its nearest section
  /// that has one; null when the rendition holds none of them.
  int? headingLineOf(String path) {
    var best = -1;
    var bestLength = -1;
    _headingPaths.forEach((line, headingPath) {
      final covers = path == headingPath || path.startsWith('$headingPath/');
      if (covers && headingPath.length > bestLength) {
        best = line;
        bestLength = headingPath.length;
      }
    });
    if (best < 0) return null;
    final shown = _lineMap.indexOf(best);
    return shown < 0 ? null : shown;
  }

  /// Reveals the section at [path]: its root selected, its heading
  /// scrolled to and emphasised, the jump an entry of the history.
  Future<bool> reveal(String path) async {
    final rootSeg = path.split('/').first;
    final root = controller.isModelLoaded
        ? controller.model.roots
              .where((r) => (r.sectionId ?? r.type) == rootSeg)
              .firstOrNull
        : null;
    if (root != null && browser.path != pathOf(root)) {
      controller.setActiveRoot(root.type);
      await browser.open(pathOf(root));
    }
    final line = headingLineOf(path);
    if (line == null) return false;
    specsDocumentEditorTrail('reading: reveal $path (line $line)');
    final shown = await browser.reveal(MdBrowserTarget.heading(line));
    _highlightSearchHit();
    return shown;
  }

  /// Highlights the search hit's matched text in its section of the
  /// rendition (`tom_specs_editor_specification.md` §23.4); nothing while no hit is shown or its section is not.
  void _highlightSearchHit() {
    final hit = controller.searchHit.value;
    final line = hit == null ? null : headingLineOf(hit.path);
    if (hit == null || line == null) {
      browser.searchHighlight = null;
      return;
    }
    browser.highlightSection(
      line,
      hit.terms.terms,
      caseSensitive: hit.terms.caseSensitive,
    );
  }

  /// Back to the place before the last jump.
  Future<bool> back() => browser.back();

  /// Forward to the place the last [back] left.
  Future<bool> forward() => browser.forward();

  void _onLink(MdBrowserLink link) {
    final reference = link.reference ?? '';
    if (reference.startsWith(kSpecEmptySectionScheme)) {
      onOpenEmptySection?.call(
        reference.substring(kSpecEmptySectionScheme.length),
      );
      return;
    }
    if (link.action == MdLinkAction.openOther && link.path != null) {
      specsDocumentEditorTrail('reading: external markdown ${link.path}');
      onExternalMarkdown?.call(link.path!, link.anchor);
      return;
    }
    onLink?.call(link);
  }

  /// Applies [edit] (on the shown text) to the document through the
  /// rendition; answers the write.
  Future<MdBrowserWrite> _apply(MdLineEdit edit) async {
    if (!_options.editable || !controller.isModelLoaded) {
      return MdBrowserWrite.refused(
        MdEditRefusal.changed,
        detail: controller.texts.text('reading.readOnlyMessage.text'),
      );
    }
    final full = _toFull(edit);
    if (full == null) {
      return const MdBrowserWrite.refused(MdEditRefusal.changed);
    }
    final next = applyMdLineEdit(_full, full);
    final text = next.text;
    if (text == null) return MdBrowserWrite.refused(next.refusal!);
    final result = _codec(controller.document).parse(text);
    if (result.rejections.isNotEmpty) {
      specsDocumentEditorTrail(
        'reading: write refused, ${result.rejections.length} rejection(s)',
      );
      return MdBrowserWrite.refused(
        MdEditRefusal.changed,
        detail: result.rejections.first.toString(),
      );
    }
    final root = _rootOfPath(browser.path) ?? _root();
    _writing = true;
    try {
      controller.reviewEdit(
        root?.sectionId ?? root?.type ?? '',
        (doc) => doc.applyMarkdownResult(result, allowRejections: false),
      );
    } finally {
      _writing = false;
    }
    _render(root);
    specsDocumentEditorTrail('reading: written through the rendition');
    return MdBrowserWrite.written(_shown);
  }

  /// [edit] on the shown text as an edit of the full rendition, or null when
  /// it touches an inserted line.
  MdLineEdit? _toFull(MdLineEdit edit) {
    int? fullLine(int shown) {
      if (shown >= _lineMap.length) {
        return _full.split('\n').length;
      }
      final f = _lineMap[shown];
      return f < 0 ? null : f;
    }

    for (var l = edit.startLine; l < edit.endLine; l++) {
      if (l < _lineMap.length && _lineMap[l] < 0) return null;
    }
    // An insertion at an inserted line goes before the next rendition line.
    var start = edit.startLine;
    while (start < _lineMap.length && _lineMap[start] < 0) {
      start++;
    }
    final from = fullLine(start);
    if (from == null) return null;
    final to = edit.endLine == edit.startLine
        ? from
        : (fullLine(edit.endLine - 1) ?? from) + 1;
    return MdLineEdit(
      startLine: from,
      endLine: to,
      expected: edit.expected,
      replacement: edit.replacement,
    );
  }

  @override
  void dispose() {
    controller.removeListener(_onDocument);
    controller.searchHit.removeListener(_highlightSearchHit);
    controller.readOnly.removeListener(_onReadOnly);
    browser
      ..removeListener(_onBrowser)
      ..readingPosition.removeListener(_onReadingPosition)
      ..dispose();
    _readingPath.dispose();
    super.dispose();
  }
}

/// The store the MD Browser component reads and writes the rendition through.
class _RenditionStore implements MdBrowserStore {
  _RenditionStore(this.reading);

  final SpecReadingController reading;

  @override
  Future<String> read(String path) async {
    final root = reading._rootOfPath(path);
    if (root == null) throw StateError('no root of the document at $path');
    reading._render(root);
    return reading._shown;
  }

  @override
  Future<MdBrowserWrite> applyLineEdit(String path, MdLineEdit edit) =>
      reading._apply(edit);
}

/// Links in the rendition: a place inside the specification (an anchor, a
/// root's rendition) opens in the reading view with a history entry; an
/// empty section's chip and an external Markdown document go to the
/// reading controller.
class _SpecLinkResolver extends MdBrowserLinkResolver {
  _SpecLinkResolver(this.reading);

  final SpecReadingController reading;

  @override
  MdBrowserLink resolve(String href, {String? from}) {
    final link = href.trim();
    if (link.startsWith(kSpecEmptySectionScheme)) {
      return MdBrowserLink(MdLinkAction.openOther, link, reference: link);
    }
    final resolved = super.resolve(href, from: from);
    switch (resolved.action) {
      case MdLinkAction.scrollToAnchor when from != null:
        // A jump inside the rendition: an entry of the history.
        return MdBrowserLink(
          MdLinkAction.openDocument,
          href,
          path: from,
          anchor: resolved.anchor,
        );
      case MdLinkAction.openDocument:
        if (reading._rootOfPath(resolved.path) != null) return resolved;
        // A Markdown document outside the specification: resolved against
        // the document's own folder.
        final folder = reading.documentFolder;
        final hash = link.indexOf('#');
        final part = Uri.decodeComponent(
          hash >= 0 ? link.substring(0, hash) : link,
        );
        final path = folder == null || p.posix.isAbsolute(part)
            ? resolved.path
            : p.posix.normalize(p.posix.join(folder, part));
        return MdBrowserLink(
          MdLinkAction.openOther,
          href,
          path: path,
          anchor: resolved.anchor,
          reference: href,
        );
      default:
        return resolved;
    }
  }
}
