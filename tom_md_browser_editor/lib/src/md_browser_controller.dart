// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show systemReviewTime;

import 'editing/md_browser_store.dart';
import 'editing/md_review_text.dart';
import 'md_browser_texts.dart';
import 'md_browser_trail.dart';
import 'editing/md_release_writing.dart';
import 'model/md_browser_document.dart';
import 'model/md_search_highlight.dart';
import 'model/md_browser_target.dart';
import 'model/md_review_round.dart';
import 'navigation/md_browser_links.dart';
import 'view/md_browser_style.dart';

/// Reads the text of the document at a path (the host's file system).
typedef MdBrowserLoader = Future<String> Function(String path);

/// A link the browser does not follow itself: a URL, a file for an editor,
/// a typed reference, or one that leads nowhere.
typedef MdBrowserLinkHandler = void Function(MdBrowserLink link);

/// Where the host remembers, per document, whether track changes is on.
abstract interface class MdBrowserTrackingMemory {
  /// Whether track changes was switched on (true) or off (false) for the
  /// document at [path]; null when it was never switched.
  bool? trackingOf(String path);

  /// Remembers the switch for the document at [path].
  void rememberTracking(String path, bool on);
}

/// A [MdBrowserTrackingMemory] in memory, for a host without its own.
class MdBrowserTrackingMap implements MdBrowserTrackingMemory {
  /// The switches remembered, by path.
  final switches = <String, bool>{};

  @override
  bool? trackingOf(String path) => switches[path];

  @override
  void rememberTracking(String path, bool on) => switches[path] = on;
}

/// The MD Browser's state, and the navigation API a host drives an outline
/// and a review-item list with:
///
/// - [reveal] scrolls to an item (a heading, question, comment, mark or
///   conflict block, addressed by the runtime's position of it,
///   [MdBrowserTarget]) and highlights it;
/// - [readingPosition] is the heading in view, updated as the reader scrolls;
/// - [changed] fires when the document's text changes (another document
///   shown, the file grown or reloaded), so the host lists its items again.
///
/// Links are followed with back and forward ([open], [follow], [back],
/// [forward]), each document shown again where the reader left it; [liveMode]
/// follows a growing file.
class MdBrowserController extends ChangeNotifier {
  /// A browser showing [text] (of the document at [path]); [loader] reads
  /// the documents links lead to; [onLink] gets the links it does not follow.
  MdBrowserController({
    String text = '',
    String? path,
    MdBrowserLoader? loader,
    this.store,
    this.onLink,
    this.author,
    String Function()? clock,
    bool readOnly = false,
    this.nextCommentNumber,
    this.reviewing = false,
    this.trackingMemory,
    MdBrowserLinkResolver? resolver,
    MdBrowserReviewTeam? team,
    bool liveMode = false,
    MdBrowserTexts? texts,
    this.release,
  }) : loader = loader ?? store?.read,
       clock = clock ?? systemReviewTime,
       _readOnly = readOnly,
       resolver = resolver ?? MdBrowserLinkResolver(),
       texts = texts ?? MdBrowserTexts(),
       _team = team,
       _liveMode = liveMode,
       _toEnd = liveMode,
       _document = MdBrowserDocument.parse(text) {
    if (path != null) history.push(MdBrowserHistoryEntry(path));
  }

  /// The release in work the document belongs to (release_cycles
  /// 05a_rcy3b), or null when its edits are written plainly: while set, an
  /// accepted change proposal becomes a release change mark naming the
  /// release's change items, and a text edit is written as release change
  /// marks against the round original, as the VS Code extension's host
  /// writes them (md_release_writing.dart). The host sets it for a document
  /// of a release in work, and back to null when another document is shown.
  MdBrowserRelease? release;

  /// The texts and grades of the browser's views, read under the scope the
  /// controller was constructed in (the scope the host mounts the package
  /// under).
  final MdBrowserTexts texts;

  /// Reads linked documents (default: the [store]'s read); null: links to
  /// documents go to [onLink].
  final MdBrowserLoader? loader;

  /// Where the document's edits are written (the host's store); null: the
  /// browser only reads.
  final MdBrowserStore? store;

  /// The member id or name comments are signed with, or null.
  final String? author;

  /// The change time an edit records (SOM §11.9.10), `2026-11-07T14:05+01:00`:
  /// by default the system clock in its offset, as the MD Browser page.
  final String Function() clock;

  bool _readOnly;

  /// Whether nothing is typed into the document (answers, comments, edits);
  /// marks are still decided.
  bool get readOnly => _readOnly;

  /// Switches [readOnly] (a host's read-only document, a reading view that
  /// hides what a write would lose).
  void setReadOnly(bool value) {
    if (value == _readOnly) return;
    _readOnly = value;
    mdBrowserTrail('read only ${value ? 'on' : 'off'}');
    notifyListeners();
  }

  /// The TomSpecs runtime's next comment number of a SOM document (its
  /// comments are numbered document-wide), or null for plain Markdown.
  final int? nextCommentNumber;

  /// Whether the browser can change the document: a store and a path.
  bool get canEdit => store != null && path != null;

  /// Whether the document was opened from a review set: track changes is
  /// then on by default.
  final bool reviewing;

  /// Where the host remembers track changes per document, or null.
  final MdBrowserTrackingMemory? trackingMemory;

  bool _editMode = false;
  bool? _tracking;
  String? _teamFilter;
  MdReviewRound? _reviewRound;

  /// The one member whose marks, comments and answers are shown ("only
  /// Alice's"); the others' are dimmed. Null shows everyone.
  String? get teamFilter => _teamFilter;

  set teamFilter(String? id) {
    if (id == _teamFilter) return;
    _teamFilter = id;
    mdBrowserTrail('team filter ${id ?? 'everyone'}');
    notifyListeners();
  }

  /// The review round of the document, once [loadReviewRound] read it.
  MdReviewRound? get reviewRound => _reviewRound;

  /// Reads the review round the document is in (webwork D39 §11.2: its
  /// review's `review.yaml` and the round's `consolidated/merge-report.json`;
  /// an earlier round folder's `round.yaml` and `merged/merge-report.json`)
  /// with the [loader]; its team becomes the document's when none is set.
  /// Null when the document is in no round.
  Future<MdReviewRound?> loadReviewRound() async {
    final p = path, read = loader;
    if (p == null || read == null) return null;
    final round = await MdReviewRound.read(p, read);
    _reviewRound = round;
    if (round != null) {
      _team ??= round.team;
      mdBrowserTrail(
        'review round ${round.round ?? '(earlier layout)'}: '
        '${round.returned.length} returned',
      );
    }
    notifyListeners();
    return round;
  }

  /// Whether blocks are edited in place (the toolbar's edit mode).
  bool get editMode => _editMode;

  set editMode(bool value) {
    if (value == _editMode) return;
    _editMode = value;
    mdBrowserTrail('edit mode ${value ? 'on' : 'off'}');
    notifyListeners();
  }

  /// Whether a typed edit of a block is written as marked changes (track
  /// changes): as the user switched it for this document, else as the host
  /// remembers it, else on when reviewing — a document opened from a review
  /// set, or one holding review marks — and off for ordinary text.
  bool get tracking {
    final p = path;
    return _tracking ??
        (p == null ? null : trackingMemory?.trackingOf(p)) ??
        (reviewing || _document.holdsReviewMarks);
  }

  set tracking(bool value) {
    _tracking = value;
    final p = path;
    if (p != null) trackingMemory?.rememberTracking(p, value);
    mdBrowserTrail('track changes ${value ? 'on' : 'off'}');
    notifyListeners();
  }

  /// Writes [edit] through the [store]: the document shows the new text.
  /// Refused (the file changed since it was shown, or the lines are gone),
  /// the document is read again and shown as it is now.
  Future<MdBrowserWrite> applyEdit(MdLineEdit edit) async {
    final s = store, p = path;
    if (s == null || p == null) {
      throw StateError('the browser has no store to write to');
    }
    mdBrowserTrail('edit $edit');
    final result = await s.applyLineEdit(p, edit);
    if (result.ok) {
      setText(result.text!);
    } else {
      mdBrowserTrail('edit refused: ${result.refusal}; reloading');
      setText(await s.read(p));
    }
    return result;
  }

  /// Gets the links the browser does not follow.
  final MdBrowserLinkHandler? onLink;

  /// Resolves links.
  final MdBrowserLinkResolver resolver;

  /// The documents visited.
  final history = MdBrowserHistory();

  MdBrowserDocument _document;
  MdBrowserReviewTeam? _team;
  bool _liveMode;
  final _changed = StreamController<MdBrowserDocument>.broadcast();
  final _reading = ValueNotifier<MdBrowserHeading?>(null);
  final _revealed = ValueNotifier<MdBrowserTarget?>(null);
  _Reveal? _pendingReveal;
  MdBrowserReadingPosition? _pendingRestore;
  String? _pendingAnchor;
  bool _toEnd;
  var _attached = 0;

  /// The document shown.
  MdBrowserDocument get document => _document;

  MdSearchHighlight? _searchHighlight;

  /// The search hit's text highlighted in the document shown, or null.
  MdSearchHighlight? get searchHighlight => _searchHighlight;

  set searchHighlight(MdSearchHighlight? value) {
    if (value == _searchHighlight) return;
    _searchHighlight = value;
    mdBrowserTrail(
      value == null ? 'search highlight off' : 'search highlight $value',
    );
    notifyListeners();
  }

  /// Highlights [terms] in the section whose heading is on [line]: up to the
  /// next heading at its level or above (a search hit in that section).
  void highlightSection(
    int line,
    List<String> terms, {
    bool caseSensitive = false,
  }) {
    final headings = _document.headings;
    final at = headings.indexWhere((h) => h.line == line);
    int? end;
    if (at >= 0) {
      final level = headings[at].level;
      for (final h in headings.skip(at + 1)) {
        if (h.level <= level) {
          end = h.line;
          break;
        }
      }
    }
    searchHighlight = MdSearchHighlight(
      terms,
      caseSensitive: caseSensitive,
      fromLine: line,
      toLine: end,
    );
  }

  /// Its text.
  String get text => _document.text;

  /// Its path, or null.
  String? get path => history.current?.path;

  /// The review team chips are named and coloured by.
  MdBrowserReviewTeam? get team => _team;

  set team(MdBrowserReviewTeam? value) {
    _team = value;
    notifyListeners();
  }

  /// Whether the view follows the end of a growing file: it stays at the
  /// end while the file grows, until the reader scrolls up.
  bool get liveMode => _liveMode;

  set liveMode(bool value) {
    if (value == _liveMode) return;
    _liveMode = value;
    mdBrowserTrail('live mode ${value ? 'on' : 'off'}');
    if (value) _toEnd = true;
    notifyListeners();
  }

  /// Fires with the document whenever its text changes.
  Stream<MdBrowserDocument> get changed => _changed.stream;

  /// The heading in view (the section being read), or null above the first.
  ValueListenable<MdBrowserHeading?> get readingPosition => _reading;

  /// The item last revealed, while it is highlighted.
  ValueListenable<MdBrowserTarget?> get revealed => _revealed;

  /// Whether there is a document to go back to.
  bool get canGoBack => history.canGoBack;

  /// Whether there is one to go forward to.
  bool get canGoForward => history.canGoForward;

  /// Shows [text] as the document's text (the file changed: grown, edited
  /// outside, reloaded). In live mode the view stays at the end.
  void setText(String text) {
    final normalized = text.replaceAll('\r\n', '\n');
    if (normalized == _document.text) return;
    _show(normalized);
    if (_liveMode) _toEnd = true;
    notifyListeners();
  }

  /// Shows the document at [path] (at [anchor]) as a new history entry.
  Future<void> open(String path, {String? anchor}) async {
    final read = loader;
    if (read == null) throw StateError('no loader to read $path with');
    final text = await read(path);
    history.push(MdBrowserHistoryEntry(path));
    _tracking = null;
    _reviewRound = null;
    _teamFilter = null;
    mdBrowserTrail('open $path${anchor == null ? '' : '#$anchor'}');
    _show(text);
    _pendingAnchor = anchor;
    notifyListeners();
  }

  /// Reads the document shown again.
  Future<void> reload() async {
    final p = path, read = loader;
    if (p == null || read == null) return;
    setText(await read(p));
  }

  /// Follows [href] from the document shown: an anchor or a Markdown
  /// document is shown here; every other link goes to [onLink]. A document
  /// that cannot be read goes to [onLink] as an error.
  Future<MdBrowserLink> follow(String href) async {
    var link = resolver.resolve(href, from: path);
    mdBrowserTrail('follow $href → ${link.action.name}');
    switch (link.action) {
      case MdLinkAction.scrollToAnchor:
        _pendingAnchor = link.anchor;
        notifyListeners();
      case MdLinkAction.openDocument when loader != null:
        try {
          await open(link.path!, anchor: link.anchor);
        } on Object catch (e) {
          link = MdBrowserLink(
            MdLinkAction.error,
            link.href,
            path: link.path,
            problem: MdLinkProblem.unreadable,
            detail: '$e',
          );
          onLink?.call(link);
        }
      default:
        onLink?.call(link);
    }
    return link;
  }

  /// The previous document, where the reader was in it.
  Future<bool> back() => _step(-1);

  /// The next document, where the reader was in it.
  Future<bool> forward() => _step(1);

  Future<bool> _step(int step) async {
    final read = loader;
    if (read == null) return false;
    final entry = step < 0 ? history.goBack() : history.goForward();
    if (entry == null) return false;
    try {
      final text = await read(entry.path);
      mdBrowserTrail(
        '${step < 0 ? 'back' : 'forward'} to ${entry.path} at ${entry.position}',
      );
      _tracking = null;
      _reviewRound = null;
      _teamFilter = null;
      _show(text);
      _pendingRestore = entry.position;
      notifyListeners();
      return true;
    } on Object {
      history.undo(step);
      rethrow;
    }
  }

  void _show(String text) {
    _document = MdBrowserDocument.parse(text);
    _revealed.value = null;
    _changed.add(_document);
  }

  /// Scrolls to [target] and highlights it. Completes with whether the
  /// document has such an item (false also when no view shows the browser).
  Future<bool> reveal(MdBrowserTarget target) {
    mdBrowserTrail('reveal $target');
    if (_attached == 0) return Future.value(false);
    _pendingReveal?.done.complete(false);
    final r = _Reveal(target);
    _pendingReveal = r;
    notifyListeners();
    return r.done.future;
  }

  @override
  void dispose() {
    _pendingReveal?.done.complete(false);
    _pendingReveal = null;
    unawaited(_changed.close());
    _reading.dispose();
    _revealed.dispose();
    super.dispose();
  }
}

class _Reveal {
  _Reveal(this.target);
  final MdBrowserTarget target;
  final done = Completer<bool>();
}

/// What the view takes from the controller; not part of the package's API.
extension MdBrowserControllerView on MdBrowserController {
  /// A view starts showing the controller.
  void attachView() => _attached++;

  /// A view stops showing it.
  void detachView() => _attached--;

  /// The reveal to carry out, once: its target and how to answer it.
  (MdBrowserTarget, void Function(bool found))? takeReveal() {
    final r = _pendingReveal;
    _pendingReveal = null;
    if (r == null) return null;
    return (
      r.target,
      (found) {
        if (!r.done.isCompleted) r.done.complete(found);
      },
    );
  }

  /// The reading position to restore, once (going back or forward).
  MdBrowserReadingPosition? takeRestore() {
    final p = _pendingRestore;
    _pendingRestore = null;
    return p;
  }

  /// The anchor to scroll to, once.
  String? takeAnchor() {
    final a = _pendingAnchor;
    _pendingAnchor = null;
    return a;
  }

  /// Whether the view is to go to the end, once (live mode).
  bool takeToEnd() {
    final e = _toEnd;
    _toEnd = false;
    return e;
  }

  /// The view reports where the reader is.
  void reportReading(MdBrowserHeading? heading, MdBrowserReadingPosition at) {
    if (_reading.value != heading) {
      mdBrowserTrail('reading ${heading?.text ?? '(top)'}');
      _reading.value = heading;
    }
    history.current?.position = at;
  }

  /// The view highlights [target] (null: the highlight is over).
  void reportRevealed(MdBrowserTarget? target) => _revealed.value = target;
}
