// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/material.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import 'spec_reading.dart';

/// The width of the reading column.
const kSpecReadingColumnWidth = 820.0;

/// The reading view of a document (`tom_specs_editor_specification.md`
/// §23.5): its options above the MD Browser component, whose toolbar (back,
/// forward, edit mode, track changes, accept and reject all) and team bar
/// (the round, the members' legend and filter, what is left to decide) show
/// with it.
class SpecReadingView extends StatelessWidget {
  /// The view of [reading].
  const SpecReadingView({super.key, required this.reading});

  /// The reading view's controller.
  final SpecReadingController reading;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: reading,
    builder: (context, _) {
      final options = reading.options;
      Widget view = MdBrowserView(controller: reading.browser);
      if (options.readingColumn) {
        view = Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: kSpecReadingColumnWidth,
            ),
            child: view,
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SpecReadingOptionsBar(reading: reading),
          Align(
            alignment: Alignment.centerLeft,
            child: MdBrowserToolbar(controller: reading.browser),
          ),
          MdTeamReviewBar(controller: reading.browser),
          Expanded(
            child: MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(options.fontScale)),
              child: view,
            ),
          ),
        ],
      );
    },
  );
}

/// The reading view's options (§23.5): empty sections, review annotations,
/// secondary prose, the reading column and the font size. They change what
/// is shown, never the document.
class SpecReadingOptionsBar extends StatelessWidget {
  /// The bar of [reading].
  const SpecReadingOptionsBar({super.key, required this.reading});

  /// The reading view's controller.
  final SpecReadingController reading;

  @override
  Widget build(BuildContext context) {
    final o = reading.options;
    final theme = Theme.of(context);
    void set(SpecReadingOptions next) => reading.options = next;
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Wrap(
          spacing: 6,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilterChip(
              key: const ValueKey('reading-empty'),
              label: const Text('Empty sections'),
              selected: o.showEmpty,
              onSelected: (v) => set(o.copyWith(showEmpty: v)),
            ),
            FilterChip(
              key: const ValueKey('reading-annotations'),
              label: const Text('Review annotations'),
              selected: o.showAnnotations,
              onSelected: (v) => set(o.copyWith(showAnnotations: v)),
            ),
            DropdownButton<SpecSecondaryProse>(
              key: const ValueKey('reading-secondary'),
              value: o.secondary,
              isDense: true,
              items: const [
                DropdownMenuItem(
                  value: SpecSecondaryProse.shown,
                  child: Text('Secondary prose shown'),
                ),
                DropdownMenuItem(
                  value: SpecSecondaryProse.unmarked,
                  child: Text('Secondary prose unmarked'),
                ),
                DropdownMenuItem(
                  value: SpecSecondaryProse.hidden,
                  child: Text('Secondary prose hidden'),
                ),
              ],
              onChanged: (v) => set(o.copyWith(secondary: v)),
            ),
            FilterChip(
              key: const ValueKey('reading-column'),
              label: const Text('Reading column'),
              selected: o.readingColumn,
              onSelected: (v) => set(o.copyWith(readingColumn: v)),
            ),
            IconButton(
              key: const ValueKey('reading-smaller'),
              tooltip: 'Smaller text',
              icon: const Icon(Icons.text_decrease),
              onPressed: o.fontScale <= 0.7
                  ? null
                  : () => set(o.copyWith(fontScale: o.fontScale - 0.1)),
            ),
            IconButton(
              key: const ValueKey('reading-larger'),
              tooltip: 'Larger text',
              icon: const Icon(Icons.text_increase),
              onPressed: o.fontScale >= 1.8
                  ? null
                  : () => set(o.copyWith(fontScale: o.fontScale + 0.1)),
            ),
            if (!o.editable)
              Text(
                'Read only while annotations or secondary prose are hidden',
                key: const ValueKey('reading-read-only'),
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }
}
