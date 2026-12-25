import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeDimensions, ForgeNotPermitted;

import 'area_layout_texts.dart';
import 'separator.dart';

/// One view of a harmonium: a section that opens and closes.
@immutable
class TomHarmoniumSection {
  const TomHarmoniumSection({
    required this.id,
    required this.title,
    required this.builder,
    this.icon,
  });

  /// Unique within its harmonium: the remembered layout is keyed by it.
  final String id;

  /// The section's title, worded by whoever contributes it.
  final String Function() title;

  final IconData? icon;
  final WidgetBuilder builder;
}

/// Which sections of a harmonium are open and pinned, and the shares the
/// user gave the open ones: part of the panel's remembered layout.
///
/// Opening a section closes the others that are not pinned; pinned and open
/// sections share the space by their [shares] (1 when none was given).
@immutable
class TomHarmoniumLayout {
  const TomHarmoniumLayout({
    this.open = const {},
    this.pinned = const {},
    this.shares = const {},
  });

  /// The open sections' ids.
  final Set<String> open;

  /// The pinned sections' ids; a pinned section stays open when another
  /// opens.
  final Set<String> pinned;

  /// The open sections' shares of the space, by id.
  final Map<String, double> shares;

  /// The layout a harmonium of [sectionIds] starts with: the first section
  /// open.
  factory TomHarmoniumLayout.initial(List<String> sectionIds) =>
      TomHarmoniumLayout(
        open: sectionIds.isEmpty ? const {} : {sectionIds.first},
      );

  /// [id] opened (the unpinned others closed), or closed when it is open.
  TomHarmoniumLayout toggled(String id) => open.contains(id)
      ? TomHarmoniumLayout(
          open: {...open}..remove(id),
          pinned: pinned,
          shares: shares,
        )
      : TomHarmoniumLayout(
          open: {
            id,
            for (final other in open)
              if (pinned.contains(other)) other,
          },
          pinned: pinned,
          shares: shares,
        );

  /// [id] pinned (and opened), or unpinned when it is pinned.
  TomHarmoniumLayout pinToggled(String id) => pinned.contains(id)
      ? TomHarmoniumLayout(
          open: open,
          pinned: {...pinned}..remove(id),
          shares: shares,
        )
      : TomHarmoniumLayout(
          open: {...open, id},
          pinned: {...pinned, id},
          shares: shares,
        );

  /// The share of [id] (1 when none was given).
  double shareOf(String id) => shares[id] ?? 1;

  /// [delta] of the share moved from [second] to [first] (each kept above a
  /// tenth of their sum).
  TomHarmoniumLayout shareMoved(String first, String second, double delta) {
    final a = shareOf(first);
    final b = shareOf(second);
    final sum = a + b;
    final min = sum / 10;
    final next = (a + delta).clamp(min, sum - min).toDouble();
    return TomHarmoniumLayout(
      open: open,
      pinned: pinned,
      shares: {...shares, first: next, second: sum - next},
    );
  }

  Map<String, Object?> toJson() => {
    'open': open.toList()..sort(),
    'pinned': pinned.toList()..sort(),
    'shares': {
      for (final entry in shares.entries)
        entry.key: double.parse(entry.value.toStringAsFixed(4)),
    },
  };

  /// Reads what [toJson] wrote; null for anything that is not one.
  static TomHarmoniumLayout? fromJson(Object? json) {
    if (json is! Map) return null;
    Set<String> ids(Object? list) => {
      if (list is List)
        for (final id in list)
          if (id is String) id,
    };
    final shares = json['shares'];
    return TomHarmoniumLayout(
      open: ids(json['open']),
      pinned: ids(json['pinned']),
      shares: {
        if (shares is Map)
          for (final entry in shares.entries)
            if (entry.key is String && entry.value is num && entry.value > 0)
              entry.key as String: (entry.value as num).toDouble(),
      },
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TomHarmoniumLayout &&
      setEquals(other.open, open) &&
      setEquals(other.pinned, pinned) &&
      mapEquals(other.shares, shares);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(open),
    Object.hashAllUnordered(pinned),
    Object.hashAllUnordered(shares.entries.map((e) => (e.key, e.value))),
  );
}

/// A stack of collapsible sections — Forge's accordion, D4's harmonium: in a
/// side panel ([Axis.vertical]) the sections stack, a collapsed one keeping
/// its header; in the bottom panel ([Axis.horizontal]) they sit side by side,
/// a collapsed one shrinking to a narrow strip with its title written
/// vertically. Opening one closes the others unless they are pinned; the
/// open ones share the space with draggable separators between them.
///
/// Every change goes to [onChanged]; the widget keeps no layout of its own.
class TomHarmonium extends StatelessWidget {
  const TomHarmonium({
    super.key,
    required this.sections,
    required this.layout,
    required this.onChanged,
    this.axis = Axis.vertical,
  });

  final List<TomHarmoniumSection> sections;
  final TomHarmoniumLayout layout;
  final ValueChanged<TomHarmoniumLayout> onChanged;
  final Axis axis;

  /// The width of a collapsed section's strip in a horizontal harmonium.
  static const double stripExtent = 28;

  /// The keys of the harmonium's parts, for hosts and tests.
  static Key headerKey(String sectionId) =>
      ValueKey('tom.harmonium.header.$sectionId');
  static Key pinKey(String sectionId) =>
      ValueKey('tom.harmonium.pin.$sectionId');
  static Key bodyKey(String sectionId) =>
      ValueKey('tom.harmonium.body.$sectionId');
  static Key separatorKey(String sectionId) =>
      ValueKey('tom.harmonium.separator.$sectionId');

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final vertical = axis == Axis.vertical;
      final extent = vertical ? constraints.maxHeight : constraints.maxWidth;
      final open = [
        for (final section in sections)
          if (layout.open.contains(section.id)) section.id,
      ];
      final totalShare = open.fold<double>(
        0,
        (sum, id) => sum + layout.shareOf(id),
      );
      final children = <Widget>[];
      for (var i = 0; i < sections.length; i++) {
        final section = sections[i];
        final isOpen = layout.open.contains(section.id);
        if (!isOpen) {
          children.add(
            vertical
                ? _Header(
                    section: section,
                    layout: layout,
                    onChanged: onChanged,
                  )
                : _Strip(
                    section: section,
                    onTap: () => onChanged(layout.toggled(section.id)),
                  ),
          );
          continue;
        }
        final body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(section: section, layout: layout, onChanged: onChanged),
            Expanded(
              child: KeyedSubtree(
                key: bodyKey(section.id),
                child: Builder(builder: section.builder),
              ),
            ),
          ],
        );
        children.add(
          Expanded(
            // Flex is an integer; a thousand steps per unit of share is finer
            // than a pixel at any panel size.
            flex: (layout.shareOf(section.id) * 1000).round().clamp(1, 1 << 30),
            child: body,
          ),
        );
        final nextOpen = open.indexOf(section.id) + 1;
        if (nextOpen < open.length) {
          final next = open[nextOpen];
          children.add(
            TomAreaSeparator(
              key: separatorKey(section.id),
              direction: vertical ? Axis.horizontal : Axis.vertical,
              onDrag: (delta) {
                if (extent <= 0 || totalShare <= 0) return;
                onChanged(
                  layout.shareMoved(
                    section.id,
                    next,
                    delta / extent * totalShare,
                  ),
                );
              },
            ),
          );
        }
      }
      // With nothing open the sections' headers still fill the panel from its
      // start, the rest left empty.
      if (open.isEmpty) children.add(const Spacer());
      return vertical
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            );
    },
  );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.section,
    required this.layout,
    required this.onChanged,
  });

  final TomHarmoniumSection section;
  final TomHarmoniumLayout layout;
  final ValueChanged<TomHarmoniumLayout> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final open = layout.open.contains(section.id);
    final pinned = layout.pinned.contains(section.id);
    final texts = TomAreaLayoutTexts.textScope;
    final pinGrade = texts.auth('actions.pinSectionAction');
    return SizedBox(
      height: ForgeDimensions.sectionHeaderHeight,
      child: Material(
        color: theme.colorScheme.surfaceContainerLow,
        child: InkWell(
          key: TomHarmonium.headerKey(section.id),
          onTap: () => onChanged(layout.toggled(section.id)),
          child: Row(
            children: [
              Icon(
                open ? Icons.expand_more : Icons.chevron_right,
                size: ForgeDimensions.iconToolbar,
              ),
              if (section.icon != null) ...[
                const SizedBox(width: 4),
                Icon(section.icon, size: ForgeDimensions.iconToolbar),
              ],
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  section.title(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge,
                ),
              ),
              if (pinGrade.isVisible)
                ForgeNotPermitted.grade(
                  grade: pinGrade,
                  child: IconButton(
                    key: TomHarmonium.pinKey(section.id),
                    tooltip: texts.text('actions.pinSectionAction.label'),
                    isSelected: pinned,
                    iconSize: ForgeDimensions.iconToolbar,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.push_pin_outlined),
                    selectedIcon: const Icon(Icons.push_pin),
                    onPressed: pinGrade.isInteractive
                        ? () => onChanged(layout.pinToggled(section.id))
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Strip extends StatelessWidget {
  const _Strip({required this.section, required this.onTap});

  final TomHarmoniumSection section;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: TomHarmonium.stripExtent,
      child: Material(
        color: theme.colorScheme.surfaceContainerLow,
        child: InkWell(
          key: TomHarmonium.headerKey(section.id),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: RotatedBox(
              quarterTurns: 3,
              child: Text(
                section.title(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: theme.textTheme.labelLarge,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
