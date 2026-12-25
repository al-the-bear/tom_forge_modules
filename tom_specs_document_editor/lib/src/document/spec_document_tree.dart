import 'dart:async';

import 'package:flutter/foundation.dart' show FlutterExceptionHandler;
import 'package:material_ui/material_ui.dart';
import 'package:tom_dart_analysis/tom_dart_analysis.dart';
import 'package:tom_dart_editor/tom_dart_editor.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart'
    show
        MdBrowserLoader,
        MdBrowserReviewTeam,
        MdBrowserStyle,
        MdSearchHighlight,
        MdTrackKind,
        MdTrackedText,
        MdTrackedTextController,
        mdInlineToken;
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show ForgeEditorOwnsUndo;

import '../structure/review_controls.dart';
import '../structure/review_store.dart';
import '../structure/spec_model.dart';
import 'markdown_io_dialog.dart';
import 'root_navigator.dart';
import 'spec_document_controller.dart';
import 'spec_diagnostics.dart';
import 'spec_markdown.dart';
import 'spec_notation_view.dart';
import 'spec_document_collapse.dart';
import '../review/spec_editor_session.dart';
import '../review/spec_markdown_window.dart';
import '../review/spec_reading_view.dart';
import '../review/spec_review_items.dart';
import '../review/spec_search_bar.dart';
import '../specs_document_editor_texts.dart';
import '../specs_document_editor_trail.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;

/// The model-driven document editor (`tom_specs_editor_specification.md` §13).
///
/// Walks the [SpecModel] class graph for the active root and renders each
/// `SpecField` by kind, backed by the shared [SpecDocumentController] so the
/// human UI and the agent tools (`tom_specs_editor_specification.md` §8) edit
/// one document. The body is a compact, variable-height tree
/// (`tom_specs_editor_specification.md` §13.1): empty nodes/subtrees collapse
/// to a single clickable chip that inline-expands the editor in place;
/// non-empty nodes render expanded; lists carry add/remove.
///
/// The active root is driven by the `tom_specs_editor_specification.md` §14
/// root navigator through the shared [SpecDocumentController] (step 20): the
/// editor projects the *same* document through whichever root is selected (the
/// Solution Blueprint master by default), so switching roots re-renders
/// consistently without copying data. An optional fixed [rootType] override
/// pins a single projection (used by focused tests).
///
/// A host shows it as it likes: `tom_specs_editor` wraps it in a `ForgeEditor`
/// (`SpecDocumentEditor`), Webwork in its own document area
/// (`tom_specs_editor_specification.md` §4.5). It holds the Markdown
/// import/export bar and the strict-validation toggle above the tree.
class SpecDocumentPane extends StatefulWidget {
  /// The pane of [controller], rendering [rootType] (null: the root the
  /// controller's navigator selects); over [session] when the host keeps one
  /// (its reviewer, memories and link handlers), else over its own.
  const SpecDocumentPane({
    super.key,
    required this.controller,
    this.rootType,
    this.readOnlyTooltip,
    this.session,
    this.markdownLoader,
    this.documentFolder,
    this.readableBase,
  });

  /// The shared document controller (also driven by a host's agent tools).
  final SpecDocumentController controller;

  /// The root type/section id to render; null selects the model's first root.
  final String? rootType;

  /// The tooltip of a changing control while the document is read-only
  /// ([SpecDocumentController.readOnly]): the host's wording (Forge passes its
  /// not-permitted tooltip).
  final String? readOnlyTooltip;

  /// The editor session (mode, reading view, review, search), or null for
  /// one of the pane's own.
  final SpecEditorSession? session;

  /// Reads an external Markdown document a link of the specification names:
  /// with it, the pane's own session opens such a link in the MD Browser
  /// component in a window of its own ([showSpecMarkdownWindow]).
  final MdBrowserLoader? markdownLoader;

  /// The folder of the document's file, for the pane's own session.
  final String? documentFolder;

  /// Reads the document at a stripped rendition's commit, for the import
  /// dialog's three-way merge back (`tom_specs_editor_specification.md`
  /// §15.2); null: a document changed since the export is not merged here.
  final SpecReadableBaseLoader? readableBase;

  @override
  State<SpecDocumentPane> createState() => _SpecDocumentPaneState();
}

class _SpecDocumentPaneState extends State<SpecDocumentPane> {
  SpecEditorSession? _own;
  var _searching = false;

  SpecEditorSession get _session =>
      widget.session ??
      (_own ??= SpecEditorSession(
        controller: widget.controller,
        documentFolder: widget.documentFolder,
        onExternalMarkdown: widget.markdownLoader == null
            ? null
            : (path, anchor) {
                if (!mounted) return;
                unawaited(
                  showSpecMarkdownWindow(
                    context,
                    path: path,
                    anchor: anchor,
                    loader: widget.markdownLoader!,
                  ),
                );
              },
      ));

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  String? get _rootSeg {
    final c = widget.controller;
    if (!c.isModelLoaded || c.model.roots.isEmpty) return null;
    final selector = c.activeRootType ?? widget.rootType;
    for (final r in c.model.roots) {
      if (r.type == selector || r.sectionId == selector) {
        return r.sectionId ?? r.type;
      }
    }
    final first = c.model.roots.first;
    return first.sectionId ?? first.type;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _session,
    builder: (context, _) {
      final session = _session;
      final review = session.mode == SpecEditorMode.review;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ModeBar(
            session: session,
            rootSeg: _rootSeg,
            searching: _searching,
            onSearch: () => setState(() {
              _searching = !_searching;
              // A closed search highlights nothing any more.
              if (!_searching) widget.controller.searchHit.value = null;
            }),
          ),
          if (_searching) SpecSearchBar(session: session),
          if (!review)
            _MarkdownIoBar(
              controller: widget.controller,
              readOnlyTooltip: widget.readOnlyTooltip,
              readableBase: widget.readableBase,
            ),
          Expanded(
            child: review
                ? SpecReadingView(reading: session.reading)
                : SpecDocumentTreeView(
                    controller: widget.controller,
                    rootType: widget.rootType,
                    readOnlyTooltip: widget.readOnlyTooltip,
                    session: session,
                  ),
          ),
        ],
      );
    },
  );
}

/// The pane's bar: the mode, search, collapsing (authoring) and the review
/// items' *previous* / *next* (§23.1, §23.2, §23.4).
class _ModeBar extends StatelessWidget {
  const _ModeBar({
    required this.session,
    required this.rootSeg,
    required this.searching,
    required this.onSearch,
  });

  final SpecEditorSession session;
  final String? rootSeg;
  final bool searching;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = session.controller;
    final texts = controller.texts;
    final root = rootSeg;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, controller.review, session]),
      builder: (context, _) {
        final open = session.items.items.length;
        final track = texts.auth('modes.trackChangesChip');
        final collapse = texts.auth('modes.collapseSelect');
        final search = texts.auth('modes.searchIconButton');
        final previous = texts.auth('modes.previousItemIconButton');
        final next = texts.auth('modes.nextItemIconButton');
        final collapseAll = texts.auth('modes.collapseAllMenuItem');
        final collapseTo = texts.auth('modes.collapseToLevelMenuItem');
        final expandAll = texts.auth('modes.expandAllMenuItem');
        return Material(
          color: theme.colorScheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<SpecEditorMode>(
                  key: const ValueKey('editor-mode'),
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                  segments: [
                    ButtonSegment(
                      value: SpecEditorMode.authoring,
                      label: Text(texts.text('modes.authoringOption.label')),
                      icon: const Icon(Icons.edit_note, size: 16),
                    ),
                    ButtonSegment(
                      value: SpecEditorMode.review,
                      label: Text(texts.text('modes.reviewOption.label')),
                      icon: const Icon(Icons.rate_review_outlined, size: 16),
                    ),
                  ],
                  selected: {session.mode},
                  onSelectionChanged: (m) => session.mode = m.first,
                ),
                // The per-document track-changes switch (DE4): in authoring
                // here; in review the reading view's own button is it.
                if (session.mode == SpecEditorMode.authoring && track.isVisible)
                  FilterChip(
                    key: const ValueKey('editor-track-changes'),
                    label: Text(texts.text('modes.trackChangesChip.label')),
                    tooltip: texts.text('modes.trackChangesChip.tooltip'),
                    selected: session.trackChanges,
                    visualDensity: VisualDensity.compact,
                    onSelected: track.isInteractive
                        ? (on) => session.trackChanges = on
                        : null,
                  ),
                if (search.isVisible)
                  IconButton(
                    key: const ValueKey('editor-search'),
                    tooltip: texts.text('modes.searchIconButton.tooltip'),
                    isSelected: searching,
                    icon: const Icon(Icons.search),
                    onPressed: search.isInteractive ? onSearch : null,
                  ),
                if (session.mode == SpecEditorMode.authoring &&
                    root != null &&
                    collapse.isVisible)
                  PopupMenuButton<int?>(
                    key: const ValueKey('editor-collapse'),
                    tooltip: texts.text('modes.collapseSelect.tooltip'),
                    enabled: collapse.isInteractive,
                    icon: const Icon(Icons.unfold_less),
                    onSelected: (level) => level == -1
                        ? controller.expandAll(root)
                        : controller.collapseToLevel(root, level),
                    itemBuilder: (context) => [
                      if (collapseAll.isVisible)
                        PopupMenuItem(
                          key: const ValueKey('collapse-all'),
                          value: 0,
                          enabled: collapseAll.isInteractive,
                          child: Text(
                            texts.text('modes.collapseAllMenuItem.label'),
                          ),
                        ),
                      if (collapseTo.isVisible)
                        for (final n in const [1, 2, 3, 4])
                          PopupMenuItem(
                            key: ValueKey('collapse-level-$n'),
                            value: n,
                            enabled: collapseTo.isInteractive,
                            child: Text(
                              texts.text(
                                'modes.collapseToLevelMenuItem.label',
                                params: {'level': n},
                              ),
                            ),
                          ),
                      if (expandAll.isVisible)
                        PopupMenuItem(
                          key: const ValueKey('expand-all'),
                          value: -1,
                          enabled: expandAll.isInteractive,
                          child: Text(
                            texts.text('modes.expandAllMenuItem.label'),
                          ),
                        ),
                    ],
                  ),
                if (previous.isVisible)
                  IconButton(
                    key: const ValueKey('review-previous'),
                    tooltip: texts.text('modes.previousItemIconButton.tooltip'),
                    icon: const Icon(Icons.keyboard_arrow_up),
                    onPressed: open == 0 || !previous.isInteractive
                        ? null
                        : () => unawaited(session.previousItem()),
                  ),
                Text(
                  texts.texts.count('modes.openItemsMessage', open),
                  key: const ValueKey('review-open-count'),
                  style: theme.textTheme.bodySmall,
                ),
                if (next.isVisible)
                  IconButton(
                    key: const ValueKey('review-next'),
                    tooltip: texts.text('modes.nextItemIconButton.tooltip'),
                    icon: const Icon(Icons.keyboard_arrow_down),
                    onPressed: open == 0 || !next.isInteractive
                        ? null
                        : () => unawaited(session.nextItem()),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The `tom_specs_editor_specification.md` §15.2 markdown import/export action
/// bar above the document tree. Export only reads the document; import is
/// disabled while the document is read-only.
class _MarkdownIoBar extends StatelessWidget {
  const _MarkdownIoBar({
    required this.controller,
    this.readOnlyTooltip,
    this.readableBase,
  });

  final SpecDocumentController controller;
  final String? readOnlyTooltip;
  final SpecReadableBaseLoader? readableBase;

  Future<void> _export(BuildContext context) async {
    await controller.ensureLoaded();
    if (!context.mounted) return;
    await showMarkdownExportDialog(context, controller);
  }

  Future<void> _import(BuildContext context) async {
    await controller.ensureLoaded();
    if (!context.mounted) return;
    await showMarkdownImportDialog(
      context,
      controller,
      readableBase: readableBase,
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = controller.texts;
    final export = texts.auth('markdownTools.exportButton');
    final import = texts.auth('markdownTools.importButton');
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        // Wraps rather than overflowing: the document editor is one of three
        // middle groups in DocSpecs, a third of the window wide, and the
        // toggle moves under the buttons when they do not all fit.
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (export.isVisible) ...[
                  TextButton.icon(
                    onPressed: export.isInteractive
                        ? () => _export(context)
                        : null,
                    icon: const Icon(Icons.upload_file_outlined, size: 16),
                    label: Text(texts.text('markdownTools.exportButton.label')),
                  ),
                  const SizedBox(width: 4),
                ],
                if (import.isVisible)
                  ValueListenableBuilder<bool>(
                    valueListenable: controller.readOnly,
                    builder: (context, readOnly, _) {
                      final button = TextButton.icon(
                        key: const ValueKey('spec-import-md'),
                        onPressed: readOnly || !import.isInteractive
                            ? null
                            : () => _import(context),
                        icon: const Icon(Icons.download_outlined, size: 16),
                        label: Text(
                          texts.text('markdownTools.importButton.label'),
                        ),
                      );
                      return readOnly
                          ? Tooltip(
                              message:
                                  readOnlyTooltip ??
                                  texts.text(
                                    'common.notPermittedTooltip.tooltip',
                                  ),
                              child: button,
                            )
                          : button;
                    },
                  ),
              ],
            ),
            _ShowAllMarkedToggle(controller: controller),
            _StrictValidationToggle(controller: controller),
          ],
        ),
      ),
    );
  }
}

/// The csmc9 strict-mode document-validation toggle for the top bar. When on, it
/// shows the live count of [SpecValidationError]s the runtime validator reports
/// for the whole document; toggling it flips [SpecDocumentController.strictValidation]
/// so the tree renders (or hides) the per-section diagnostics overlay. It
/// rebuilds on every controller change so the error count stays live as the
/// user edits.
class _StrictValidationToggle extends StatelessWidget {
  const _StrictValidationToggle({required this.controller});

  final SpecDocumentController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final texts = controller.texts;
    final grade = texts.auth('markdownTools.strictSwitch');
    if (!grade.isVisible) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: Listenable.merge([controller, controller.strictValidation]),
      builder: (context, _) {
        final on = controller.strictValidation.value;
        final errorCount = on
            ? controller.validate().length +
                  controller.notationFindings().length
            : 0;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (on) ...[
              Icon(
                errorCount == 0
                    ? Icons.check_circle_outline
                    : Icons.error_outline,
                size: 16,
                color: errorCount == 0
                    ? theme.colorScheme.primary
                    : theme.colorScheme.error,
              ),
              const SizedBox(width: 4),
              Text(
                errorCount == 0
                    ? texts.text('markdownTools.validMessage.text')
                    : texts.texts.count(
                        'markdownTools.issuesMessage',
                        errorCount,
                      ),
                style: TextStyle(
                  fontSize: 12,
                  color: errorCount == 0
                      ? theme.colorScheme.primary
                      : theme.colorScheme.error,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              texts.text('markdownTools.strictSwitch.label'),
              style: const TextStyle(fontSize: 12),
            ),
            Transform.scale(
              scale: 0.8,
              child: Switch(
                key: const ValueKey('spec-strict-validation'),
                value: on,
                onChanged: grade.isInteractive
                    ? controller.setStrictValidation
                    : null,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The *show all marked text* switch for the top bar
/// (`tom_specs_editor_specification.md` §13): on, every kind of the reading
/// notation is shown in its fullest mode in the values' read views; off, each
/// kind in the mode the reader chose. It flips the controller's
/// `readingModes`, which the host keeps in its preferences.
class _ShowAllMarkedToggle extends StatelessWidget {
  const _ShowAllMarkedToggle({required this.controller});

  final SpecDocumentController controller;

  @override
  Widget build(BuildContext context) {
    final texts = controller.texts;
    final grade = texts.auth('markdownTools.showAllSwitch');
    if (!grade.isVisible) return const SizedBox.shrink();
    return ValueListenableBuilder<NotationReadingModes>(
      valueListenable: controller.readingModes,
      builder: (context, modes, _) => Tooltip(
        message: texts.text('markdownTools.showAllSwitch.subtitle'),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              texts.text('markdownTools.showAllSwitch.label'),
              style: const TextStyle(fontSize: 12),
            ),
            Transform.scale(
              scale: 0.8,
              child: Switch(
                key: const ValueKey('spec-show-all-marked'),
                value: modes.showAll,
                onChanged: grade.isInteractive
                    ? controller.setReadingShowAll
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Loads the model then renders the compact document tree for the active root.
class SpecDocumentTreeView extends StatelessWidget {
  const SpecDocumentTreeView({
    super.key,
    required this.controller,
    this.rootType,
    this.readOnlyTooltip,
    this.session,
  });

  final SpecDocumentController controller;
  final String? rootType;

  /// The tooltip of a changing control while the document is read-only; null:
  /// the editor's own (`common.notPermittedTooltip`).
  final String? readOnlyTooltip;

  /// The editor session (its track-changes switch and reviewer), or null.
  final SpecEditorSession? session;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SpecModel>(
      future: controller.ensureLoaded(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                controller.texts.text(
                  'tree.modelFailedMessage.text',
                  params: {'error': snapshot.error},
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          );
        }
        final model = snapshot.data;
        if (model == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return SpecDocumentTree(
          controller: controller,
          model: model,
          rootType: rootType,
          readOnlyTooltip: readOnlyTooltip,
          session: session,
        );
      },
    );
  }
}

/// The compact, value-backed document tree (`tom_specs_editor_specification.md`
/// §13.1).
class SpecDocumentTree extends StatefulWidget {
  const SpecDocumentTree({
    super.key,
    required this.controller,
    required this.model,
    this.rootType,
    this.readOnlyTooltip,
    this.session,
  });

  final SpecDocumentController controller;
  final SpecModel model;
  final String? rootType;

  /// The tooltip of a changing control while the document is read-only.
  final String? readOnlyTooltip;

  /// The editor session, or null. While its track-changes switch is on, a
  /// value typed in the tree is written as a tracked change of its reviewer
  /// (§23.1, DE4).
  final SpecEditorSession? session;

  @override
  State<SpecDocumentTree> createState() => _SpecDocumentTreeState();
}

class _SpecDocumentTreeState extends State<SpecDocumentTree> {
  // Debug mode (`debug_mode.md`): the heartbeat and the FlutterError intercept
  // while kSpecsDocumentEditorDebug is on.
  Timer? _heartbeat;
  FlutterExceptionHandler? _previousOnError;

  @override
  void initState() {
    super.initState();
    _controller.revealRequests.addListener(_onReveal);
    specsDocumentEditorTrail('tree mounted (root ${widget.rootType})');
    if (kSpecsDocumentEditorDebug) {
      _previousOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        specsDocumentEditorTrail(
          'FlutterError: ${details.exceptionAsString()}',
        );
        _previousOnError?.call(details);
      };
      _heartbeat = Timer.periodic(
        const Duration(seconds: 1),
        (_) => specsDocumentEditorTrail('heartbeat'),
      );
    }
  }

  @override
  void dispose() {
    _controller.revealRequests.removeListener(_onReveal);
    _flashTimer?.cancel();
    _heartbeat?.cancel();
    if (kSpecsDocumentEditorDebug) FlutterError.onError = _previousOnError;
    specsDocumentEditorTrail('tree disposed');
    super.dispose();
  }

  /// Paths the user clicked open even though they are still empty (D2).
  final Set<String> _manuallyExpanded = {};

  // ── Reveal, collapsing and the review badges (§23.2, §23.4) ─────────────

  final _sectionKeys = <String, GlobalKey>{};
  String? _flashPath;
  Timer? _flashTimer;
  SpecReviewItems? _items;
  var _itemsVersion = -1;

  GlobalKey _keyFor(String path) => _sectionKeys.putIfAbsent(
    path,
    () => GlobalKey(debugLabel: 'section:$path'),
  );

  /// The open review items, read again when the document changed.
  SpecReviewItems get _reviewItems {
    if (_items == null || _itemsVersion != _controller.version) {
      _items = SpecReviewItems.of(_controller.document);
      _itemsVersion = _controller.version;
    }
    return _items!;
  }

  /// A reveal (a search hit, a review item, a host's request): what hides
  /// the section opens, it scrolls into view and is emphasised.
  void _onReveal() {
    final request = _controller.revealRequests.value;
    if (request == null || !mounted) return;
    final segs = request.path.split('/');
    _controller.expandTo(request.path);
    setState(() {
      for (var n = 2; n <= segs.length; n++) {
        _manuallyExpanded.add(segs.take(n).join('/'));
      }
      _flashPath = request.path;
    });
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _flashPath = null);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (var n = segs.length; n >= 1; n--) {
        final at = _sectionKeys[segs.take(n).join('/')]?.currentContext;
        if (at != null && at.mounted) {
          unawaited(
            Scrollable.ensureVisible(
              at,
              duration: const Duration(milliseconds: 250),
              alignment: 0.1,
            ),
          );
          break;
        }
      }
    });
  }

  Widget _chevron(String path, {required bool collapsed}) {
    final grade = collapsed
        ? _grade('tree.expandIconButton')
        : _grade('tree.collapseIconButton');
    if (!grade.isVisible) return const SizedBox(width: 20, height: 20);
    return _chevronButton(path, collapsed: collapsed, grade: grade);
  }

  Widget _chevronButton(
    String path, {
    required bool collapsed,
    required TomAuthState grade,
  }) => IconButton(
    key: ValueKey('collapse:$path'),
    tooltip: collapsed
        ? _controller.texts.text('tree.expandIconButton.tooltip')
        : _controller.texts.text('tree.collapseIconButton.tooltip'),
    iconSize: 16,
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 20, height: 20),
    icon: Icon(collapsed ? Icons.chevron_right : Icons.expand_more),
    onPressed: grade.isInteractive
        ? () => _controller.setCollapsed(path, !collapsed)
        : null,
  );

  /// A section as it is shown open: its chevron, its review badge, the
  /// emphasis of a reveal.
  Widget _sectionFrame(String path, Widget body) {
    final tally = _reviewItems.tallyUnder(path);
    final flash = _flashPath == path;
    return KeyedSubtree(
      key: _keyFor(path),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: flash
              ? Theme.of(context).colorScheme.primaryContainer
              : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Stack(
          children: [
            Padding(padding: const EdgeInsets.only(left: 18), child: body),
            Positioned(
              left: 0,
              top: 8,
              child: _chevron(path, collapsed: false),
            ),
            if (tally.total > 0)
              Positioned(
                right: 0,
                top: 6,
                child: SpecReviewTallyBadge(tally: tally, path: path),
              ),
          ],
        ),
      ),
    );
  }

  /// A collapsed section: its headline, its review badge and how many filled
  /// children it hides.
  Widget _collapsedSection(String path) {
    final theme = Theme.of(context);
    final tally = _reviewItems.tallyUnder(path);
    final hidden = _controller.filledChildren(path);
    return KeyedSubtree(
      key: _keyFor(path),
      child: Padding(
        key: ValueKey('collapsed:$path'),
        padding: const EdgeInsets.only(top: 6, bottom: 2),
        child: Row(
          children: [
            _chevron(path, collapsed: true),
            Flexible(
              child: Text(
                _titleFor(path),
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
            ),
            if (tally.total > 0) ...[
              const SizedBox(width: 6),
              SpecReviewTallyBadge(tally: tally, path: path),
            ],
            if (hidden > 0) ...[
              const SizedBox(width: 6),
              Text(
                _controller.texts.texts.count(
                  'tree.filledHiddenMessage',
                  hidden,
                ),
                key: ValueKey('hidden:$path'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  SpecDocumentController get _controller => widget.controller;
  SpecModel get _model => widget.model;
  ReviewStore get _store => widget.controller.review;

  /// Editor strict mode (YRD9): headline editing is offered only on list-entry
  /// sections; fixed sections show their default headline read-only.
  bool get _strict => _controller.strictHeadlineEditing.value;

  /// Whether the document takes no edit ([SpecDocumentController.readOnly]):
  /// every field is read-only (still selectable and copyable) and every
  /// changing control is disabled under [_notPermitted].
  bool get _readOnly => _controller.isReadOnly;

  /// The tooltip of a disabled changing control, while [_readOnly].
  String? get _notPermitted => _readOnly ? _readOnlyTooltip : null;

  /// The host's not-permitted wording, else the editor's own.
  String get _readOnlyTooltip =>
      widget.readOnlyTooltip ??
      _controller.texts.text('common.notPermittedTooltip.tooltip');

  /// [control] under the not-permitted tooltip while [_readOnly].
  Widget _gated(Widget control) =>
      _readOnly ? Tooltip(message: _readOnlyTooltip, child: control) : control;

  /// The grade of the tree's element [id] (UI authorization), asked on every
  /// build so a changed grade shows on the next one.
  TomAuthState _grade(String id) => _controller.texts.auth(id);

  /// Whether the element [id] takes no input now: the document is read-only
  /// or the element's grade is below `full` (`read` and `disabled` show it
  /// inactive).
  bool _locked(String id) => _readOnly || !_grade(id).isInteractive;

  /// Whether a value typed in the tree is written as a tracked change now:
  /// the session's track-changes switch is on (§23.1, DE4).
  bool get _tracking => widget.session?.trackChanges ?? false;

  /// The search hit's text to highlight in the value at [path], or null.
  MdSearchHighlight? _highlightFor(String path) {
    final hit = _controller.searchHit.value;
    return hit != null && hit.covers(path) ? hit.terms : null;
  }

  /// The editor of the value at [path] / [field]: while track changes is on
  /// and it takes input, the tracked field (changes shown as typed, written
  /// as the reviewer's marks); else the plain field over the stored text.
  Widget _valueEditor({
    required String key,
    required String path,
    String? field,
    required String value,
    required bool readOnly,
    int minLines = 1,
    int? maxLines,
    String? hint,
    required _TypedValue onTyped,
    required int? Function() restoredCaret,
  }) {
    final session = widget.session;
    if (_tracking && !readOnly && session != null) {
      return _TrackedValueField(
        key: ValueKey('tracked-$key'),
        value: value,
        author: session.author,
        team: session.team,
        minLines: minLines,
        maxLines: maxLines,
        hint: hint,
        onCommit: (edited) => _writeTracked(session, path, field, edited),
      );
    }
    return _ValueField(
      key: ValueKey(key),
      value: value,
      minLines: minLines,
      maxLines: maxLines,
      hint: hint,
      readOnly: readOnly,
      document: _controller,
      highlight: _highlightFor(path),
      onTyped: onTyped,
      restoredCaret: restoredCaret,
    );
  }

  /// Writes a value edited under track changes (§23.1, DE4): through the
  /// runtime's `setMarked`, signed with the reviewer's member id, while the
  /// value holds only the reviewer's own marks; as the tracked text marks it
  /// where another author's mark (or a mark that is no change) is in it, so
  /// an edit inside that mark becomes a mark of the reviewer's beside it.
  void _writeTracked(
    SpecEditorSession session,
    String path,
    String? field,
    MdTrackedText edited,
  ) {
    final key = _controller.storagePathFor(path);
    final source = field == null
        ? _controller.content(path) ?? ''
        : _controller.formField(path, field) ?? '';
    final author = session.author;
    final foreign = MdTrackedText.parse(source, author: author).runs.any(
      (r) =>
          r.kind == MdTrackKind.opaque ||
          (r.kind != MdTrackKind.plain && r.author != author),
    );
    if (foreign) {
      session.review.writeTracked(
        path: key,
        field: field,
        text: edited.marked(mdInlineToken(author, session.clock())),
      );
    } else {
      session.review.setMarked(path: key, field: field, text: edited.accepted);
    }
  }

  /// The current per-section validation diagnostics (csmc9). Empty unless
  /// strict-mode validation is on; recomputed in [build] on every controller
  /// change so the overlay tracks edits live.
  Map<String, List<SpecDiagnostic>> _diagnostics = const {};

  /// The diagnostics anchored on [path] (empty when none / strict mode off).
  List<SpecDiagnostic> _diagnosticsFor(String path) =>
      _diagnostics[path] ?? const [];

  /// The diagnostics of a field's header: those anchored on [path] and, in
  /// strict mode, the reading notation's findings in its value — its content,
  /// or each of its form fields.
  List<SpecDiagnostic> _fieldDiagnostics(SpecField field, String path) {
    final anchored = _diagnosticsFor(path);
    if (!_controller.strictValidation.value) return anchored;
    final notation = field.formFields.isEmpty
        ? notationDiagnostics(path, _controller.content(path))
        : [
            for (final ff in field.formFields)
              ...notationDiagnostics(
                path,
                _controller.formField(path, ff.name),
                field: ff.name,
              ),
          ];
    return notation.isEmpty ? anchored : [...anchored, ...notation];
  }

  String _rootSeg(SpecRoot r) => r.sectionId ?? r.type;
  String _fieldSeg(SpecField f) => f.sectionId ?? f.name;

  /// The title shown for the section at [path]: its stored headline (YRD3) when
  /// present, else the effective default (YRD4 `@Headline` / derived name).
  String _titleFor(String path) =>
      _controller.headline(path) ?? _controller.effectiveDefaultHeadline(path);

  /// A node is empty when no value exists at or beneath its path (D4).
  bool _isEmpty(String path) => !_controller.hasValuesUnder(path);

  /// Whether to render [path] expanded: non-empty, or the user opened it (D2).
  bool _isExpanded(String path) =>
      !_isEmpty(path) || _manuallyExpanded.contains(path);

  void _toggleOpen(String path) => setState(() => _manuallyExpanded.add(path));

  /// The root to render: the navigator's active selection
  /// (`tom_specs_editor_specification.md` §14, step 20), then this editor's
  /// fixed [rootType] override, then the default (Project Definition). The tree
  /// rebuilds on every controller change, so a navigator selection re-renders
  /// this projection over the same shared document.
  SpecRoot? _activeRoot() {
    final roots = _model.roots;
    if (roots.isEmpty) return null;
    final selector = _controller.activeRootType ?? widget.rootType;
    if (selector == null) return defaultNavigatorRoot(_model);
    for (final r in roots) {
      if (r.type == selector || r.sectionId == selector) return r;
    }
    return defaultNavigatorRoot(_model);
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild whenever the shared document, review state, or active-root
    // selection changes. The active root is resolved *inside* the builder so a
    // navigator switch (a controller notification) re-renders the new
    // projection — not just the captured initial root.
    return AnimatedBuilder(
      animation: Listenable.merge([
        _controller,
        _store,
        _controller.strictHeadlineEditing,
        _controller.strictValidation,
        _controller.readOnly,
        _controller.searchHit,
        _controller.readingModes,
        ?widget.session,
      ]),
      builder: (context, _) {
        // csmc9: recompute the validation overlay for this frame. Only when
        // strict-mode validation is on — otherwise no diagnostics render.
        _diagnostics = _controller.strictValidation.value
            ? {
                for (final e in _controller.validationByPath().entries)
                  e.key: [
                    for (final error in e.value)
                      SpecDiagnostic.validation(error),
                  ],
              }
            : const {};
        final root = _activeRoot();
        if (root == null) {
          return Center(
            child: Text(_controller.texts.text('tree.noRootsMessage.text')),
          );
        }
        final cls = _model.classNamed(root.type);
        return SpecReadingScope(
          modes: _controller.readingModes.value,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              KeyedSubtree(
                key: _keyFor(_rootSeg(root)),
                child: _NodeHeader(
                  label: _titleFor(_rootSeg(root)),
                  sectionId: _rootSeg(root),
                  path: _rootSeg(root),
                  store: _store,
                  help: root.description,
                  diagnostics: _diagnosticsFor(_rootSeg(root)),
                  isHeading: true,
                  // The root is a fixed section: headline editing only in
                  // non-strict mode (YRD9 item 2/3).
                  headlineEditable:
                      !_strict && _grade('tree.headlineField').isVisible,
                  headlineReadOnly: _locked('tree.headlineField'),
                  headlineValue: _controller.headline(_rootSeg(root)),
                  headlineDefault: _controller.effectiveDefaultHeadline(
                    _rootSeg(root),
                  ),
                  onHeadlineChanged: (v, before, caret) =>
                      _controller.typeHeadline(
                        _rootSeg(root),
                        v,
                        caretBefore: before,
                        caret: caret,
                      ),
                  headlineCaret: () => _controller.restoredCaretFor(
                    _rootSeg(root),
                    headline: true,
                  ),
                  document: _controller,
                  notPermitted: _notPermitted,
                  texts: _controller.texts,
                ),
              ),
              if (cls != null)
                _classBody(cls, _rootSeg(root), {root.type})
              else
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    _controller.texts.text('tree.noClassMessage.text'),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// Renders a class's fields in document order: each expanded field at its
  /// position, and every contiguous run of empty fields collapsed into one
  /// `Wrap` of chips at *that* position (D5). This keeps each chip "after the
  /// last rendered subsection, before the next sibling" rather than bunching all
  /// empty fields into a single trailing row.
  Widget _classBody(SpecClass cls, String basePath, Set<String> seenTypes) {
    final children = <Widget>[];
    var pendingChips = <Widget>[];

    void flushChips() {
      if (pendingChips.isEmpty) return;
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 2),
          child: Wrap(spacing: 6, runSpacing: 4, children: pendingChips),
        ),
      );
      pendingChips = <Widget>[];
    }

    // An empty field's chip opens it for authoring: it acts, so it is
    // graded (hidden under `none`, inert below `full`).
    final chip = _grade('tree.emptyFieldChip');
    for (final field in cls.fields) {
      final path = '$basePath/${_fieldSeg(field)}';
      if (_isExpanded(path)) {
        flushChips();
        children.add(_expandedField(field, path, seenTypes));
      } else if (chip.isVisible) {
        pendingChips.add(
          _EmptyChip(
            label: field.name,
            onTap: chip.isInteractive ? () => _toggleOpen(path) : null,
          ),
        );
      }
    }
    flushChips();

    return Padding(
      padding: const EdgeInsets.only(left: 10, top: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _expandedField(SpecField field, String path, Set<String> seenTypes) {
    if (_controller.isCollapsed(path)) return _collapsedSection(path);
    return _sectionFrame(path, switch (field.kind) {
      SpecFieldKind.content ||
      SpecFieldKind.scalar => _contentField(field, path),
      SpecFieldKind.enumValue => _enumField(field, path),
      SpecFieldKind.form => _formField(field, path),
      SpecFieldKind.list => _listField(field, path, seenTypes),
      SpecFieldKind.complex ||
      SpecFieldKind.section => _complexField(field, path, seenTypes),
    });
  }

  Widget _fieldHeader(SpecField field, String path) => _NodeHeader(
    label: _titleFor(path),
    sectionId: field.sectionId,
    path: path,
    store: _store,
    help: field.help ?? field.doc,
    diagnostics: _fieldDiagnostics(field, path),
    // A field is a fixed section (its id is the model's @SectionId): its
    // headline is editable only in non-strict mode (YRD9 item 2/3). The
    // section id itself is never editable here — only list-entry ids are.
    headlineEditable: !_strict && _grade('tree.headlineField').isVisible,
    headlineReadOnly: _locked('tree.headlineField'),
    headlineValue: _controller.headline(path),
    headlineDefault: _controller.effectiveDefaultHeadline(path),
    onHeadlineChanged: (v, before, caret) =>
        _controller.typeHeadline(path, v, caretBefore: before, caret: caret),
    headlineCaret: () => _controller.restoredCaretFor(path, headline: true),
    document: _controller,
    notPermitted: _notPermitted,
    texts: _controller.texts,
  );

  Widget _contentField(SpecField field, String path) {
    // Dart/d4rt-code content gets the summary-backed Dart editor
    // (`tom_specs_editor_specification.md` §13 l / B1), analysed against the
    // summary scope its `@ContentType` maps to (step 11): `code`/`code-dart` →
    // `dart-plain`, `code-d4rt-flutter` → `d4rt-flutter`, `code-d4rt-doc` →
    // `d4rt-document`. `_CodeField` degrades to a plain field when the scope is
    // not registered (assets absent or scope not yet declared). Non-Dart code
    // (sql/ddl) and prose stay plain text.
    final codeScope = scopeForContentType(field.contentType);
    if (codeScope != null) {
      return _FieldBlock(
        header: _fieldHeader(field, path),
        child: _grade('tree.codeField').isVisible
            ? _CodeField(
                key: ValueKey('code:$path'),
                scope: codeScope,
                value: _controller.content(path) ?? '',
                history: SpecDocumentFieldHistory(_controller, path),
                readOnly: _locked('tree.codeField'),
              )
            : const SizedBox.shrink(),
      );
    }
    // Flutter-layout content (`tom_specs_editor_specification.md` §13 k)
    // renders live from d4rt-flutter source.
    if (isFlutterLayoutContentType(field.contentType)) {
      return _FieldBlock(
        header: _fieldHeader(field, path),
        child: _LayoutField(
          key: ValueKey('layout:$path'),
          texts: _controller.texts,
          value: _controller.content(path) ?? '',
          onChanged: (v) => _controller.setContent(path, v),
        ),
      );
    }
    // Every value editor is multi-line, so a value keeps its line breaks:
    // a one-line field filters them out of its input on the first keystroke
    // (Flutter's single-line formatter). Prose content opens three lines
    // high and scrolls past eight; a scalar starts one line high and grows
    // with its value.
    final prose = field.kind == SpecFieldKind.content;
    if (!_grade('tree.valueField').isVisible) {
      return _FieldBlock(
        header: _fieldHeader(field, path),
        child: const SizedBox.shrink(),
      );
    }
    return _FieldBlock(
      header: _fieldHeader(field, path),
      child: _valueEditor(
        key: 'content:$path',
        path: path,
        value: _controller.content(path) ?? '',
        minLines: prose ? 3 : 1,
        maxLines: prose ? 8 : null,
        readOnly: _locked('tree.valueField'),
        onTyped: (v, before, caret) =>
            _controller.typeContent(path, v, caretBefore: before, caret: caret),
        restoredCaret: () => _controller.restoredCaretFor(path),
      ),
    );
  }

  Widget _enumField(SpecField field, String path) {
    final current = _controller.content(path);
    final locked = _locked('tree.valueSelect');
    if (!_grade('tree.valueSelect').isVisible) {
      return _FieldBlock(
        header: _fieldHeader(field, path),
        child: const SizedBox.shrink(),
      );
    }
    return _FieldBlock(
      header: _fieldHeader(field, path),
      child: _gated(
        DropdownButton<String>(
          value: field.enumValues.contains(current) ? current : null,
          isExpanded: true,
          hint: Text(_controller.texts.text('tree.valueSelect.hint')),
          // A disabled dropdown still shows its value.
          disabledHint: current == null ? null : Text(current),
          items: [
            for (final v in field.enumValues)
              DropdownMenuItem<String>(value: v, child: Text(v)),
          ],
          onChanged: locked
              ? null
              : (v) {
                  if (v != null) _controller.setContent(path, v);
                },
        ),
      ),
    );
  }

  /// The width of a form grid's label column.
  static const double _formLabelWidth = 160;

  /// A form as one grid (`tom_specs_editor_specification.md` §13): the label
  /// in a fixed-width left column, the value in the right one, one row per
  /// declared field in model order. Every value cell is a multi-line field
  /// that starts one line high and grows with its value, so a hard-wrapped
  /// or multi-paragraph value is edited in its cell with its line breaks
  /// kept; the value is stored exactly as typed (how it is written into a
  /// rendition is the renderer's rule on export).
  Widget _formField(SpecField field, String path) {
    return _FieldBlock(
      header: _fieldHeader(field, path),
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Table(
          key: ValueKey('form-grid:$path'),
          columnWidths: const {
            0: FixedColumnWidth(_formLabelWidth),
            1: FlexColumnWidth(),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.top,
          children: [
            for (final ff in field.formFields)
              TableRow(
                key: ValueKey('form-row:$path/${ff.name}'),
                children: [
                  Padding(
                    // Lined up with the first line of the value's text.
                    padding: const EdgeInsets.only(top: 9, right: 8, bottom: 4),
                    child: Text(
                      ff.label.isNotEmpty ? ff.label : ff.name,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: _valueEditor(
                      key: 'form:$path/${ff.name}',
                      path: path,
                      field: ff.name,
                      value: _controller.formField(path, ff.name) ?? '',
                      hint: ff.hint,
                      readOnly: _locked('tree.valueField'),
                      onTyped: (v, before, caret) => _controller.typeFormField(
                        path,
                        ff.name,
                        v,
                        caretBefore: before,
                        caret: caret,
                      ),
                      restoredCaret: () =>
                          _controller.restoredCaretFor(path, field: ff.name),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _listField(SpecField field, String path, Set<String> seenTypes) {
    final items = _controller.listItems(path);
    final elem = _model.classNamed(field.elementType);
    final recursive =
        field.elementType != null && seenTypes.contains(field.elementType);
    final nextSeen = {
      ...seenTypes,
      if (field.elementType != null) field.elementType!,
    };
    return _FieldBlock(
      header: _fieldHeader(field, path),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final itemPath in items)
            _ListItem(
              itemPath: itemPath,
              label: field.elementType ?? 'item',
              diagnostics: _diagnosticsFor(itemPath),
              onRemove: () => _controller.removeListItem(itemPath),
              // A list item is a list-entry section: its headline and section
              // id are editable in BOTH modes (YRD9 item 2). The headline
              // prefills from the element class's @Headline default / stem
              // (item 4); the id from the @SectionIdPattern generator on add.
              headline: _titleFor(itemPath),
              idValue: _controller.itemSectionId(itemPath),
              onHeadlineChanged: (v, before, caret) => _controller.typeHeadline(
                itemPath,
                v,
                caretBefore: before,
                caret: caret,
              ),
              headlineCaret: () =>
                  _controller.restoredCaretFor(itemPath, headline: true),
              onIdChanged: (v) => _controller.setItemSectionId(itemPath, v),
              document: _controller,
              notPermitted: _notPermitted,
              headlineReadOnly: _locked('tree.headlineField'),
              idReadOnly: _locked('tree.itemIdField'),
              removeGrade: _readOnly
                  ? TomAuthState.disabled
                  : _grade('tree.removeItemIconButton'),
              child: (elem == null || recursive)
                  ? _recursiveNote(field.elementType)
                  : _classBody(elem, itemPath, nextSeen),
            ),
          if (_grade('tree.addItemButton').isVisible)
            Align(
              alignment: Alignment.centerLeft,
              child: _gated(
                TextButton.icon(
                  key: ValueKey('add-item:$path'),
                  onPressed: _locked('tree.addItemButton')
                      ? null
                      : () => _controller.addListItem(path),
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(
                    _controller.texts.text('tree.addItemButton.label'),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _complexField(SpecField field, String path, Set<String> seenTypes) {
    final nested = _model.classNamed(field.type);
    final recursive = field.type != null && seenTypes.contains(field.type);
    if (nested == null || recursive) {
      return _FieldBlock(
        header: _fieldHeader(field, path),
        child: _recursiveNote(field.type),
      );
    }
    return _FieldBlock(
      header: _fieldHeader(field, path),
      child: _classBody(nested, path, {...seenTypes, field.type!}),
    );
  }

  Widget _recursiveNote(String? type) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Text(
      type == null
          ? _controller.texts.text('tree.recursiveTypeMessage.text')
          : _controller.texts.text(
              'tree.recursiveNamedTypeMessage.text',
              params: {'type': type},
            ),
      style: TextStyle(
        fontStyle: FontStyle.italic,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

/// A field block: its headline row plus the editor/sub-tree beneath it.
class _FieldBlock extends StatelessWidget {
  const _FieldBlock({required this.header, required this.child});

  final Widget header;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          Padding(
            padding: const EdgeInsets.only(left: 2, top: 2),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// The headline of a node: its title (markdown label, or an editable field in
/// non-strict mode), optional section-id chip, and the review-state badge
/// beside it (D5). Help text renders below.
///
/// YRD9: for a fixed section the title is editable only when [headlineEditable]
/// is true (non-strict mode); otherwise it renders read-only. The section id of
/// a fixed section is never editable here (it is the model's `@SectionId`) — only
/// list-entry ids are, and those are edited by [_ListItem].
class _NodeHeader extends StatelessWidget {
  const _NodeHeader({
    required this.label,
    required this.path,
    required this.store,
    this.sectionId,
    this.help,
    this.isHeading = false,
    this.headlineEditable = false,
    this.headlineValue,
    this.headlineDefault = '',
    this.onHeadlineChanged,
    this.headlineCaret,
    this.document,
    this.diagnostics = const [],
    this.notPermitted,
    this.headlineReadOnly = false,
    required this.texts,
  });

  /// The editor's texts and grades.
  final SpecDocumentTexts texts;

  final String label;
  final String path;
  final ReviewStore store;

  /// Whether an editable headline takes no input (the document is read-only
  /// or the headline field's grade is below `full`).
  final bool headlineReadOnly;

  /// Set while the document is read-only: the headline field takes no input
  /// and the review controls are inert under this tooltip.
  final String? notPermitted;

  /// The document an editable headline types into (its history).
  final SpecDocumentController? document;
  final String? sectionId;
  final String? help;
  final bool isHeading;

  /// The strict-mode validation errors anchored on this section (csmc9). Empty
  /// unless strict-mode validation is on and the runtime validator flagged this
  /// path; rendered as a badge beside the title.
  final List<SpecDiagnostic> diagnostics;

  /// Whether the headline renders as an editable field (non-strict mode).
  final bool headlineEditable;

  /// The stored headline (YRD3), or `null` when the section shows its default.
  final String? headlineValue;

  /// The effective default headline (YRD4), used as the field's prefill/hint.
  final String headlineDefault;

  /// A keystroke in the headline: the new value, the caret before and after.
  final _TypedValue? onHeadlineChanged;

  /// The caret an undo or redo of the headline's typing left (see
  /// `SpecDocumentController.restoredCaretFor`).
  final int? Function()? headlineCaret;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child:
                  (headlineEditable &&
                      onHeadlineChanged != null &&
                      document != null)
                  ? _HeaderEditField(
                      key: ValueKey('headline:$path'),
                      value: headlineValue ?? headlineDefault,
                      hint: headlineDefault,
                      bold: true,
                      document: document!,
                      typing: true,
                      onTyped: onHeadlineChanged,
                      restoredCaret: headlineCaret,
                      readOnly: headlineReadOnly,
                    )
                  : SpecMarkdown(isHeading ? '## $label' : '**$label**'),
            ),
            if (sectionId != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  sectionId!,
                  style: const TextStyle(fontSize: 10, fontFamily: 'monospace'),
                ),
              ),
            ],
            if (diagnostics.isNotEmpty) ...[
              const SizedBox(width: 6),
              _DiagnosticsBadge(diagnostics: diagnostics),
            ],
            const SizedBox(width: 6),
            ReviewControls(
              store: store,
              path: path,
              nodeLabel: label,
              texts: texts,
              notPermittedTooltip: notPermitted,
            ),
          ],
        ),
        if (help != null && help!.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 1, bottom: 2),
            child: SpecMarkdown(help!, muted: true),
          ),
      ],
    );
  }
}

/// The csmc9 strict-mode diagnostics badge shown beside a section's title: an
/// error icon with a count, whose tooltip lists every [SpecDiagnostic]
/// anchored on the section (`code: message`). It is a pure read-only overlay of
/// the runtime validator's output — one badge per offending section, so a
/// `oneOfCaseMismatch` shows on exactly the mis-selected subsection.
class _DiagnosticsBadge extends StatelessWidget {
  const _DiagnosticsBadge({required this.diagnostics});

  final List<SpecDiagnostic> diagnostics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = diagnostics.length;
    return Tooltip(
      message: [
        for (final e in diagnostics) '• ${e.code}: ${e.message}',
      ].join('\n'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: theme.colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 12,
              color: theme.colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 3),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A compact field on a section's header: a section's headline or a list
/// item's section id (YRD9), on the document's history — its undo and redo
/// keys undo the document, never the field alone.
///
/// A headline ([typing] true) is typed like a value field: each keystroke is
/// written through [onCommitted] (the controller's `typeHeadline`), and the
/// typing is one undo entry per gesture, ended by a caret move, a blur or
/// Enter. A section id ([typing] false) commits on Enter or focus loss only,
/// so an in-progress id never trips a mid-typing uniqueness check; undo in
/// the field drops the uncommitted id and undoes the document. Either
/// re-seeds its text when an external change makes the incoming [value]
/// diverge from what it shows (an undo, a rejected id reverting).
class _HeaderEditField extends StatefulWidget {
  const _HeaderEditField({
    super.key,
    required this.value,
    required this.document,
    required this.typing,
    this.onCommitted,
    this.onTyped,
    this.restoredCaret,
    this.hint,
    this.bold = false,
    this.readOnly = false,
  }) : assert(typing ? onTyped != null : onCommitted != null);

  /// Whether the field takes no input (the document is read-only); its text
  /// stays selectable and copyable.
  final bool readOnly;

  final String value;

  /// A section id ([typing] false): the text, on Enter or focus loss.
  final ValueChanged<String>? onCommitted;

  /// A headline ([typing] true): each keystroke, with the caret before and
  /// after it.
  final _TypedValue? onTyped;

  /// The caret an undo or redo of the headline's typing left, read when the
  /// field adopts a value.
  final int? Function()? restoredCaret;

  /// The document whose history the field's undo and redo are.
  final SpecDocumentController document;

  /// Whether each keystroke is written (a headline) rather than the text on
  /// commit (a section id).
  final bool typing;
  final String? hint;
  final bool bold;

  @override
  State<_HeaderEditField> createState() => _HeaderEditFieldState();
}

class _HeaderEditFieldState extends State<_HeaderEditField> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.value,
  )..addListener(_onControllerChanged);
  late final FocusNode _focus = FocusNode()..addListener(_onFocusChange);
  late String _text = widget.value;
  late int _caret = widget.value.length;

  /// Set while the field adopts a value from the document: that is no
  /// gesture of the user's (and it runs during a build).
  bool _reseeding = false;

  void _onControllerChanged() {
    if (_reseeding) return;
    final caret = _ctrl.selection.isValid
        ? _ctrl.selection.extentOffset
        : _ctrl.text.length;
    if (_ctrl.text != _text) {
      _text = _ctrl.text;
      final before = _caret;
      _caret = caret;
      if (widget.typing) widget.onTyped!(_text, before, caret);
      return;
    }
    _caret = caret;
    // A caret move ends a headline's typing gesture.
    if (widget.typing) widget.document.endTyping();
  }

  void _onFocusChange() {
    if (!_focus.hasFocus) _commit();
  }

  void _commit() {
    if (widget.readOnly) return;
    if (widget.typing) {
      widget.document.endTyping();
      return;
    }
    if (_ctrl.text == widget.value) return;
    widget.onCommitted!(_ctrl.text);
  }

  void _reseed() {
    _text = widget.value;
    // Where an undo or redo of this headline's typing left the caret; any
    // other adopted value puts it at the end.
    final restored = widget.restoredCaret?.call();
    _caret = restored != null && restored <= widget.value.length
        ? restored
        : widget.value.length;
    _reseeding = true;
    try {
      _ctrl.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: _caret),
      );
    } finally {
      _reseeding = false;
    }
  }

  void _undo() {
    // An id not yet committed is not in the document: it is dropped.
    if (!widget.typing && _ctrl.text != widget.value) _reseed();
    unawaited(widget.document.undo());
  }

  @override
  void didUpdateWidget(_HeaderEditField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value == _ctrl.text) return;
    // A headline being typed is the document's value, so a difference is an
    // external change; an id being edited is re-seeded only once it is left,
    // so a rejected id shows through without clobbering an in-progress edit.
    if (widget.typing || !_focus.hasFocus) _reseed();
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocusChange)
      ..dispose();
    _ctrl
      ..removeListener(_onControllerChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ForgeEditorOwnsUndo(
      onUndo: _undo,
      onRedo: () => unawaited(widget.document.redo()),
      child: TextField(
        controller: _ctrl,
        focusNode: _focus,
        readOnly: widget.readOnly,
        style: TextStyle(
          fontSize: 13,
          fontWeight: widget.bold ? FontWeight.w600 : FontWeight.normal,
        ),
        decoration: InputDecoration(
          isDense: true,
          hintText: widget.hint,
          border: const OutlineInputBorder(),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 6,
          ),
        ),
        onSubmitted: (_) => _commit(),
        onEditingComplete: _commit,
      ),
    );
  }
}

/// A clickable chip standing in for an empty node/subtree
/// (`tom_specs_editor_specification.md` §13.1, D2).
class _EmptyChip extends StatelessWidget {
  const _EmptyChip({required this.label, required this.onTap});

  final String label;

  /// Opens the field; null while the chip's grade is below `full`.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      avatar: const Icon(Icons.add, size: 14),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: onTap,
    );
  }
}

/// A populated list item: a remove affordance plus the item's sub-tree (D3).
class _ListItem extends StatelessWidget {
  const _ListItem({
    required this.itemPath,
    required this.label,
    required this.onRemove,
    required this.headline,
    required this.idValue,
    required this.onHeadlineChanged,
    required this.headlineCaret,
    required this.onIdChanged,
    required this.document,
    required this.child,
    this.diagnostics = const [],
    this.notPermitted,
    this.headlineReadOnly = false,
    this.idReadOnly = false,
    this.removeGrade = TomAuthState.full,
  });

  /// Set while the document is read-only: removing the item is disabled
  /// under this tooltip.
  final String? notPermitted;

  /// Whether the headline takes no input (read-only document or grade).
  final bool headlineReadOnly;

  /// Whether the section id takes no input (read-only document or grade).
  final bool idReadOnly;

  /// The remove button's grade: not built under `none`, inactive below
  /// `full`.
  final TomAuthState removeGrade;

  /// The item's structural path (`…/§item`), used to key the edit fields so
  /// they keep their identity across rebuilds.
  final String itemPath;

  /// The element-type label shown as a muted caption on the item's header row.
  final String label;
  final VoidCallback onRemove;

  /// The item's effective headline (stored value, or the @Headline / stem
  /// default) — always editable for a list-entry section (YRD9 item 2).
  final String headline;

  /// The item's stored section id (YRD3), or `null` while none is stored.
  final String? idValue;

  final _TypedValue onHeadlineChanged;
  final int? Function() headlineCaret;
  final ValueChanged<String> onIdChanged;

  /// The document the headline types into and the id commits to.
  final SpecDocumentController document;
  final Widget child;

  /// Strict-mode validation errors anchored on this list-item section (csmc9) —
  /// e.g. a `oneOfCaseMismatch` when the item is itself a `@OneOf` container.
  final List<SpecDiagnostic> diagnostics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 4),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: theme.dividerColor, width: 2)),
      ),
      padding: const EdgeInsets.only(left: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _HeaderEditField(
                  key: ValueKey('item-headline:$itemPath'),
                  value: headline,
                  hint: label,
                  bold: true,
                  document: document,
                  typing: true,
                  onTyped: onHeadlineChanged,
                  restoredCaret: headlineCaret,
                  readOnly: headlineReadOnly,
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 120,
                child: _HeaderEditField(
                  key: ValueKey('item-id:$itemPath'),
                  value: idValue ?? '',
                  hint: document.texts.text('tree.itemIdField.hint'),
                  document: document,
                  typing: false,
                  onCommitted: onIdChanged,
                  readOnly: idReadOnly,
                ),
              ),
              if (diagnostics.isNotEmpty) ...[
                const SizedBox(width: 6),
                _DiagnosticsBadge(diagnostics: diagnostics),
              ],
              if (removeGrade.isVisible)
                IconButton(
                  key: ValueKey('remove-item:$itemPath'),
                  tooltip:
                      notPermitted ??
                      document.texts.text('tree.removeItemIconButton.tooltip'),
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  onPressed: removeGrade.isInteractive ? onRemove : null,
                  icon: const Icon(Icons.delete_outline),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontStyle: FontStyle.italic,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Maps a `@ContentType` code flavour to the summary scope its editor analyses
/// against (step 11), or null for non-code content (prose, sql/ddl, layout) that
/// never gets the summary-backed Dart editor.
///
/// Scope names are the bundle names declared in `tom_specs_editor/buildkit.yaml`
/// (registered by the generated `SummaryScopes.initialize()`). They are kept as
/// string literals — not the generated `SummaryScopes` constants — so this
/// routing compiles even when the generated helper has not been produced yet.
/// `code-d4rt-doc` maps to a scope (`d4rt-document`) that is not declared yet;
/// until it is, that scope stays unregistered and the field degrades to plain
/// text (the absent-scope fallback below).
String? scopeForContentType(String? contentType) {
  switch (contentType) {
    case 'code':
    case 'code-dart':
      return 'dart-plain';
    case 'code-d4rt-flutter':
      return 'd4rt-flutter';
    case 'code-d4rt-doc':
      return 'd4rt-document';
    default:
      return null;
  }
}

/// Whether a `@ContentType` value denotes Dart/d4rt code the summary-backed
/// editor handles — i.e. it maps to a summary scope. SQL/DDL `code-*` and prose
/// stay plain text. Public so the routing can be unit-tested without widgets.
bool isDartCodeContentType(String? contentType) =>
    scopeForContentType(contentType) != null;

/// Whether a `@ContentType` value denotes a live Flutter layout — content that
/// is d4rt-flutter source meant to be *rendered* (not edited as text) via
/// `SourceFlutterD4rt().build<Widget>(source, context)`
/// (`tom_specs_editor_specification.md` §13 k). No such content type exists in
/// the model yet; this predicate fixes the convention so the routing and a
/// future model-side layout section line up. Public for unit testing the
/// routing without widgets.
bool isFlutterLayoutContentType(String? contentType) =>
    contentType == 'layout' ||
    contentType == 'flutter' ||
    contentType == 'flutter-layout' ||
    contentType == 'd4rt-flutter';

/// A Dart-code content field (`tom_specs_editor_specification.md` §13 l).
/// Renders the summary-backed Dart editor bound to its [scope] when that scope
/// is registered, else degrades to the plain multiline [_ValueField] so
/// dev/test/CI without the heavy `.sum` bundles — and not-yet-declared scopes —
/// still work.
class _CodeField extends StatelessWidget {
  const _CodeField({
    super.key,
    required this.scope,
    required this.value,
    required this.history,
    this.readOnly = false,
  });

  /// Whether the field takes no input: the code shows in a read-only text
  /// field (the summary-backed editor has no read-only mode).
  final bool readOnly;

  /// Summary scope (bundle) name this code field analyses against.
  final String scope;
  final String value;

  /// The document's history, which the code editor's edits, undo and redo
  /// go to.
  final SpecDocumentFieldHistory history;

  @override
  Widget build(BuildContext context) {
    // Per-scope availability probe (step 11): render the summary-backed editor
    // only when [scope] is registered (its `.sum` bundles were generated and
    // `SummaryScopes.initialize()` ran in `main()` before `runApp`). The check is
    // synchronous because registration completes before the first frame; in
    // dev/test/CI without the assets the scope stays absent and we fall back.
    if (!readOnly && SummaryScopeRegistry.instance.isRegistered(scope)) {
      return SizedBox(
        height: 240,
        // tom_dart_editor's words and grades, read in its package's scope
        // at the root, where the hosts mount it.
        child: DartEditorTexts.inPackageScope(
          () => SimpleSummaryBackedDartCodeEditor(
            initialCode: value,
            scope: scope,
            historyHost: history,
          ),
        ),
      );
    }
    return _ValueField(
      value: value,
      minLines: 3,
      maxLines: 12,
      readOnly: readOnly,
      document: history.controller,
      onTyped: (code, before, caret) => history.controller.typeContent(
        history.path,
        code,
        caretBefore: before,
        caret: caret,
      ),
      restoredCaret: () => history.controller.restoredCaretFor(history.path),
    );
  }
}

/// The document's history as one code field's history (the Dart editor's
/// external history mode): the field's typing is written to the document at
/// once and is one document undo entry per gesture; undo and redo are the
/// document's, so a field edit and a headline edit undo in the order they
/// were made.
class SpecDocumentFieldHistory implements DartCodeHistoryHost {
  SpecDocumentFieldHistory(this.controller, this.path);

  final SpecDocumentController controller;

  /// The content path the field edits.
  final String path;

  @override
  void edited(String code, TextSelection selection) =>
      controller.typeContent(path, code);

  @override
  void flush() => controller.endTyping();

  @override
  bool get canUndo => controller.canUndo;

  @override
  bool get canRedo => controller.canRedo;

  @override
  void undo() => unawaited(controller.undo());

  @override
  void redo() => unawaited(controller.redo());

  @override
  Listenable get changed => controller;
}

/// A Flutter-layout content field (`tom_specs_editor_specification.md` §13 k).
/// The `tom_specs_editor_specification.md` §13 target is a *live* preview rendered by
/// `SourceFlutterD4rt().build<Widget>(source, context)` from
/// `tom_d4rt_flutter`. This seam renders the layout source read-only beneath a
/// note instead, because the live render is **unwritten** — not because it is
/// blocked. `tom_d4rt_flutter` is takeable today: it, `tom_d4rt` and
/// `tom_dart_editor` are all on the analyzer-14 line, so no version split
/// rules the dependency out.
///
/// What the live render needs: the dependency added, the single drop-in point
/// marked below filled, and a check that the render is sandboxed to the same
/// degree as the editor's other d4rt use — it evaluates document content, which
/// is untrusted in exactly the way script content is. Tracked as `OE-3a`
/// (`tom_specs_editor_specification.md` §22).
class _LayoutField extends StatelessWidget {
  const _LayoutField({
    super.key,
    required this.texts,
    required this.value,
    required this.onChanged,
  });

  /// The editor's texts.
  final SpecDocumentTexts texts;

  final String value;

  /// Kept so the field signature matches the other content fields and the live
  /// drop-in (an editable source + preview split) stays trivial. The read-only
  /// preview does not yet emit edits.
  // ignore: unused_field
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // ── `tom_specs_editor_specification.md` §13 k drop-in point ──────────────
    // Add `tom_d4rt_flutter` to the pubspec (nothing blocks it — OE-3a) and
    // replace the read-only preview below with a guarded live render:
    //   try {
    //     return SourceFlutterD4rt().build<Widget>(value, context);
    //   } catch (_) { /* fall through to the source preview */ }
    // The catch is not optional: `value` is document content, so a malformed
    // layout must degrade to the source preview rather than take down the
    // field.
    // ──────────────────────────────────────────────────────────────────────
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.dashboard_customize_outlined,
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  texts.text('tree.layoutPreviewMessage.text'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(
            value.isEmpty ? texts.text('tree.emptyValueText.label') : value,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// A plain value field — content without a code scope, a form field — on the
/// document's history (`editor_history_contract.md` §1, §4): what is typed
/// is written to the document at once through [onTyped] (the controller's
/// `typeContent` / `typeFormField`), and the typing is one undo entry and one
/// change-log entry per gesture, ended by a caret move or a blur (and by the
/// typing pause, another field, any other edit, undo, redo or save — the
/// controller's rules). Undo and redo keys in the field undo the document,
/// never the field alone.
///
/// Its [TextEditingController] survives tree rebuilds (the whole tree
/// re-renders on every keystroke through the controller's
/// `notifyListeners`); it re-seeds its text only when an external change (an
/// undo, an agent edit) makes the incoming [value] diverge from what it
/// shows.
/// A keystroke in a value field: the new [value], and the caret before and
/// after it.
typedef _TypedValue = void Function(String value, int caretBefore, int caret);

class _ValueField extends StatefulWidget {
  const _ValueField({
    super.key,
    required this.value,
    required this.onTyped,
    required this.document,
    required this.restoredCaret,
    this.minLines = 1,
    this.maxLines,
    this.hint,
    this.readOnly = false,
    this.highlight,
  });

  final String value;

  /// The search hit's text highlighted in the value, or null.
  final MdSearchHighlight? highlight;

  /// Whether the field takes no input (the document is read-only); its text
  /// stays selectable and copyable.
  final bool readOnly;

  /// A keystroke: the new value, and the caret before and after it.
  final _TypedValue onTyped;

  /// The caret the document's last undo or redo left in this field (the
  /// controller's `restoredCaretFor`), read when the field adopts a value.
  final int? Function() restoredCaret;

  /// The document whose history the field's typing, undo and redo are.
  final SpecDocumentController document;

  /// The lines the field opens with.
  final int minLines;

  /// The lines it grows to before it scrolls; null: it grows with its value.
  /// Never 1: a one-line field drops the line breaks of what is typed.
  final int? maxLines;
  final String? hint;

  @override
  State<_ValueField> createState() => _ValueFieldState();
}

class _ValueFieldState extends State<_ValueField> {
  late final _HighlightingController _ctrl = _HighlightingController(
    text: widget.value,
  )..addListener(_onControllerChanged);
  late final FocusNode _focus = FocusNode()..addListener(_onFocusChanged);
  late String _text = widget.value;

  /// The read view's focus: reached by a tap or the focus traversal, it
  /// hands over to the text field ([_showSource]).
  late final FocusNode _readFocus = FocusNode()
    ..addListener(_onReadFocusChanged);

  /// Set from a tap on the read view until the text field has the focus.
  bool _sourceRequested = false;

  /// The caret as last seen, and the caret before the latest text change.
  late int _caret = widget.value.length;
  late int _caretBeforeChange = _caret;

  /// Set while the field adopts a value from the document: that is no
  /// gesture of the user's (and it runs during a build).
  bool _reseeding = false;

  /// A caret move without a text change ends the typing gesture.
  void _onControllerChanged() {
    if (_reseeding) return;
    final caret = _ctrl.selection.isValid
        ? _ctrl.selection.extentOffset
        : _ctrl.text.length;
    if (_ctrl.text == _text) {
      _caret = caret;
      widget.document.endTyping();
      return;
    }
    _text = _ctrl.text;
    _caretBeforeChange = _caret;
    _caret = caret;
  }

  void _onFocusChanged() {
    if (!_focus.hasFocus) widget.document.endTyping();
    if (_focus.hasFocus) _sourceRequested = false;
    // The read view returns when the field loses the focus.
    if (mounted) setState(() {});
  }

  void _onReadFocusChanged() {
    if (_readFocus.hasFocus) _showSource();
  }

  /// Shows the source: the text field replaces the read view and takes the
  /// focus.
  void _showSource() {
    setState(() => _sourceRequested = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  /// Whether the value is shown as its read view
  /// (`tom_specs_editor_specification.md` §13): it holds the reading notation
  /// and is not being edited — the field has no focus, no search hit is
  /// highlighted in it, and no tap asked for its source.
  bool get _reading =>
      !_focus.hasFocus &&
      !_sourceRequested &&
      widget.highlight == null &&
      hasReadingNotation(_ctrl.text);

  @override
  void didUpdateWidget(_ValueField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _ctrl.text) {
      _text = widget.value;
      // Where an undo or redo of this field's typing left the caret; any
      // other adopted value puts it at the end.
      final restored = widget.restoredCaret();
      _caret = restored != null && restored <= widget.value.length
          ? restored
          : widget.value.length;
      _reseeding = true;
      try {
        _ctrl.value = TextEditingValue(
          text: widget.value,
          selection: TextSelection.collapsed(offset: _caret),
        );
      } finally {
        _reseeding = false;
      }
    }
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocusChanged)
      ..dispose();
    _readFocus
      ..removeListener(_onReadFocusChanged)
      ..dispose();
    _ctrl
      ..removeListener(_onControllerChanged)
      ..dispose();
    super.dispose();
  }

  /// The read view: the value as [SpecNotationView] reads it, in the field's
  /// frame. A tap anywhere but a toggle or marker shows the source.
  Widget _buildReadView(BuildContext context) => Focus(
    focusNode: _readFocus,
    child: GestureDetector(
      key: const ValueKey('spec-value-read-view'),
      behavior: HitTestBehavior.opaque,
      onTap: _showSource,
      child: InputDecorator(
        decoration: InputDecoration(
          isDense: true,
          border: const OutlineInputBorder(),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 6,
          ),
        ),
        child: SpecNotationView(
          _ctrl.text,
          style: const TextStyle(fontSize: 13),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_reading) return _buildReadView(context);
    _ctrl.highlight = widget.highlight;
    _ctrl.background = MdBrowserStyle.of(
      Theme.of(context).colorScheme,
    ).searchHitBackground;
    return ForgeEditorOwnsUndo(
      onUndo: () => unawaited(widget.document.undo()),
      onRedo: () => unawaited(widget.document.redo()),
      child: TextField(
        controller: _ctrl,
        focusNode: _focus,
        readOnly: widget.readOnly,
        minLines: widget.minLines,
        maxLines: widget.maxLines,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          isDense: true,
          hintText: widget.hint,
          border: const OutlineInputBorder(),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 6,
          ),
        ),
        onChanged: (value) => widget.onTyped(value, _caretBeforeChange, _caret),
      ),
    );
  }
}

/// A value field's text with a search hit's matched text highlighted
/// (§23.4); edited as plain text.
class _HighlightingController extends TextEditingController {
  _HighlightingController({super.text});

  /// The search hit's text, or null.
  MdSearchHighlight? highlight;

  /// Behind the matched text.
  Color background = const Color(0x99FFEB3B);

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final hit = highlight;
    final ranges = hit == null || value.isComposingRangeValid
        ? const <(int, int)>[]
        : hit.rangesIn(text);
    if (ranges.isEmpty) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final children = <TextSpan>[];
    var at = 0;
    for (final (start, end) in ranges) {
      if (start > at) children.add(TextSpan(text: text.substring(at, start)));
      children.add(
        TextSpan(
          text: text.substring(start, end),
          style: TextStyle(backgroundColor: background),
        ),
      );
      at = end;
    }
    if (at < text.length) children.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: style, children: children);
  }
}

/// A value edited under track changes (§23.1, DE4): what is typed is shown
/// as typed — added text underlined, removed text struck through, each in
/// its author's colour — and written when the field loses the focus
/// ([onCommit]) as the reviewer's tracked change.
class _TrackedValueField extends StatefulWidget {
  const _TrackedValueField({
    super.key,
    required this.value,
    required this.author,
    required this.team,
    required this.onCommit,
    this.minLines = 1,
    this.maxLines,
    this.hint,
  });

  /// The value as stored, its marks written.
  final String value;

  /// The reviewer's member id, or null.
  final String? author;

  /// The review team the marks are coloured by.
  final MdBrowserReviewTeam? team;

  /// Writes the edited text.
  final void Function(MdTrackedText edited) onCommit;

  final int minLines;
  final int? maxLines;
  final String? hint;

  @override
  State<_TrackedValueField> createState() => _TrackedValueFieldState();
}

class _TrackedValueFieldState extends State<_TrackedValueField> {
  late MdTrackedText _tracked = MdTrackedText.parse(
    widget.value,
    author: widget.author,
  );
  MdTrackedTextController? _ctrl;
  late final FocusNode _focus = FocusNode()..addListener(_onFocus);

  /// The text shown when the field adopted the stored value (set when the
  /// field is made: read lazily it would see the edit already).
  late String _shown;

  @override
  void initState() {
    super.initState();
    _shown = _tracked.display;
  }

  MdTrackedTextController _controllerFor(BuildContext context) {
    final style = MdBrowserStyle.of(Theme.of(context).colorScheme);
    return _ctrl ??= MdTrackedTextController(
      _tracked,
      colorOf: (a) =>
          a == null ? style.comment : style.memberColor(a, widget.team),
    );
  }

  void _onFocus() {
    if (!_focus.hasFocus) _commit();
  }

  /// Writes what was typed, once, when it changed anything.
  void _commit() {
    final ctrl = _ctrl;
    if (ctrl == null || ctrl.text == _shown) return;
    _shown = ctrl.text;
    widget.onCommit(_tracked);
  }

  @override
  void didUpdateWidget(_TrackedValueField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A value written (this field's commit, an undo, another editor): shown
    // as stored now, unless the user is typing in it.
    if (widget.value != oldWidget.value && !_focus.hasFocus) {
      _tracked = MdTrackedText.parse(widget.value, author: widget.author);
      _ctrl?.dispose();
      _ctrl = null;
      _shown = _tracked.display;
    }
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocus)
      ..dispose();
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controllerFor(context),
    focusNode: _focus,
    minLines: widget.minLines,
    maxLines: widget.maxLines,
    style: const TextStyle(fontSize: 13),
    decoration: InputDecoration(
      isDense: true,
      hintText: widget.hint,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    ),
    onEditingComplete: _commit,
  );
}

/// The review-state badge of a section (`tom_specs_editor_specification.md`
/// §23.2, D5): its open questions, comments, marks and conflicts.
class SpecReviewTallyBadge extends StatelessWidget {
  /// The badge of [tally] at [path].
  const SpecReviewTallyBadge({
    super.key,
    required this.tally,
    required this.path,
  });

  /// The counts.
  final SpecReviewTally tally;

  /// The section.
  final String path;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = [
      if (tally.questions > 0) '❓${tally.questions}',
      if (tally.comments > 0) '💬${tally.comments}',
      if (tally.marks > 0) '±${tally.marks}',
      if (tally.conflicts > 0) '⚖${tally.conflicts}',
    ];
    return Container(
      key: ValueKey('review-badge:$path'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        parts.join(' '),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onTertiaryContainer,
        ),
      ),
    );
  }
}
