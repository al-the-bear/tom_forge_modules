// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:material_ui/material_ui.dart';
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

/// The reading view's options (`tom_specs_editor_specification.md` §23.5): empty sections, review annotations,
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
    final texts = reading.controller.texts;
    void set(SpecReadingOptions next) => reading.options = next;
    // The options change what is shown, never the document: each is graded
    // on its own (hidden under `none`, inert below `full`).
    final empty = texts.auth('reading.emptySectionsChip');
    final annotations = texts.auth('reading.annotationsChip');
    final secondary = texts.auth('reading.secondarySelect');
    final column = texts.auth('reading.columnChip');
    final smaller = texts.auth('reading.smallerTextIconButton');
    final larger = texts.auth('reading.largerTextIconButton');
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Wrap(
          spacing: 6,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (empty.isVisible)
              FilterChip(
                key: const ValueKey('reading-empty'),
                label: Text(texts.text('reading.emptySectionsChip.label')),
                selected: o.showEmpty,
                onSelected: empty.isInteractive
                    ? (v) => set(o.copyWith(showEmpty: v))
                    : null,
              ),
            if (annotations.isVisible)
              FilterChip(
                key: const ValueKey('reading-annotations'),
                label: Text(texts.text('reading.annotationsChip.label')),
                selected: o.showAnnotations,
                onSelected: annotations.isInteractive
                    ? (v) => set(o.copyWith(showAnnotations: v))
                    : null,
              ),
            if (secondary.isVisible)
              DropdownButton<SpecSecondaryProse>(
                key: const ValueKey('reading-secondary'),
                value: o.secondary,
                isDense: true,
                items: [
                  DropdownMenuItem(
                    value: SpecSecondaryProse.shown,
                    child: Text(texts.text('reading.shownOption.label')),
                  ),
                  DropdownMenuItem(
                    value: SpecSecondaryProse.unmarked,
                    child: Text(texts.text('reading.unmarkedOption.label')),
                  ),
                  DropdownMenuItem(
                    value: SpecSecondaryProse.hidden,
                    child: Text(texts.text('reading.hiddenOption.label')),
                  ),
                ],
                onChanged: secondary.isInteractive
                    ? (v) => set(o.copyWith(secondary: v))
                    : null,
              ),
            if (column.isVisible)
              FilterChip(
                key: const ValueKey('reading-column'),
                label: Text(texts.text('reading.columnChip.label')),
                selected: o.readingColumn,
                onSelected: column.isInteractive
                    ? (v) => set(o.copyWith(readingColumn: v))
                    : null,
              ),
            if (smaller.isVisible)
              IconButton(
                key: const ValueKey('reading-smaller'),
                tooltip: texts.text('reading.smallerTextIconButton.tooltip'),
                icon: const Icon(Icons.text_decrease),
                onPressed: o.fontScale <= 0.7 || !smaller.isInteractive
                    ? null
                    : () => set(o.copyWith(fontScale: o.fontScale - 0.1)),
              ),
            if (larger.isVisible)
              IconButton(
                key: const ValueKey('reading-larger'),
                tooltip: texts.text('reading.largerTextIconButton.tooltip'),
                icon: const Icon(Icons.text_increase),
                onPressed: o.fontScale >= 1.8 || !larger.isInteractive
                    ? null
                    : () => set(o.copyWith(fontScale: o.fontScale + 0.1)),
              ),
            if (!o.editable)
              Text(
                texts.text('reading.readOnlyNoticeMessage.text'),
                key: const ValueKey('reading-read-only'),
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }
}
