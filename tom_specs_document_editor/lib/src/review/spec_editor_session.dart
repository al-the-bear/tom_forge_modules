// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import '../document/spec_document_controller.dart';
import '../engine/spec_document_search.dart';
import '../specs_document_editor_trail.dart';
import 'spec_document_review.dart';
import 'spec_reading.dart';
import 'spec_review_items.dart';

/// The editor's two modes over one document (`tom_specs_editor_specification.md`
/// §23.1).
enum SpecEditorMode {
  /// The compact tree, every value editable.
  authoring,

  /// The reading view, answered, commented and marked in place; track
  /// changes on.
  review,
}

/// One open document in the full TomSpecs editor
/// (`tom_specs_editor_specification.md` §23): its mode, its reading view,
/// its review on the YAML form, its search, and the navigation contract a
/// host builds its outline and review-item list on (DE10) — [reveal] an
/// item, the [readingPosition], [changed] after every edit and decision.
/// Names no host.
class SpecEditorSession extends ChangeNotifier {
  /// The session of [controller]'s document, reviewing as [author] (a
  /// review member id) at [clock]'s time.
  SpecEditorSession({
    required this.controller,
    this.author,
    String Function()? clock,
    this.documentKey = 'document',
    this.readingMemory,
    this.team,
    this.trackingMemory,
    this.onExternalMarkdown,
    this.onLink,
    this.documentFolder,
    SpecEditorMode mode = SpecEditorMode.authoring,
  }) : clock = clock ?? systemReviewTime,
       _mode = mode {
    controller.addListener(_onDocument);
  }

  /// The document's controller.
  final SpecDocumentController controller;

  /// The member id answers, comments, marks and tracked edits are signed
  /// with.
  final String? author;

  /// The change time written with every write.
  final String Function() clock;

  /// The document's key for the hosts' memories (its path or URI).
  final String documentKey;

  /// Where the reading options are remembered per document, or null.
  final SpecReadingOptionsMemory? readingMemory;

  /// The review team chips are named and coloured by.
  final MdBrowserReviewTeam? team;

  /// Where the track-changes switch is remembered per document, or null.
  final MdBrowserTrackingMemory? trackingMemory;

  /// Opens an external Markdown document in the MD Browser component in the
  /// host's window for it.
  final void Function(String path, String? anchor)? onExternalMarkdown;

  /// Opens any other link.
  final void Function(MdBrowserLink link)? onLink;

  /// The folder of the document's file (relative links to external Markdown
  /// documents are resolved against it), or null.
  final String? documentFolder;

  SpecEditorMode _mode;
  SpecReadingController? _reading;
  final _position = ValueNotifier<String?>(null);
  final _changed = StreamController<void>.broadcast();
  SpecReviewItems? _items;
  var _itemsVersion = -1;
  SpecReviewAnnotation? _item;

  /// The mode shown.
  SpecEditorMode get mode => _mode;

  set mode(SpecEditorMode value) {
    if (value == _mode) return;
    _mode = value;
    specsDocumentEditorTrail('mode ${value.name}');
    _syncBrowserTracking();
    notifyListeners();
  }

  bool? _trackOverride;

  /// Whether a typed edit is written as a tracked change (DE4): as switched
  /// for this document, else as the host remembers it ([trackingMemory]
  /// under [documentKey]), else the mode's — on in review, off in authoring.
  /// In authoring the tree's value fields then edit with the changes shown
  /// as typed; in review the reading view's track-changes button is this
  /// switch.
  bool get trackChanges =>
      _trackOverride ??
      trackingMemory?.trackingOf(documentKey) ??
      (_mode == SpecEditorMode.review);

  /// Switches track changes for this document, overriding the mode's.
  set trackChanges(bool value) {
    _trackOverride = value;
    trackingMemory?.rememberTracking(documentKey, value);
    specsDocumentEditorTrail('track changes ${value ? 'on' : 'off'}');
    _syncBrowserTracking();
    notifyListeners();
  }

  /// Puts the reading view's switch to [trackChanges].
  void _syncBrowserTracking() {
    final browser = _reading?.browser;
    if (browser != null && browser.tracking != trackChanges) {
      browser.tracking = trackChanges;
    }
  }

  /// The reading view (made when first asked for).
  SpecReadingController get reading {
    final r = _reading;
    if (r != null) return r;
    final made = SpecReadingController(
      controller: controller,
      author: author,
      clock: clock,
      documentKey: documentKey,
      memory: readingMemory,
      team: team,
      trackingMemory: trackingMemory,
      onExternalMarkdown: onExternalMarkdown,
      onLink: onLink,
      documentFolder: documentFolder,
      onOpenEmptySection: (path) {
        // An empty section's chip: authored in the tree, opened there.
        mode = SpecEditorMode.authoring;
        unawaited(reveal(path));
      },
    );
    made.readingPath.addListener(() {
      if (_mode == SpecEditorMode.review) {
        _position.value = made.readingPath.value;
      }
    });
    _reading = made;
    // One switch: the reading view's track-changes button switches it, and
    // it starts as the document's.
    _syncBrowserTracking();
    made.browser.addListener(() {
      if (made.browser.tracking != trackChanges) {
        trackChanges = made.browser.tracking;
      }
    });
    return made;
  }

  /// The review on the YAML form, signed as [author].
  late final SpecDocumentReview review = SpecDocumentReview(
    controller,
    author: author,
    clock: clock,
  );

  /// Search through `tom_spec_engine_scripting`.
  late final SpecDocumentSearch search = SpecDocumentSearch(controller);

  /// The open review items, read again when the document changed.
  SpecReviewItems get items {
    if (_items == null || _itemsVersion != controller.version) {
      _items = SpecReviewItems.of(controller.document);
      _itemsVersion = controller.version;
    }
    return _items!;
  }

  /// The section in view (DE10): in review mode the reading view's; in
  /// authoring the section last revealed.
  ValueListenable<String?> get readingPosition => _position;

  /// Reported after every edit and decision (DE10).
  Stream<void> get changed => _changed.stream;

  void _onDocument() {
    if (!_changed.isClosed) _changed.add(null);
  }

  /// Reveals the section at [path] (DE10): in review mode in the reading
  /// view, in authoring in the tree (what hides it opened).
  Future<bool> reveal(String path) async {
    specsDocumentEditorTrail('session: reveal $path');
    if (_mode == SpecEditorMode.review) return reading.reveal(path);
    controller.requestReveal(path);
    _position.value = path;
    return true;
  }

  /// Steps to the next open review item and reveals it; null when none.
  Future<SpecReviewAnnotation?> nextItem() => _step(items.next(_item));

  /// Steps to the previous open review item and reveals it.
  Future<SpecReviewAnnotation?> previousItem() => _step(items.previous(_item));

  Future<SpecReviewAnnotation?> _step(SpecReviewAnnotation? item) async {
    _item = item;
    if (item != null) await reveal(item.path);
    notifyListeners();
    return item;
  }

  /// The review item stepped to last, or null.
  SpecReviewAnnotation? get currentItem => _item;

  @override
  void dispose() {
    controller.removeListener(_onDocument);
    _reading?.dispose();
    _position.dispose();
    unawaited(_changed.close());
    super.dispose();
  }
}
