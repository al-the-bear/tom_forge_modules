// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart'
    show MdSearchHighlight;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_spec_engine_scripting/tom_spec_engine_scripting.dart'
    show DocSearchMatch;

import '../document/spec_search_hit.dart';
import '../specs_document_editor_trail.dart';
import 'spec_editor_session.dart';

/// The most hits a search collects.
const kSpecSearchMaxHits = 500;

/// Search in the document (`tom_specs_editor_specification.md` §23.4, DE6):
/// text (substring or pattern, case-insensitive on request), section type
/// (a section id, exact or as a prefix), model class, kind and empty state,
/// combined. The hits form a list stepped through; each hit is revealed —
/// what hides it opened, scrolled to, emphasised.
class SpecSearchBar extends StatefulWidget {
  /// The search of [session].
  const SpecSearchBar({super.key, required this.session});

  /// The editor session.
  final SpecEditorSession session;

  @override
  State<SpecSearchBar> createState() => SpecSearchBarState();
}

/// The state of a [SpecSearchBar]: the query and its hits.
class SpecSearchBarState extends State<SpecSearchBar> {
  final _text = TextEditingController();
  final _sectionId = TextEditingController();
  bool _caseInsensitive = true;
  bool _regex = false;
  bool _prefix = true;
  String? _className;
  SpecNodeKind? _kind;
  SpecStateFilter? _state;
  List<DocSearchMatch> _hits = const [];
  bool _more = false;
  int _at = -1;
  String? _error;
  var _searched = false;

  /// The hits of the last search.
  List<DocSearchMatch> get hits => _hits;

  @override
  void dispose() {
    _text.dispose();
    _sectionId.dispose();
    super.dispose();
  }

  SpecQuery _query() {
    final text = _text.text.trim();
    final id = _sectionId.text.trim();
    return SpecQuery(
      text: text.isEmpty ? null : text,
      regex: _regex,
      caseInsensitive: _caseInsensitive,
      sectionIdExact: id.isEmpty || _prefix ? null : id,
      sectionIdPrefix: id.isEmpty || !_prefix ? null : id,
      className: _className,
      kinds: _kind == null ? null : {_kind!},
      state: _state,
    );
  }

  /// Runs the query and reveals the first hit.
  Future<void> search() async {
    final session = widget.session;
    var hits = <DocSearchMatch>[];
    var more = false;
    String? error;
    try {
      final found = await session.search.searchAll(
        _query(),
        max: kSpecSearchMaxHits,
        preferRoot: _activeRoot(),
      );
      hits = found.matches;
      more = found.more;
    } on Object catch (e) {
      error = '$e';
    }
    if (!mounted) return;
    specsDocumentEditorTrail('search: ${hits.length} hit(s)');
    setState(() {
      _hits = hits;
      _more = more;
      _error = error;
      _searched = true;
      _at = -1;
    });
    if (hits.isEmpty) {
      session.controller.searchHit.value = null;
    } else {
      await go(0);
    }
  }

  /// The section id of the root the editor shows, or null.
  String? _activeRoot() {
    final controller = widget.session.controller;
    if (!controller.isModelLoaded) return null;
    final active = controller.activeRootType;
    for (final r in controller.model.roots) {
      if (r.type == active || r.sectionId == active) {
        return r.sectionId ?? r.type;
      }
    }
    return null;
  }

  /// Reveals hit [index], its matched text highlighted.
  Future<void> go(int index) async {
    if (_hits.isEmpty) return;
    final at = index % _hits.length;
    setState(() => _at = at < 0 ? at + _hits.length : at);
    final hit = _hits[_at];
    final snippet = hit.snippet;
    widget.session.controller.searchHit.value = SpecSearchHit(
      hit.path,
      MdSearchHighlight([
        if (snippet != null)
          for (final span in hit.matchSpans)
            if (span.start >= 0 &&
                span.end <= snippet.length &&
                span.start < span.end)
              snippet.substring(span.start, span.end),
      ], caseSensitive: !_caseInsensitive),
    );
    await widget.session.reveal(hit.path);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = widget.session;
    final controller = session.controller;
    final texts = controller.texts;
    final classes = controller.isModelLoaded
        ? (controller.model.classes.keys.toList()..sort())
        : const <String>[];
    // Each part of the bar is graded (UI authorization): hidden under
    // `none`, inert below `full`. The search button stands for the whole
    // bar: without it there is nothing to search with.
    final grade = texts.auth('search.searchButton');
    if (!grade.isVisible) return const SizedBox.shrink();
    final textGrade = texts.auth('search.textField');
    final sectionGrade = texts.auth('search.sectionIdField');
    final classGrade = texts.auth('search.classSelect');
    final kindGrade = texts.auth('search.kindSelect');
    final stateGrade = texts.auth('search.stateSelect');
    final previousGrade = texts.auth('search.previousHitIconButton');
    final nextGrade = texts.auth('search.nextHitIconButton');
    Widget toggle(
      TomAuthState chip,
      String key,
      String label,
      String tip,
      bool on,
      void Function(bool) set,
    ) => !chip.isVisible
        ? const SizedBox.shrink()
        : Tooltip(
            message: tip,
            child: FilterChip(
              key: ValueKey(key),
              label: Text(label),
              selected: on,
              onSelected: chip.isInteractive
                  ? (v) => setState(() => set(v))
                  : null,
              visualDensity: VisualDensity.compact,
            ),
          );
    return Material(
      key: const ValueKey('spec-search-bar'),
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (textGrade.isVisible)
                  SizedBox(
                    width: 220,
                    child: TextField(
                      key: const ValueKey('search-text'),
                      controller: _text,
                      enabled: textGrade.isInteractive,
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: texts.text('search.textField.label'),
                        border: const OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => unawaited(search()),
                    ),
                  ),
                toggle(
                  texts.auth('search.caseChip'),
                  'search-case',
                  texts.text('search.caseChip.label'),
                  texts.text('search.caseChip.tooltip'),
                  _caseInsensitive,
                  (v) => _caseInsensitive = v,
                ),
                toggle(
                  texts.auth('search.patternChip'),
                  'search-regex',
                  texts.text('search.patternChip.label'),
                  texts.text('search.patternChip.tooltip'),
                  _regex,
                  (v) => _regex = v,
                ),
                if (sectionGrade.isVisible)
                  SizedBox(
                    width: 160,
                    child: TextField(
                      key: const ValueKey('search-section'),
                      controller: _sectionId,
                      enabled: sectionGrade.isInteractive,
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: texts.text('search.sectionIdField.label'),
                        border: const OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => unawaited(search()),
                    ),
                  ),
                toggle(
                  texts.auth('search.prefixChip'),
                  'search-prefix',
                  texts.text('search.prefixChip.label'),
                  texts.text('search.prefixChip.tooltip'),
                  _prefix,
                  (v) => _prefix = v,
                ),
                if (classGrade.isVisible)
                  DropdownButton<String?>(
                    key: const ValueKey('search-class'),
                    value: _className,
                    isDense: true,
                    hint: Text(texts.text('search.classSelect.hint')),
                    items: [
                      DropdownMenuItem(
                        child: Text(texts.text('search.anyClassOption.label')),
                      ),
                      for (final c in classes)
                        DropdownMenuItem(value: c, child: Text(c)),
                    ],
                    onChanged: classGrade.isInteractive
                        ? (v) => setState(() => _className = v)
                        : null,
                  ),
                if (kindGrade.isVisible)
                  DropdownButton<SpecNodeKind?>(
                    key: const ValueKey('search-kind'),
                    value: _kind,
                    isDense: true,
                    hint: Text(texts.text('search.kindSelect.hint')),
                    items: [
                      DropdownMenuItem(
                        child: Text(texts.text('search.anyKindOption.label')),
                      ),
                      for (final k in SpecNodeKind.values)
                        DropdownMenuItem(value: k, child: Text(k.name)),
                    ],
                    onChanged: kindGrade.isInteractive
                        ? (v) => setState(() => _kind = v)
                        : null,
                  ),
                if (stateGrade.isVisible)
                  DropdownButton<SpecStateFilter?>(
                    key: const ValueKey('search-state'),
                    value: _state,
                    isDense: true,
                    hint: Text(texts.text('search.stateSelect.hint')),
                    items: [
                      DropdownMenuItem(
                        child: Text(texts.text('search.anyStateOption.label')),
                      ),
                      DropdownMenuItem(
                        value: SpecStateFilter.empty,
                        child: Text(texts.text('search.emptyOption.label')),
                      ),
                      DropdownMenuItem(
                        value: SpecStateFilter.nonEmpty,
                        child: Text(texts.text('search.filledOption.label')),
                      ),
                    ],
                    onChanged: stateGrade.isInteractive
                        ? (v) => setState(() => _state = v)
                        : null,
                  ),
                FilledButton.icon(
                  key: const ValueKey('search-run'),
                  onPressed: grade.isInteractive
                      ? () => unawaited(search())
                      : null,
                  icon: const Icon(Icons.search, size: 16),
                  label: Text(texts.text('search.searchButton.label')),
                ),
              ],
            ),
            if (_searched)
              Row(
                children: [
                  Text(
                    _error ??
                        (_hits.isEmpty
                            ? texts.text('search.noHitMessage.text')
                            : _more
                            ? texts.text(
                                'search.moreHitsMessage.text',
                                params: {'at': _at + 1, 'count': _hits.length},
                              )
                            : texts.text(
                                'search.hitMessage.text',
                                params: {'at': _at + 1, 'count': _hits.length},
                              )),
                    key: const ValueKey('search-count'),
                    style: theme.textTheme.bodySmall,
                  ),
                  if (previousGrade.isVisible)
                    IconButton(
                      key: const ValueKey('search-previous'),
                      tooltip: texts.text(
                        'search.previousHitIconButton.tooltip',
                      ),
                      icon: const Icon(Icons.keyboard_arrow_up),
                      onPressed: _hits.isEmpty || !previousGrade.isInteractive
                          ? null
                          : () => unawaited(go(_at - 1)),
                    ),
                  if (nextGrade.isVisible)
                    IconButton(
                      key: const ValueKey('search-next'),
                      tooltip: texts.text('search.nextHitIconButton.tooltip'),
                      icon: const Icon(Icons.keyboard_arrow_down),
                      onPressed: _hits.isEmpty || !nextGrade.isInteractive
                          ? null
                          : () => unawaited(go(_at + 1)),
                    ),
                  if (_at >= 0 && _at < _hits.length)
                    Expanded(
                      child: Text(
                        _hits[_at].headline == null
                            ? _hits[_at].path
                            : texts.text(
                                'search.hitText.label',
                                params: {
                                  'headline': _hits[_at].headline,
                                  'path': _hits[_at].path,
                                },
                              ),
                        key: const ValueKey('search-hit'),
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
