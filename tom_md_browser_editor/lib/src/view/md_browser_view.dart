// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../md_browser_controller.dart';
import '../md_browser_trail.dart';
import '../model/md_browser_document.dart';
import '../model/md_browser_target.dart';
import '../navigation/md_browser_links.dart';
import 'md_block_renderer.dart';
import 'md_browser_style.dart';
import 'md_review_blocks.dart';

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
    return _cache[i] = _BlockWidget(
      key: _keys[i],
      block: _shown!.blocks[i],
      ctx: flash == null ? ctx : ctx.flashing(flash.$2),
      flashed: flash != null && flash.$2 == null,
      onBuilt: (built) => built ? _built.add(i) : _built.remove(i),
    );
  }

  void _prepare(MdBrowserDocument doc) {
    final team = widget.controller.team;
    final brightness = Theme.of(context).brightness;
    final changed = !identical(doc, _shown);
    if (!changed && team == _team && brightness == _brightness) return;
    if (changed) {
      _keys = [
        for (var i = 0; i < doc.blocks.length; i++)
          GlobalKey(debugLabel: 'md-block-$i'),
      ];
      _built.clear();
      _revealedHeading = null;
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
    );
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
    if (widget.selectable) view = SelectionArea(child: view);
    return Scrollbar(controller: _scroll, child: view);
  }
}

/// One block, built once per document (and again when it is highlighted).
class _BlockWidget extends StatefulWidget {
  const _BlockWidget({
    super.key,
    required this.block,
    required this.ctx,
    required this.flashed,
    required this.onBuilt,
  });

  final MdBrowserBlock block;
  final MdRenderContext ctx;
  final bool flashed;
  final void Function(bool built) onBuilt;

  @override
  State<_BlockWidget> createState() => _BlockWidgetState();
}

class _BlockWidgetState extends State<_BlockWidget> {
  MdBlockRenderer? _renderer;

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
    final r = _renderer = MdBlockRenderer(context, widget.ctx);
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
}
