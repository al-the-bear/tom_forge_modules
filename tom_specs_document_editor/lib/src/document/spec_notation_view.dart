import 'package:material_ui/material_ui.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'spec_markdown.dart';

// The reader's modes, which a host keeps in its preferences.
export 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show NotationReadingChoice, NotationReadingMode, NotationReadingModes;

/// Whether [text] holds an element of the reading notation (a fenced div, a
/// bracketed span or a citation shape), by the runtime's scanner.
bool hasReadingNotation(String text) {
  // A cheap test first: most values hold none of the notation's characters.
  if (!text.contains(':::') &&
      !text.contains(']{') &&
      !text.contains('(->') &&
      !text.contains('(<-') &&
      !text.contains('(<~')) {
    return false;
  }
  return scanNotation(text).elements.isNotEmpty;
}

/// The reading modes the notation is shown in below this widget
/// (`tom_specs_editor_specification.md` §13): the document tree provides the
/// controller's `readingModes`; without a scope
/// every kind takes its default.
class SpecReadingScope extends InheritedWidget {
  /// Provides [modes] to [child].
  const SpecReadingScope({
    super.key,
    required this.modes,
    required super.child,
  });

  /// The reader's modes.
  final NotationReadingModes modes;

  /// The modes of the nearest scope, or the defaults.
  static NotationReadingModes of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SpecReadingScope>()?.modes ??
      const NotationReadingModes();

  @override
  bool updateShouldNotify(SpecReadingScope oldWidget) =>
      oldWidget.modes != modes;
}

/// A value holding the reading notation, read (`tom_specs_editor_specification.md`
/// §13): each div, span and citation in the mode [SpecReadingScope] gives its
/// kind, the rest as [SpecMarkdown] renders it.
///
/// - a div `shown` is its content without the fences; `collapsed` one line
///   `▸ <kind> — <first line>` that opens on a tap; `compact` its content in a
///   smaller type;
/// - a span or citation `shown` is its text without the markers; `dimmed` its
///   text muted; `compact` smaller; `marker` a superscript `†` with the kind
///   and text on hover, opened in place on a tap;
/// - an unknown kind is shown; an unclosed div is closed at the end of the
///   value.
///
/// The scan is the runtime's ([scanNotation]); the view never changes the
/// text. A text segment needing the rich renderer (a table, a code fence, an
/// image, math) is shown with its marked text as prose.
class SpecNotationView extends StatefulWidget {
  /// The read view of [source].
  const SpecNotationView(
    this.source, {
    super.key,
    this.style,
    this.muted = false,
  });

  /// The value's text.
  final String source;

  /// Base text style; falls back to the ambient body style.
  final TextStyle? style;

  /// Whether to render in the muted colour (help text).
  final bool muted;

  @override
  State<SpecNotationView> createState() => _SpecNotationViewState();
}

class _SpecNotationViewState extends State<SpecNotationView> {
  /// The collapsed divs and markers opened, by their start offset.
  final Set<int> _opened = {};

  @override
  void didUpdateWidget(SpecNotationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) _opened.clear();
  }

  void _toggle(int start) => setState(() {
    if (!_opened.remove(start)) _opened.add(start);
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base =
        (widget.style ?? theme.textTheme.bodyMedium ?? const TextStyle())
            .copyWith(
              color: widget.muted ? theme.colorScheme.onSurfaceVariant : null,
            );
    final reader = _Reader(
      text: widget.source,
      modes: SpecReadingScope.of(context),
      opened: _opened,
      toggle: _toggle,
      muted: theme.colorScheme.onSurfaceVariant,
      accent: theme.colorScheme.primary,
    );
    final scan = scanNotation(widget.source);
    return _column(reader.blocks(scan.elements, 0, widget.source.length, base));
  }
}

Widget _column(List<Widget> children) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  mainAxisSize: MainAxisSize.min,
  children: children,
);

/// Renders ranges of [text] with their scanned elements.
class _Reader {
  _Reader({
    required this.text,
    required this.modes,
    required this.opened,
    required this.toggle,
    required this.muted,
    required this.accent,
  });

  final String text;
  final NotationReadingModes modes;
  final Set<int> opened;
  final void Function(int start) toggle;
  final Color muted;
  final Color accent;

  /// The blocks of `[from, to)`: the divs among [elements] as blocks, the text
  /// between them as lines.
  List<Widget> blocks(
    List<NotationElement> elements,
    int from,
    int to,
    TextStyle base,
  ) {
    final out = <Widget>[];
    var cursor = from;
    var inline = <NotationElement>[];
    void flush(int end) {
      out.addAll(_segment(inline, cursor, end, base));
      inline = [];
    }

    for (final e in elements) {
      if (e.start < from || e.end > to) continue;
      if (e.type != NotationElementType.div) {
        inline.add(e);
        continue;
      }
      flush(e.start);
      out.add(_div(e, base));
      cursor = e.end;
    }
    flush(to);
    return out;
  }

  Widget _div(NotationElement e, TextStyle base) {
    final mode = modes.modeOfElement(e);
    switch (mode) {
      case NotationReadingMode.collapsed:
        final open = opened.contains(e.start);
        final first = text
            .substring(e.contentStart, e.contentEnd)
            .trim()
            .split('\n')
            .first;
        final row = InkWell(
          key: ValueKey('notation-toggle-${e.start}'),
          onTap: () => toggle(e.start),
          child: Text(
            '${open ? '▾' : '▸'} ${e.kind ?? ''} — $first',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: base.copyWith(color: muted),
          ),
        );
        if (!open) return row;
        return _column([
          row,
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: _column(
              blocks(e.children, e.contentStart, e.contentEnd, base),
            ),
          ),
        ]);
      case NotationReadingMode.compact:
        return _column(
          blocks(e.children, e.contentStart, e.contentEnd, _smaller(base)),
        );
      case NotationReadingMode.shown ||
          NotationReadingMode.marker ||
          NotationReadingMode.dimmed:
        return _column(blocks(e.children, e.contentStart, e.contentEnd, base));
    }
  }

  /// The text of `[from, to)` with the inline [elements] in it: rich Markdown
  /// through [SpecMarkdown], else line by line.
  List<Widget> _segment(
    List<NotationElement> elements,
    int from,
    int to,
    TextStyle base,
  ) {
    if (from >= to) return const [];
    if (isRichMarkdown(text.substring(from, to))) {
      return [
        SpecMarkdown.plain(_prose(elements, from, to).trim(), style: base),
      ];
    }
    final out = <Widget>[];
    for (final (start, end) in _lineGroups(elements, from, to)) {
      out.add(_lineGroup(elements, start, end, base));
    }
    // The text around a div starts and ends with its line breaks.
    while (out.isNotEmpty && out.first is SizedBox) {
      out.removeAt(0);
    }
    while (out.isNotEmpty && out.last is SizedBox) {
      out.removeLast();
    }
    return out;
  }

  /// The lines of `[from, to)`, lines joined where an element spans them so
  /// that no element crosses a group's end.
  List<(int, int)> _lineGroups(
    List<NotationElement> elements,
    int from,
    int to,
  ) {
    final groups = <(int, int)>[];
    var start = from;
    var at = from;
    while (at <= to) {
      final nl = text.indexOf('\n', at);
      final end = nl < 0 || nl > to ? to : nl;
      final crossing = elements.any((e) => e.start < end && e.end > end);
      if (!crossing || end == to) {
        groups.add((start, end));
        start = end + 1;
      }
      at = end + 1;
    }
    return groups;
  }

  Widget _lineGroup(
    List<NotationElement> elements,
    int start,
    int end,
    TextStyle base,
  ) {
    final line = text.substring(start, end);
    if (line.trim().isEmpty) return const SizedBox(height: 6);
    final heading = RegExp(r'^(#{1,6})\s+').firstMatch(line);
    if (heading != null) {
      final level = heading.group(1)!.length;
      final style = base.copyWith(
        fontSize: (base.fontSize ?? 14) + (7 - level) * 1.5,
        fontWeight: FontWeight.bold,
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text.rich(
          TextSpan(
            children: _inline(elements, start + heading.end, end, style),
          ),
        ),
      );
    }
    final bullet = RegExp(r'^\s*[-*]\s+').firstMatch(line);
    if (bullet != null) {
      return Padding(
        padding: const EdgeInsets.only(left: 8, top: 1, bottom: 1),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '• ', style: base),
              ..._inline(elements, start + bullet.end, end, base),
            ],
          ),
        ),
      );
    }
    return Text.rich(TextSpan(children: _inline(elements, start, end, base)));
  }

  /// The inline spans of `[from, to)`: the text between [elements] with its
  /// bold, italic and code spans, each element in its mode.
  List<InlineSpan> _inline(
    List<NotationElement> elements,
    int from,
    int to,
    TextStyle style,
  ) {
    final out = <InlineSpan>[];
    var cursor = from;
    void plain(int end) {
      if (end > cursor) {
        out.addAll(specMarkdownInlineSpans(text.substring(cursor, end), style));
      }
    }

    for (final e in elements) {
      if (e.start < from || e.end > to || e.start < cursor) continue;
      plain(e.start);
      out.addAll(_element(e, style));
      cursor = e.end;
    }
    plain(to);
    return out;
  }

  List<InlineSpan> _element(NotationElement e, TextStyle style) {
    List<InlineSpan> content(TextStyle s) =>
        _inline(e.children, e.contentStart, e.contentEnd, s);
    switch (modes.modeOfElement(e)) {
      case NotationReadingMode.dimmed:
        return content(style.copyWith(color: muted));
      case NotationReadingMode.compact:
        return content(_smaller(style));
      case NotationReadingMode.marker:
        final open = opened.contains(e.start);
        return [
          if (open) ...content(style.copyWith(color: muted)),
          WidgetSpan(
            alignment: PlaceholderAlignment.top,
            child: Tooltip(
              message:
                  '${e.kind ?? ''}: ${_prose(e.children, e.contentStart, e.contentEnd)}',
              child: GestureDetector(
                key: ValueKey('notation-marker-${e.start}'),
                onTap: () => toggle(e.start),
                child: Text(
                  '†',
                  style: _smaller(style).copyWith(color: accent),
                ),
              ),
            ),
          ),
        ];
      case NotationReadingMode.shown || NotationReadingMode.collapsed:
        return content(style);
    }
  }

  /// The text of `[from, to)` with every element in it replaced by its
  /// content: the marked text as prose, the markers gone.
  String _prose(List<NotationElement> elements, int from, int to) {
    final out = StringBuffer();
    var cursor = from;
    for (final e in elements) {
      if (e.start < cursor || e.end > to) continue;
      out
        ..write(text.substring(cursor, e.start))
        ..write(_prose(e.children, e.contentStart, e.contentEnd));
      cursor = e.end;
    }
    out.write(text.substring(cursor, to));
    return out.toString();
  }

  static TextStyle _smaller(TextStyle style) =>
      style.copyWith(fontSize: (style.fontSize ?? 14) * 0.85);
}
