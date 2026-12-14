// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_spec_engine/scripting.dart' show DocSearchMatch;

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
    final hits = <DocSearchMatch>[];
    String? error;
    try {
      var page = await session.search.search(_query(), pageSize: 100);
      hits.addAll(page.matches);
      while (!page.done && hits.length < kSpecSearchMaxHits) {
        page = await session.search.next(page.cursorId, pageSize: 100);
        hits.addAll(page.matches);
      }
    } on Object catch (e) {
      error = '$e';
    }
    if (!mounted) return;
    specsDocumentEditorTrail('search: ${hits.length} hit(s)');
    setState(() {
      _hits = hits;
      _error = error;
      _searched = true;
      _at = -1;
    });
    if (hits.isNotEmpty) await go(0);
  }

  /// Reveals hit [index].
  Future<void> go(int index) async {
    if (_hits.isEmpty) return;
    final at = index % _hits.length;
    setState(() => _at = at < 0 ? at + _hits.length : at);
    await widget.session.reveal(_hits[_at].path);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = widget.session;
    final controller = session.controller;
    final classes = controller.isModelLoaded
        ? (controller.model.classes.keys.toList()..sort())
        : const <String>[];
    Widget toggle(
      String key,
      String label,
      String tip,
      bool on,
      void Function(bool) set,
    ) => Tooltip(
      message: tip,
      child: FilterChip(
        key: ValueKey(key),
        label: Text(label),
        selected: on,
        onSelected: (v) => setState(() => set(v)),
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
                SizedBox(
                  width: 220,
                  child: TextField(
                    key: const ValueKey('search-text'),
                    controller: _text,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Text',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => unawaited(search()),
                  ),
                ),
                toggle(
                  'search-case',
                  'Aa',
                  'Case-insensitive',
                  _caseInsensitive,
                  (v) => _caseInsensitive = v,
                ),
                toggle(
                  'search-regex',
                  '.*',
                  'A text pattern',
                  _regex,
                  (v) => _regex = v,
                ),
                SizedBox(
                  width: 160,
                  child: TextField(
                    key: const ValueKey('search-section'),
                    controller: _sectionId,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Section id',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => unawaited(search()),
                  ),
                ),
                toggle(
                  'search-prefix',
                  'prefix',
                  'The section id as a prefix',
                  _prefix,
                  (v) => _prefix = v,
                ),
                DropdownButton<String?>(
                  key: const ValueKey('search-class'),
                  value: _className,
                  isDense: true,
                  hint: const Text('Any class'),
                  items: [
                    const DropdownMenuItem(child: Text('Any class')),
                    for (final c in classes)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) => setState(() => _className = v),
                ),
                DropdownButton<SpecNodeKind?>(
                  key: const ValueKey('search-kind'),
                  value: _kind,
                  isDense: true,
                  hint: const Text('Any kind'),
                  items: [
                    const DropdownMenuItem(child: Text('Any kind')),
                    for (final k in SpecNodeKind.values)
                      DropdownMenuItem(value: k, child: Text(k.name)),
                  ],
                  onChanged: (v) => setState(() => _kind = v),
                ),
                DropdownButton<SpecStateFilter?>(
                  key: const ValueKey('search-state'),
                  value: _state,
                  isDense: true,
                  hint: const Text('Empty or filled'),
                  items: const [
                    DropdownMenuItem(child: Text('Empty or filled')),
                    DropdownMenuItem(
                      value: SpecStateFilter.empty,
                      child: Text('Empty'),
                    ),
                    DropdownMenuItem(
                      value: SpecStateFilter.nonEmpty,
                      child: Text('Filled'),
                    ),
                  ],
                  onChanged: (v) => setState(() => _state = v),
                ),
                FilledButton.icon(
                  key: const ValueKey('search-run'),
                  onPressed: () => unawaited(search()),
                  icon: const Icon(Icons.search, size: 16),
                  label: const Text('Search'),
                ),
              ],
            ),
            if (_searched)
              Row(
                children: [
                  Text(
                    _error ??
                        (_hits.isEmpty
                            ? 'No hit'
                            : '${_at + 1} of ${_hits.length}'
                                  '${_hits.length >= kSpecSearchMaxHits ? '+' : ''}'),
                    key: const ValueKey('search-count'),
                    style: theme.textTheme.bodySmall,
                  ),
                  IconButton(
                    key: const ValueKey('search-previous'),
                    tooltip: 'Previous hit',
                    icon: const Icon(Icons.keyboard_arrow_up),
                    onPressed: _hits.isEmpty
                        ? null
                        : () => unawaited(go(_at - 1)),
                  ),
                  IconButton(
                    key: const ValueKey('search-next'),
                    tooltip: 'Next hit',
                    icon: const Icon(Icons.keyboard_arrow_down),
                    onPressed: _hits.isEmpty
                        ? null
                        : () => unawaited(go(_at + 1)),
                  ),
                  if (_at >= 0 && _at < _hits.length)
                    Expanded(
                      child: Text(
                        _hits[_at].headline == null
                            ? _hits[_at].path
                            : '${_hits[_at].headline} — ${_hits[_at].path}',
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
