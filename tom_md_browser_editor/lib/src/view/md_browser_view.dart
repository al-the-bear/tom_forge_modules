// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show SpecMarkKind, SpecReviewAnnotationKind;

import '../editing/md_browser_editing.dart';
import '../editing/md_inline_comments.dart';
import '../model/md_browser_syntaxes.dart' show mdPlainText;
import '../editing/md_review_text.dart' show mdbWriteComment;
import '../editing/md_team_review.dart';
import '../editing/md_team_review_text.dart'
    show MdConflictChoice, mdbConflictChosenText;
import '../md_browser_controller.dart';
import '../md_browser_texts.dart';
import '../md_browser_trail.dart';
import '../model/md_browser_document.dart';
import '../model/md_browser_target.dart';
import '../model/md_search_highlight.dart';
import '../navigation/md_browser_links.dart';
import 'md_block_renderer.dart';
import 'md_browser_style.dart';
import 'md_inline_comment_card.dart';
import 'md_review_actions.dart';
import 'md_review_blocks.dart';
import 'md_tracked_field.dart';

/// The MD Browser: the document of [controller] rendered natively — Markdown
/// with mermaid and math, and the review notation — with native selection,
/// links followed through the controller, and the navigation API carried
/// out (reveal, reading position, live mode, back and forward to the
/// reading position).
///
/// Blocks are built as they come near the view, so a long document opens at
/// once; going to a block not built yet scrolls to where it is estimated to
/// be, then to where it is once built.
class MdBrowserView extends StatefulWidget {
  /// The view of [controller].
  const MdBrowserView({
    super.key,
    required this.controller,
    this.imageBuilder,
    this.selectable = true,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    this.highlightDuration = const Duration(seconds: 2),
    this.debugRenderLog,
  });

  /// The browser's state.
  final MdBrowserController controller;

  /// Builds the document's images; null: http(s) images load from the
  /// network, others show their alt text.
  final MdBrowserImageBuilder? imageBuilder;

  /// Whether the text can be selected.
  final bool selectable;

  /// The space around the document.
  final EdgeInsets padding;

  /// How long a revealed item stays highlighted.
  final Duration highlightDuration;

  /// Where the view records what it rendered (the fixtures' comparison with
  /// the MD Browser page); null in a product. Set, the view builds every
  /// block at once, so the record is the whole document's.
  final MdRenderLog? debugRenderLog;

  @override
  State<MdBrowserView> createState() => MdBrowserViewState();
}

/// The view's state.
class MdBrowserViewState extends State<MdBrowserView> {
  final _scroll = ScrollController();
  MdBrowserDocument? _shown;
  var _keys = <GlobalKey>[];
  var _cache = <Widget?>[];
  final _built = <int>{};
  MdRenderContext? _ctx;
  MdBrowserReviewTeam? _team;
  Brightness? _brightness;
  bool _editModeShown = false;
  String? _teamFilterShown;
  MdSearchHighlight? _searchHighlightShown;
  bool _readOnlyShown = false;
  (int, int?)? _flash;
  MdBrowserTarget? _flashTarget;
  Timer? _flashTimer;
  Timer? _readingTimer;
  Timer? _heartbeat;
  void Function(FlutterErrorDetails)? _previousOnError;
  var _pinned = true;
  var _afterLayoutQueued = false;
  // A heading revealed is the one read until the reader scrolls.
  int? _revealedHeading;
  var _moves = 0;

  /// The scroll controller of the document (tests and hosts read offsets).
  ScrollController get scrollController => _scroll;

  /// The item highlighted now, or null.
  MdBrowserTarget? get highlighted => _flashTarget;

  @override
  void initState() {
    super.initState();
    widget.controller
      ..attachView()
      ..addListener(_onController);
    _scroll.addListener(_onScroll);
    if (kMdBrowserDebug) {
      _previousOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        mdBrowserTrail('FlutterError: ${details.exceptionAsString()}');
        _previousOnError?.call(details);
      };
      _heartbeat = Timer.periodic(
        const Duration(seconds: 1),
        (_) => mdBrowserTrail('heartbeat'),
      );
    }
    mdBrowserTrail('view attached');
    _queueAfterLayout();
  }

  @override
  void didUpdateWidget(MdBrowserView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller
        ..removeListener(_onController)
        ..detachView();
      widget.controller
        ..attachView()
        ..addListener(_onController);
      _shown = null;
      _queueAfterLayout();
    }
  }

  @override
  void dispose() {
    widget.controller
      ..removeListener(_onController)
      ..detachView();
    _flashTimer?.cancel();
    _readingTimer?.cancel();
    _heartbeat?.cancel();
    if (kMdBrowserDebug) FlutterError.onError = _previousOnError;
    _scroll.dispose();
    mdBrowserTrail('view detached');
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    setState(() {});
    _queueAfterLayout();
  }

  void _queueAfterLayout() {
    if (_afterLayoutQueued) return;
    _afterLayoutQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _afterLayoutQueued = false;
      if (mounted) unawaited(_afterLayout());
    });
  }

  /// What the controller asked for, once the document is laid out.
  Future<void> _afterLayout() async {
    final c = widget.controller;
    try {
      final restore = c.takeRestore();
      if (restore != null) await _restore(restore);
      final anchor = c.takeAnchor();
      if (anchor != null) await _goToAnchor(anchor);
      if (c.takeToEnd() && c.liveMode && _pinned) await _toEnd();
      final reveal = c.takeReveal();
      if (reveal != null) reveal.$2(await _reveal(reveal.$1));
      _reportReading();
    } catch (e, s) {
      mdBrowserReport(e, s, 'positioning the MD Browser');
    }
  }

  // -------------------------------------------------------------------------
  // Positions.
  // -------------------------------------------------------------------------

  /// The scroll offset that puts block [i]'s top at the view's top, or null
  /// while it is not built.
  double? _offsetOf(int i) {
    if (i < 0 || i >= _keys.length) return null;
    final box = _keys[i].currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return null;
    return viewport.getOffsetToReveal(box, 0).offset;
  }

  void _jump(double offset) {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    _scroll.jumpTo(offset.clamp(p.minScrollExtent, p.maxScrollExtent));
  }

  Future<void> _frame() async {
    SchedulerBinding.instance.scheduleFrame();
    await SchedulerBinding.instance.endOfFrame;
  }

  /// Scrolls so block [i]'s top is [above] below the view's top, plus
  /// [delta]: to where it is estimated to be while it is not built, then to
  /// where it is. False when it could not be reached.
  Future<bool> _bringTo(int i, {double above = 0, double delta = 0}) async {
    final move = ++_moves;
    for (var step = 0; step < 12; step++) {
      if (!mounted || move != _moves || !_scroll.hasClients) return false;
      final o = _offsetOf(i);
      if (o != null) {
        final target = o + delta - above;
        if ((_scroll.position.pixels - target).abs() < 0.5 ||
            (target <= 0 && _scroll.position.pixels <= 0) ||
            (target >= _scroll.position.maxScrollExtent &&
                _scroll.position.pixels >= _scroll.position.maxScrollExtent)) {
          return true;
        }
        _jump(target);
      } else {
        _jump(_estimate(i));
      }
      await _frame();
    }
    return _offsetOf(i) != null;
  }

  /// Where block [i] probably is: interpolated from the blocks built, else
  /// from the average extent.
  double _estimate(int i) {
    final built = _built.toList()..sort();
    int? below, over;
    for (final b in built) {
      if (b <= i) below = b;
      if (b >= i && over == null) over = b;
    }
    final p = _scroll.position;
    final total = p.maxScrollExtent + p.viewportDimension;
    final average = total / (_keys.isEmpty ? 1 : _keys.length);
    if (below != null) {
      final o = _offsetOf(below);
      if (o != null) return o + (i - below) * average;
    }
    if (over != null) {
      final o = _offsetOf(over);
      if (o != null) return o - (over - i) * average;
    }
    return i * average;
  }

  Future<void> _toEnd() async {
    if (!_scroll.hasClients) return;
    mdBrowserTrail('live: to the end');
    for (var step = 0; step < 8; step++) {
      final max = _scroll.position.maxScrollExtent;
      _scroll.jumpTo(max);
      await _frame();
      if (!mounted || !_scroll.hasClients) return;
      if (_scroll.position.maxScrollExtent == max) break;
    }
    _pinned = true;
  }

  Future<void> _restore(MdBrowserReadingPosition at) async {
    final doc = _shown;
    final line = at.line;
    _revealedHeading = at.heading;
    if (doc != null && line != null) {
      final i = doc.blockAt(line);
      if (i >= 0 && await _bringTo(i, delta: at.delta)) {
        mdBrowserTrail('restored line $line +${at.delta}');
        return;
      }
    }
    _jump(at.scrollOffset);
  }

  Future<void> _goToAnchor(String anchor) async {
    final doc = _shown;
    final line = doc?.anchorLine(anchor);
    if (doc == null || line == null) {
      mdBrowserTrail('no anchor #$anchor');
      return;
    }
    await _goToLine(line);
  }

  /// Shows the block of [line] (an anchor's or a section reference's
  /// target): a heading revealed, another block scrolled to.
  Future<void> _goToLine(int line) async {
    final doc = _shown;
    if (doc == null) return;
    mdBrowserTrail('go to line $line');
    if (doc.headings.any((h) => h.line == line)) {
      await _reveal(MdBrowserTarget.heading(line));
      return;
    }
    await _bringTo(doc.blockAt(line), above: _margin);
  }

  double get _margin =>
      _scroll.hasClients ? _scroll.position.viewportDimension * 0.1 : 0;

  Future<bool> _reveal(MdBrowserTarget target) async {
    final doc = _shown;
    final where = doc?.locate(target);
    if (doc == null || where == null) {
      mdBrowserTrail('reveal $target: not in the document');
      return false;
    }
    final (block, mark) = where;
    // The item a little below the top, so the reader sees what leads to it.
    if (!await _bringTo(block, above: _margin)) return false;
    if (!mounted) return false;
    _pinned = _atEnd;
    _revealedHeading = target.kind == MdBrowserItemKind.heading
        ? target.line
        : null;
    _flashTimer?.cancel();
    _setFlash((block, mark), target);
    _flashTimer = Timer(widget.highlightDuration, () {
      if (mounted) _setFlash(null, null);
    });
    mdBrowserTrail('revealed $target in block $block');
    return true;
  }

  void _setFlash((int, int?)? flash, MdBrowserTarget? target) {
    final before = _flash?.$1;
    setState(() {
      _flash = flash;
      _flashTarget = target;
      if (before != null && before < _cache.length) _cache[before] = null;
      if (flash != null) _cache[flash.$1] = null;
    });
    widget.controller.reportRevealed(target);
  }

  bool get _atEnd =>
      !_scroll.hasClients ||
      _scroll.position.pixels >= _scroll.position.maxScrollExtent - 24;

  void _onScroll() {
    if (_scroll.position.userScrollDirection != ScrollDirection.idle) {
      _pinned = _atEnd;
      _revealedHeading = null;
    }
    // After the scroll's layout: the blocks built then are the ones in view.
    _readingTimer ??= Timer(const Duration(milliseconds: 80), () {
      _readingTimer = null;
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reportReading();
      });
      SchedulerBinding.instance.scheduleFrame();
    });
  }

  /// Reports the heading in view and where the reader is. The heading in
  /// view is the one the top block is under (or is); above the first
  /// heading, the first once it is in view; at the end of the document, the
  /// last heading in view (it can never reach the top).
  void _reportReading() {
    final doc = _shown;
    if (doc == null || !_scroll.hasClients || _built.isEmpty) return;
    final p = _scroll.position;
    final top = p.pixels;
    // A block whose top is in the band below the view's top counts as on top
    // (a revealed item sits there: [_margin] below the top).
    final band = top + widget.padding.top + _margin + 8;
    int? at;
    double atOffset = 0;
    final offsets = <int, double>{};
    for (final i in _built) {
      final o = _offsetOf(i);
      if (o == null) continue;
      offsets[i] = o;
      if (o > band) continue;
      if (at == null || i > at) {
        at = i;
        atOffset = o;
      }
    }
    if (at == null) {
      // Above every block built: the document's top, else not laid out yet.
      if (!_built.contains(0)) return;
      at = 0;
    }
    atOffset = offsets[at] ?? atOffset;
    final block = doc.blocks[at];
    MdBrowserHeading? heading;
    bool inView(MdBrowserHeading h) {
      final o = offsets[doc.blockAt(h.line)];
      return o != null && o >= top - 1 && o < top + p.viewportDimension;
    }

    for (final h in doc.headings) {
      if (h.line > block.startLine) {
        if (heading == null && inView(h)) heading = h;
        break;
      }
      heading = h;
    }
    final revealed = _revealedHeading;
    if (revealed != null) {
      for (final h in doc.headings) {
        if (h.line == revealed && inView(h)) heading = h;
      }
    } else if (p.pixels >= p.maxScrollExtent - 1) {
      for (final h in doc.headings.reversed) {
        if (heading != null && h.line <= heading.line) break;
        if (inView(h)) {
          heading = h;
          break;
        }
      }
    }
    widget.controller.reportReading(
      heading,
      MdBrowserReadingPosition(
        line: block.startLine,
        delta: top - atOffset,
        scrollOffset: top,
        heading: heading?.line,
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Building.
  // -------------------------------------------------------------------------

  void _follow(String href) => unawaited(
    widget.controller.follow(href).catchError((Object e, StackTrace s) {
      mdBrowserReport(e, s, 'following $href');
      return MdBrowserLink(
        MdLinkAction.error,
        href,
        problem: MdLinkProblem.unreadable,
        detail: '$e',
      );
    }),
  );

  Widget _block(int i) {
    final cached = _cache[i];
    if (cached != null) return cached;
    final ctx = _ctx!;
    final flash = _flash?.$1 == i ? _flash : null;
    final key = _keys[i];
    return _cache[i] = _BlockWidget(
      key: key,
      index: i,
      block: _shown!.blocks[i],
      ctx: flash == null ? ctx : ctx.flashing(flash.$2),
      flashed: flash != null && flash.$2 == null,
      // A block of an earlier document is disposed after the new one with
      // its index was built: it forgets the index only while it is current.
      onBuilt: (built) {
        if (built) {
          _built.add(i);
        } else if (i < _keys.length && identical(_keys[i], key)) {
          _built.remove(i);
        }
      },
    );
  }

  void _prepare(MdBrowserDocument doc) {
    final team = widget.controller.team;
    final brightness = Theme.of(context).brightness;
    final changed = !identical(doc, _shown);
    final editMode = widget.controller.editMode;
    if (!changed &&
        team == _team &&
        brightness == _brightness &&
        editMode == _editModeShown &&
        widget.controller.teamFilter == _teamFilterShown &&
        widget.controller.searchHighlight == _searchHighlightShown &&
        widget.controller.readOnly == _readOnlyShown) {
      return;
    }
    _teamFilterShown = widget.controller.teamFilter;
    _searchHighlightShown = widget.controller.searchHighlight;
    _readOnlyShown = widget.controller.readOnly;
    if (!editMode && _editor?.inPlace == true) _editor = null;
    _editModeShown = editMode;
    if (changed) {
      _keys = [
        for (var i = 0; i < doc.blocks.length; i++)
          GlobalKey(debugLabel: 'md-block-$i'),
      ];
      _built.clear();
      _revealedHeading = null;
      // Its blocks moved: an editor open in the old text goes.
      _editor = null;
      _flash = null;
      _flashTarget = null;
      widget.debugRenderLog?.entries.clear();
      mdBrowserTrail(
        'document: ${doc.blocks.length} blocks, ${doc.headings.length} '
        'headings, ${doc.annotations.length} annotations',
      );
    }
    _shown = doc;
    _team = team;
    _brightness = brightness;
    _cache = List.filled(doc.blocks.length, null);
    _ctx = MdRenderContext(
      texts: widget.controller.texts,
      style: MdBrowserStyle.of(Theme.of(context).colorScheme),
      references: doc.linkReferences,
      onLink: _follow,
      onSection: (line) => unawaited(_goToLine(line)),
      document: doc,
      imageBuilder: widget.imageBuilder,
      team: team,
      log: widget.debugRenderLog,
      actions: _actions(),
      teamFilter: widget.controller.teamFilter,
      searchHighlight: widget.controller.searchHighlight,
    );
  }

  // -------------------------------------------------------------------------
  // Edits.
  // -------------------------------------------------------------------------

  MdOpenEditor? _editor;
  var _removeArmed = false;

  /// The component's texts.
  MdBrowserTexts get texts => widget.controller.texts;

  /// The actions of the review notation, or null when the browser only reads.
  MdReviewActions? _actions() {
    final c = widget.controller;
    if (!c.canEdit) return null;
    return MdReviewActions(
      texts: c.texts,
      readOnly: c.readOnly,
      editor: _editor,
      onMark: (b, m, at) => unawaited(_onMark(b, m, at)),
      onAnswer: _onAnswer,
      onOption: (line, letter) => unawaited(
        _run(
          c.pickOption(
            MdBrowserTarget(MdBrowserItemKind.question, line),
            letter,
          ),
        ),
      ),
      onProposal: _onProposal,
      onAddComment: (b) => _open(
        MdOpenEditor(
          block: b,
          key: 'add',
          initial: c.commentHead(),
          save: (v) => _saved(c.addComment(_shown!.blocks[b].startLine, v)),
        ),
      ),
      onEditComment: _onEditComment,
      onRemoveComment: (line) => unawaited(
        _run(c.removeComment(MdBrowserTarget(MdBrowserItemKind.comment, line))),
      ),
      onChip: (id, at) => unawaited(_onChip(id, at)),
      onThread: _onThread,
      onCloseEditor: _close,
      editMode: c.editMode,
      onEditBlock: c.editMode ? _onEditBlock : null,
      isEditable: c.blockEditable,
      onKeepOpen: (b, line) => _open(
        MdOpenEditor(
          block: b,
          key: 'open:$line',
          initial: c.questionOpenSummary(line),
          save: (v) => _saved(
            c.keepQuestionOpen(
              MdBrowserTarget(MdBrowserItemKind.question, line),
              v,
            ),
          ),
        ),
      ),
      onConflict: _onConflict,
    );
  }

  /// A conflict's choice: decided with an alternative or the base; the
  /// editor of a rewrite (from the choice's text) or of Keep open.
  void _onConflict(int b, int line, String action, String? letter) {
    final c = widget.controller;
    final target = MdBrowserTarget(MdBrowserItemKind.conflict, line);
    switch (action) {
      case 'decide' when letter != null:
        unawaited(
          _run(c.decideConflict(target, MdConflictChoice.letter(letter))),
        );
      case 'rewrite':
        final conflict = c.conflictAt(target);
        final initial = conflict == null
            ? ''
            : mdbConflictChosenText(
                    conflict,
                    MdConflictChoice.letter(letter ?? 'base'),
                  ) ??
                  '';
        _open(
          MdOpenEditor(
            block: b,
            key: 'rewrite:$line',
            initial: initial,
            save: (v) => v.trim().isEmpty
                ? Future.value(texts.text('team.writeFirstMessage.text'))
                : _saved(
                    c.decideConflict(
                      target,
                      MdConflictChoice.rewrite(v.trim()),
                    ),
                  ),
          ),
        );
      case 'open':
        _open(
          MdOpenEditor(
            block: b,
            key: 'open:$line',
            initial: c.conflictOpenSummary(target),
            save: (v) {
              var text = v.trim();
              if (!RegExp(r'^open:', caseSensitive: false).hasMatch(text)) {
                text = 'open: $text';
              }
              return _saved(
                c.decideConflict(target, MdConflictChoice.open(text)),
              );
            },
          ),
        );
    }
  }

  /// Block [b] edited in place: with track changes on, every typed change
  /// shown as typed and written as a marked change; else made.
  void _onEditBlock(int b) {
    final c = widget.controller;
    if (!c.blockEditable(b)) return;
    final source = _shown!.blocks[b].text;
    if (!c.tracking) {
      _open(
        MdOpenEditor(
          block: b,
          key: 'edit',
          initial: source,
          inPlace: true,
          save: (v) => _saved(c.editBlock(b, source, v)),
        ),
      );
      return;
    }
    final tracked = c.trackedBlock(b);
    final style = _ctx!.style;
    final team = c.team;
    _open(
      MdOpenEditor(
        block: b,
        key: 'edit',
        initial: tracked.display,
        inPlace: true,
        label: texts.text('editing.trackedTextField.label'),
        controller: () => MdTrackedTextController(
          tracked,
          colorOf: (a) =>
              a == null ? style.comment : style.memberColor(a, team),
        ),
        save: (_) => _saved(c.editBlockTracked(b, source, tracked)),
      ),
    );
  }

  /// An action on an inline comment in the margin.
  void _onThread(int block, MdInlineThread t, String action) {
    final c = widget.controller;
    final target = c.threadTarget(block, t);
    if (target == null) return;
    switch (action) {
      case 'answer':
        _open(
          MdOpenEditor(
            block: block,
            key: 'answer-inline:${t.markIndex}',
            initial: '',
            save: (v) => _saved(c.answerInlineComment(target, v)),
          ),
        );
      case 'resolve':
        unawaited(_run(c.resolveInlineComment(target)));
      case 'reopen':
        unawaited(_run(c.reopenInlineComment(target)));
      case 'remove':
        unawaited(_run(c.removeInlineComment(target)));
    }
  }

  // -------------------------------------------------------------------------
  // The selection: comment on a passage.
  // -------------------------------------------------------------------------

  String _selected = '';

  /// The block at the global vertical position [y], or null.
  int? _blockAtGlobal(double y) {
    for (final i in _built) {
      final box = _keys[i].currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (y >= top && y <= top + box.size.height) return i;
    }
    return null;
  }

  static String _flat(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

  /// What block [b] shows as text (white space collapsed).
  String _shownText(int b) {
    final doc = _shown!;
    final block = doc.blocks[b];
    final nodes = MdBrowserDocument.parser(
      doc.linkReferences,
    ).parseLines(block.markdown.split('\n'));
    return _flat(nodes.map(mdPlainText).join(' '));
  }

  /// Opens the editor of a comment on the selection: in the block at [y]
  /// (where the selection starts), else the first block showing it. A
  /// selection crossing into another block is cut to the part in this one,
  /// with a notice.
  void _commentSelection({double? y}) {
    final doc = _shown;
    final selected = _flat(_selected);
    if (doc == null || selected.isEmpty) {
      _notify(texts.text('inline.emptySelectionMessage.text'));
      return;
    }
    // The block at [y], else the one showing the most of the selection (all
    // of it, else its longest start, else its longest end).
    int? block = y == null ? null : _blockAtGlobal(y);
    String? passage = block == null ? null : _passageIn(block, selected);
    if (passage == null) {
      block = null;
      for (final b in _built.toList()..sort()) {
        final p = _passageIn(b, selected);
        if (p != null && (passage == null || p.length > passage.length)) {
          (block, passage) = (b, p);
        }
      }
    }
    if (block == null || passage == null) {
      _notify(texts.text('inline.notFoundMessage.text'));
      return;
    }
    final passageText = passage;
    final shown = _shownText(block);
    final notice = passage == selected
        ? null
        : texts.text('inline.cutMessage.text');
    final count = RegExp(RegExp.escape(passageText)).allMatches(shown).length;
    final c = widget.controller;
    final line = doc.blocks[block].startLine;
    mdBrowserTrail('comment on "$passageText" in block $block');
    _open(
      MdOpenEditor(
        block: block,
        key: 'inline',
        initial: '',
        notice: notice,
        save: (v) => _saved(
          c.addInlineComment(line, passageText, v, renderedCount: count),
        ),
      ),
    );
  }

  /// The part of [selected] block [b] shows: all of it, else its longest
  /// start, else its longest end — cut between words, or where the block's
  /// text ends (the selection's text joins blocks without a space).
  String? _passageIn(int b, String selected) {
    final shown = _shownText(b);
    if (shown.contains(selected)) return selected;
    for (var n = selected.length - 1; n > 0; n--) {
      final head = selected.substring(0, n).trimRight();
      if (head.isNotEmpty &&
          (selected[n] == ' ' || shown.endsWith(head)) &&
          shown.contains(head)) {
        return head;
      }
      final tail = selected.substring(selected.length - n).trimLeft();
      if (tail.isNotEmpty &&
          (selected[selected.length - n - 1] == ' ' ||
              shown.startsWith(tail)) &&
          shown.contains(tail)) {
        return tail;
      }
    }
    return null;
  }

  void _notify(String message) {
    if (mounted) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// The selection's context menu: the platform's items, and Comment.
  Widget _contextMenu(BuildContext context, SelectableRegionState region) {
    final actions = _ctx?.actions;
    final items = [...region.contextMenuButtonItems];
    // Read once: the region forgets the click's position after the first
    // read, and later reads anchor above (and below) the selection.
    final anchors = region.contextMenuAnchors;
    final y = anchors.primaryAnchor.dy;
    if (actions != null) {
      final comment = actions.grade('inline.commentMenuItem', typed: true);
      if (comment.isInteractive && _flat(_selected).isNotEmpty) {
        items.add(
          ContextMenuButtonItem(
            label: texts.text('inline.commentMenuItem.label'),
            onPressed: () {
              ContextMenuController.removeAny();
              _commentSelection(y: y);
            },
          ),
        );
      }
      final after = actions.grade('inline.commentAfterMenuItem', typed: true);
      final below = anchors.secondaryAnchor?.dy;
      final block =
          _blockAtGlobal(y) ?? (below == null ? null : _blockAtGlobal(below));
      if (after.isInteractive && block != null) {
        items.add(
          ContextMenuButtonItem(
            label: texts.text('inline.commentAfterMenuItem.label'),
            onPressed: () {
              ContextMenuController.removeAny();
              actions.onAddComment(block);
            },
          ),
        );
      }
    }
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: anchors,
      buttonItems: items,
    );
  }

  /// What to tell the reader about [o], or null.
  String? _message(MdEditOutcome o) => switch (o.problem) {
    null || MdEditProblem.unchanged => null,
    MdEditProblem.fileChanged => texts.text('review.fileChangedMessage.text'),
    MdEditProblem.readOnly ||
    MdEditProblem.notEditable => texts.text('review.readOnlyMessage.text'),
    MdEditProblem.notFound => texts.text('review.notFoundMessage.text'),
    MdEditProblem.releaseChange => texts.text(
      'review.releaseChangeMessage.text',
    ),
    MdEditProblem.refusedByRuntime => texts.text(
      'review.refusedMessage.text',
      params: {'reason': o.detail ?? ''},
    ),
    MdEditProblem.passageRefused => _passageMessage(o.detail),
    MdEditProblem.mixedEdit => texts.text('review.mixedEditMessage.text'),
  };

  String _passageMessage(String? refusal) => switch (refusal) {
    'emptySelection' => texts.text('inline.emptySelectionMessage.text'),
    'emptyComment' => texts.text('inline.emptyCommentMessage.text'),
    'delimiter' => texts.text('inline.delimiterMessage.text'),
    'blankLine' => texts.text('inline.blankLineMessage.text'),
    'insideMark' => texts.text('inline.insideMarkMessage.text'),
    'inCode' => texts.text('inline.inCodeMessage.text'),
    _ => texts.text('inline.notFoundMessage.text'),
  };

  Future<void> _run(Future<MdEditOutcome> edit) async {
    final message = _message(await edit);
    if (message != null && mounted) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// Save of an editor: closes it once written (or nothing changed),
  /// answers the reason otherwise.
  Future<String?> _saved(Future<MdEditOutcome> edit) async {
    final outcome = await edit;
    if (!mounted) return null;
    if (outcome.ok || outcome.problem == MdEditProblem.unchanged) {
      _close();
      return null;
    }
    final message = _message(outcome);
    // Refused because the file changed: it is shown again, and the editor
    // goes with the old text; the reason is shown on its own.
    if (outcome.problem == MdEditProblem.fileChanged) {
      if (message != null) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(message)));
      }
      _close();
      return null;
    }
    return message;
  }

  void _open(MdOpenEditor editor) {
    mdBrowserTrail('editor ${editor.key} in block ${editor.block}');
    setState(() {
      _editor = editor;
      _removeArmed = false;
      _refreshActions();
    });
  }

  void _close() {
    if (_editor == null) return;
    setState(() {
      _editor = null;
      _refreshActions();
    });
  }

  void _refreshActions() {
    final doc = _shown;
    if (doc == null) return;
    _ctx = _ctx?.withActions(_actions());
    _cache = List.filled(doc.blocks.length, null);
  }

  void _onAnswer(int block, int line) {
    final c = widget.controller;
    final question = MdBrowserTarget(MdBrowserItemKind.question, line);
    // After a team review: the option most members chose (SOM §11.9.8),
    // else the recommended one.
    final initial = c.teamAnswerInitial(
      line,
      recommended: _shown!.annotations
          .where(
            (a) =>
                a.line == line && a.kind == SpecReviewAnnotationKind.question,
          )
          .firstOrNull
          ?.recommended,
    );
    _open(
      MdOpenEditor(
        block: block,
        key: 'answer:$line',
        initial: initial,
        save: (v) => _saved(c.answer(question, v)),
      ),
    );
  }

  void _onProposal(int block, int line, String action) {
    final c = widget.controller;
    final question = MdBrowserTarget(MdBrowserItemKind.question, line);
    if (action != 'edit') {
      unawaited(_run(c.settleProposal(question, accept: action == 'accept')));
      return;
    }
    _open(
      MdOpenEditor(
        block: block,
        key: 'proposal:$line',
        initial: c.proposalOf(line) ?? '',
        save: (v) =>
            _saved(c.settleProposal(question, accept: true, edited: v)),
      ),
    );
  }

  void _onEditComment(int block, int line) {
    final c = widget.controller;
    final comment = MdBrowserTarget(MdBrowserItemKind.comment, line);
    _open(
      MdOpenEditor(
        block: block,
        key: 'comment:$line',
        initial: c.commentText(comment) ?? '',
        save: (v) async {
          // An empty comment is removed after a second Save, as in the page.
          if (mdbWriteComment(v, c.nextCommentId()).isEmpty && !_removeArmed) {
            _removeArmed = true;
            return texts.text('review.removeAgainMessage.text');
          }
          return _saved(c.editComment(comment, v));
        },
      ),
    );
  }

  Future<void> _onMark(int block, int mark, Offset at) async {
    final doc = _shown;
    if (doc == null || mark >= doc.blocks[block].marks.length) return;
    final c = widget.controller;
    final target = doc.blocks[block].marks[mark];
    final marks = MdBrowserTarget.forAnnotations(doc.annotations);
    final k = marks.indexOf(target);
    if (k < 0) return;
    final a = doc.annotations[k];
    if (a.releaseChange) {
      await _run(
        Future.value(const MdEditOutcome.notMade(MdEditProblem.releaseChange)),
      );
      return;
    }
    final kind = a.markKind;
    final change =
        kind == SpecMarkKind.insertion ||
        kind == SpecMarkKind.deletion ||
        kind == SpecMarkKind.substitution;
    final comment = a.comment ?? '';
    PopupMenuEntry<String>? menuItem(
      String id,
      String value,
      String label, {
      bool typed = false,
    }) {
      final g = c.texts.auth(id);
      if (!g.isVisible) return null;
      return PopupMenuItem(
        key: ValueKey('md-mark-menu-$value'),
        value: value,
        enabled: g.isInteractive && !(typed && c.readOnly),
        child: Text(label),
      );
    }

    final items = [
      if (change) ...[
        menuItem(
          'marks.acceptMenuItem',
          'accept',
          texts.text('marks.acceptMenuItem.label'),
        ),
        menuItem(
          'marks.rejectMenuItem',
          'reject',
          texts.text('marks.rejectMenuItem.label'),
        ),
        menuItem(
          'marks.commentMenuItem',
          'comment',
          texts.text('marks.commentMenuItem.label'),
          typed: true,
        ),
      ] else
        menuItem(
          'marks.removeMenuItem',
          'remove',
          texts.text('marks.removeMenuItem.label'),
        ),
      if (!change && comment.isNotEmpty)
        menuItem(
          'marks.editCommentMenuItem',
          'edit',
          texts.text('marks.editCommentMenuItem.label'),
          typed: true,
        ),
    ].whereType<PopupMenuEntry<String>>().toList();
    if (items.isEmpty) return;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: items,
    );
    switch (choice) {
      case 'accept':
        await _run(c.decideMark(target, MdMarkAction.accept));
      case 'reject':
        await _run(c.decideMark(target, MdMarkAction.reject));
      case 'remove':
        await _run(c.decideMark(target, MdMarkAction.remove));
      case 'comment':
        _open(
          MdOpenEditor(
            block: block,
            key: 'mark:$mark',
            initial: '',
            save: (v) => _saved(c.commentOnMark(target, v)),
          ),
        );
      case 'edit':
        _open(
          MdOpenEditor(
            block: block,
            key: 'mark:$mark',
            // A change comment shows its text, not the change it quotes.
            initial: comment.replaceFirst(RegExp(r'^\[[^\]]*\]\s*'), ''),
            save: (v) => _saved(c.editMarkComment(target, v)),
          ),
        );
    }
  }

  Future<void> _onChip(String id, Offset at) async {
    final c = widget.controller;
    final count = c.changeCount(author: id);
    if (count == 0) return;
    final name = c.team?.member(id)?.displayName ?? id;
    PopupMenuEntry<String>? menuItem(String id, String value, String label) {
      final g = c.texts.auth(id);
      if (!g.isVisible) return null;
      return PopupMenuItem(
        key: ValueKey('md-chip-menu-$value'),
        value: value,
        enabled: g.isInteractive,
        child: Text(label),
      );
    }

    final items = [
      menuItem(
        'review.acceptAuthorMenuItem',
        'accept',
        texts.text(
          'review.acceptAuthorMenuItem.label',
          params: {'name': name, 'count': count},
        ),
      ),
      menuItem(
        'review.rejectAuthorMenuItem',
        'reject',
        texts.text(
          'review.rejectAuthorMenuItem.label',
          params: {'name': name, 'count': count},
        ),
      ),
    ].whereType<PopupMenuEntry<String>>().toList();
    if (items.isEmpty) return;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: items,
    );
    if (choice == null) return;
    await _run(c.decideAllChanges(accept: choice == 'accept', author: id));
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.controller.document;
    _prepare(doc);
    final Widget list = widget.debugRenderLog != null
        // The record is the whole document's: every block built, in order.
        ? SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (var i = 0; i < doc.blocks.length; i++) _block(i)],
            ),
          )
        : SliverList.builder(
            itemCount: doc.blocks.length,
            itemBuilder: (context, i) => _block(i),
          );
    Widget view = CustomScrollView(
      key: const ValueKey('md-browser-scroll'),
      controller: _scroll,
      slivers: [SliverPadding(padding: widget.padding, sliver: list)],
    );
    if (widget.selectable) {
      view = SelectionArea(
        onSelectionChanged: (content) => _selected = content?.plainText ?? '',
        contextMenuBuilder: _contextMenu,
        child: view,
      );
    }
    // Comment on the selection from the keyboard: Ctrl+Alt+M (Cmd+Alt+M),
    // as office applications add a comment.
    if (widget.controller.canEdit) {
      view = CallbackShortcuts(
        bindings: {
          const SingleActivator(
            LogicalKeyboardKey.keyM,
            control: true,
            alt: true,
          ): _commentSelection,
          const SingleActivator(LogicalKeyboardKey.keyM, meta: true, alt: true):
              _commentSelection,
        },
        child: view,
      );
    }
    return Scrollbar(controller: _scroll, child: view);
  }
}

/// The narrowest view the inline comments stand beside the text in; in a
/// narrower one they stand below their paragraph.
const kMdMarginMinWidth = 640.0;

/// The width of the margin of inline comments.
const kMdMarginWidth = 240.0;

/// One block, built once per document (and again when it is highlighted).
class _BlockWidget extends StatefulWidget {
  const _BlockWidget({
    super.key,
    required this.index,
    required this.block,
    required this.ctx,
    required this.flashed,
    required this.onBuilt,
  });

  final int index;
  final MdBrowserBlock block;
  final MdRenderContext ctx;
  final bool flashed;
  final void Function(bool built) onBuilt;

  @override
  State<_BlockWidget> createState() => _BlockWidgetState();
}

class _BlockWidgetState extends State<_BlockWidget> {
  MdBlockRenderer? _renderer;
  var _hover = false;

  @override
  void initState() {
    super.initState();
    widget.onBuilt(true);
  }

  @override
  void dispose() {
    widget.onBuilt(false);
    _renderer?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _renderer?.dispose();
    final r = _renderer = MdBlockRenderer(
      context,
      widget.ctx,
      blockIndex: widget.index,
    );
    Widget child;
    try {
      child = mdReviewOrMarkdown(r, widget.block);
    } catch (e, s) {
      mdBrowserReport(
        e,
        s,
        'rendering lines ${widget.block.startLine + 1}-'
        '${widget.block.endLine + 1}',
      );
      child = Text(widget.block.text);
    }
    child = _withMargin(child);
    final actions = widget.ctx.actions;
    if (actions != null) child = _withActions(actions, child);
    return RepaintBoundary(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: widget.flashed ? widget.ctx.style.flash : null,
          borderRadius: BorderRadius.circular(4),
        ),
        child: child,
      ),
    );
  }

  /// [child] with its inline comments in the margin beside it (below it in
  /// a narrow view).
  Widget _withMargin(Widget child) {
    final block = widget.block;
    if (block.kind != MdBlockKind.markdown || !block.text.contains('{')) {
      return child;
    }
    final threads = mdInlineThreads(block.text);
    if (threads.isEmpty) return child;
    final cards = [
      for (var k = 0; k < threads.length; k++)
        MdInlineCommentCard(
          thread: threads[k],
          number: k + 1,
          block: widget.index,
          ctx: widget.ctx,
        ),
    ];
    return LayoutBuilder(
      builder: (context, size) => size.maxWidth >= kMdMarginMinWidth
          ? Row(
              key: const ValueKey('md-inline-margin'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: child),
                const SizedBox(width: 12),
                SizedBox(
                  width: kMdMarginWidth,
                  child: Column(children: cards),
                ),
              ],
            )
          : Column(
              key: const ValueKey('md-inline-below'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [child, ...cards],
            ),
    );
  }

  /// [child] with its add-comment button (on hover) and the editor open in
  /// it.
  Widget _withActions(MdReviewActions actions, Widget child) {
    final editor = actions.editor;
    final add = actions.grade('review.addCommentIconButton', typed: true);
    Widget out = child;
    if (add.isVisible) {
      out = MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Stack(
          children: [
            out,
            if (_hover)
              Positioned(
                top: 0,
                right: 0,
                child: actions.iconButton(
                  'review.addCommentIconButton',
                  actions.texts.text('review.addCommentIconButton.tooltip'),
                  Icons.add_comment_outlined,
                  () => actions.onAddComment(widget.index),
                  typed: true,
                ),
              ),
          ],
        ),
      );
    }
    final edit = actions.onEditBlock;
    if (edit != null &&
        (actions.isEditable?.call(widget.index) ?? false) &&
        actions.grade('editing.editBlockIconButton').isVisible) {
      out = Stack(
        children: [
          out,
          Positioned(
            top: 0,
            right: _hover ? 36 : 0,
            child: actions.iconButton(
              'editing.editBlockIconButton',
              actions.texts.text('editing.editBlockIconButton.tooltip'),
              Icons.edit_outlined,
              () => edit(widget.index),
              typed: true,
            ),
          ),
        ],
      );
    }
    if (editor == null || editor.block != widget.index) return out;
    final field = MdInlineEditor(
      key: ValueKey('md-editor-${editor.key}'),
      editor: editor,
      texts: actions.texts,
      onClose: actions.onCloseEditor,
    );
    if (editor.inPlace) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [out, field],
    );
  }
}
