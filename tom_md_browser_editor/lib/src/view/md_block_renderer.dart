// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;

import '../md_browser_texts.dart';
import '../mermaid/mermaid_view.dart';
import '../model/md_browser_document.dart';
import '../model/md_browser_syntaxes.dart';
import '../model/md_search_highlight.dart';
import 'md_browser_style.dart';
import 'md_review_actions.dart';

import 'package:tom_ui_support/tom_ui_support.dart';

/// Builds the widget for an image of the document ([src] as written, [alt]
/// its text); null: the component shows the alt text.
typedef MdBrowserImageBuilder = Widget? Function(
  BuildContext context,
  String src,
  String? alt,
);

/// What was rendered, entry by entry, in document order: the component's
/// own account of what it shows, compared with the MD Browser page's
/// rendering of the same document by the tests.
class MdRenderLog {
  /// The entries: kind first, then its facts.
  final entries = <List<Object?>>[];

  /// Adds an entry.
  void add(List<Object?> entry) => entries.add(entry);
}

/// What rendering a block needs.
class MdRenderContext {
  /// A context.
  const MdRenderContext({
    required this.texts,
    required this.style,
    required this.references,
    required this.onLink,
    required this.onSection,
    this.document,
    this.imageBuilder,
    this.team,
    this.flashMark,
    this.log,
    this.actions,
    this.teamFilter,
    this.searchHighlight,
  });

  /// The search hit's text to highlight, or null.
  final MdSearchHighlight? searchHighlight;

  /// The one member shown ("only Alice's"): the other members' marks,
  /// comments and answers are dimmed. Null shows everyone.
  final String? teamFilter;

  /// Whether what [members] wrote is dimmed by the [teamFilter]; what
  /// names no member never is.
  bool dims(Iterable<String> members) =>
      teamFilter != null && members.isNotEmpty && !members.contains(teamFilter);

  /// The component's texts.
  final MdBrowserTexts texts;

  /// The review notation's colours.
  final MdBrowserStyle style;

  /// The document's link reference definitions.
  final Map<String, md.LinkReference> references;

  /// Follows a link (its href as written).
  final void Function(String href) onLink;

  /// Goes to the line a section reference resolves to.
  final void Function(int line) onSection;

  /// The document shown (section references resolve in it), or null.
  final MdBrowserDocument? document;

  /// Builds images.
  final MdBrowserImageBuilder? imageBuilder;

  /// The review team chips are named and coloured by.
  final MdBrowserReviewTeam? team;

  /// The index of the block's mark to emphasise (just revealed), or null.
  final int? flashMark;

  /// Where rendered items are recorded, or null.
  final MdRenderLog? log;

  /// What the rendered review notation can ask for (answers, comments,
  /// marks), or null when the browser cannot change the document.
  final MdReviewActions? actions;

  /// The name a chip of member [id] shows: the team's display name (a guest
  /// marked), else the id.
  String memberName(String id) {
    final member = team?.member(id);
    if (member == null) return id;
    return member.guest
        ? texts.text(
            'review.guestText.label',
            params: {'name': member.displayName},
          )
        : member.displayName;
  }

  /// This context with [actions].
  MdRenderContext withActions(MdReviewActions? actions) => MdRenderContext(
    texts: texts,
    style: style,
    references: references,
    onLink: onLink,
    onSection: onSection,
    document: document,
    imageBuilder: imageBuilder,
    team: team,
    flashMark: flashMark,
    log: log,
    actions: actions,
    teamFilter: teamFilter,
    searchHighlight: searchHighlight,
  );

  /// This context emphasising [mark].
  MdRenderContext flashing(int? mark) => MdRenderContext(
    texts: texts,
    style: style,
    references: references,
    onLink: onLink,
    onSection: onSection,
    document: document,
    imageBuilder: imageBuilder,
    team: team,
    flashMark: mark,
    log: log,
    actions: actions,
    teamFilter: teamFilter,
    searchHighlight: searchHighlight,
  );
}

/// Renders Markdown nodes of one block into widgets. Owns the gesture
/// recognizers of its links: [dispose] them with the widget that built it.
class MdBlockRenderer {
  /// A renderer in [context] with [ctx].
  MdBlockRenderer(this.context, this.ctx, {this.blockIndex = 0});

  /// The index of the block rendered.
  final int blockIndex;

  /// The build context.
  final BuildContext context;

  /// What rendering needs.
  final MdRenderContext ctx;

  final _recognizers = <GestureRecognizer>[];
  var _marks = 0;

  /// The heading the block being rendered is (its id badge, its label), or
  /// null.
  MdBrowserHeading? heading;

  /// The lines of the block being rendered and its first line, so a table
  /// row knows its line; null outside a block.
  List<String>? blockLines;

  /// The block's first line.
  int blockStart = 0;

  /// Where the next table of the block is looked for in [blockLines].
  var _tableCursor = 0;

  /// The line of the table row being rendered, or null.
  int? _rowLine;

  /// The recognizer of the link whose text is being built: a span's
  /// recognizer is not its children's, so every leaf carries it.
  GestureRecognizer? _tap;

  ThemeData get _theme => Theme.of(context);

  /// The base text style.
  TextStyle get body => _theme.textTheme.bodyMedium!.copyWith(height: 1.45);

  /// The monospace style.
  TextStyle get mono => body.copyWith(
    fontFamily: 'monospace',
    fontSize: (body.fontSize ?? 14) * 0.92,
  );

  /// Releases the link recognizers.
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  /// Parses [lines] with the document's references.
  List<md.Node> parse(List<String> lines) {
    final doc = md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      inlineSyntaxes: mdBrowserInlineSyntaxes(),
      encodeHtml: false,
    )..linkReferences.addAll(ctx.references);
    return doc.parseLines(lines);
  }

  /// Parses inline [text] with the document's references.
  List<md.Node> parseInline(String text) {
    final doc = md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      inlineSyntaxes: mdBrowserInlineSyntaxes(),
      encodeHtml: false,
    )..linkReferences.addAll(ctx.references);
    return doc.parseInline(text);
  }

  /// The widgets of block-level [nodes].
  List<Widget> blocks(List<md.Node> nodes) => [for (final n in nodes) block(n)];

  /// A column of [nodes] (one widget for a single block).
  Widget column(List<md.Node> nodes) {
    final children = blocks(nodes);
    if (children.length == 1) return children.single;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  /// The widget of one block-level node.
  Widget block(md.Node node) {
    if (node is md.Text) {
      // An HTML block: shown as its text.
      return _spaced(paragraphOf([md.Text(_stripTags(node.text))], body));
    }
    if (node is! md.Element) return const SizedBox.shrink();
    final tag = node.tag;
    final heading = RegExp(r'^h([1-6])$').firstMatch(tag);
    if (heading != null) return _heading(node, int.parse(heading.group(1)!));
    switch (tag) {
      case 'p':
        return _spaced(paragraphOf(node.children ?? const [], body));
      case 'blockquote':
        return _quote(node);
      case 'ul' || 'ol':
        return _list(node);
      case 'pre':
        return _pre(node);
      case 'hr':
        ctx.log?.add(['rule']);
        return const Divider(height: 24);
      case 'table':
        return _table(node);
      default:
        final children = node.children ?? const [];
        if (children.any(_isBlock)) return column(children);
        return _spaced(paragraphOf(children, body));
    }
  }

  static bool _isBlock(md.Node n) =>
      n is md.Element &&
      const {
        'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'ul', 'ol', 'li', 'pre', //
        'blockquote', 'table', 'hr', 'section', 'div',
      }.contains(n.tag);

  Widget _spaced(Widget child) =>
      Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: child);

  static String _stripTags(String html) =>
      html.replaceAll(RegExp(r'<[^>]*>'), '').trim();

  Widget _heading(md.Element node, int level) {
    final t = _theme.textTheme;
    final style = switch (level) {
      1 => t.headlineMedium,
      2 => t.headlineSmall,
      3 => t.titleLarge,
      4 => t.titleMedium,
      5 => t.titleSmall,
      _ => t.labelLarge,
    }!.copyWith(fontWeight: FontWeight.w600);
    final h = heading;
    ctx.log?.add(['heading', level, h?.label ?? mdPlainText(node), h?.id]);
    final text = Text.rich(
      TextSpan(
        children: [
          if (h?.id != null)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Container(
                key: ValueKey('md-heading-id-${h!.id}'),
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: _theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  h.id!,
                  style: _theme.textTheme.labelSmall?.copyWith(
                    color: _theme.colorScheme.onSecondaryContainer,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ),
          ...spans(node.children ?? const [], style),
        ],
      ),
    );
    return Container(
      padding: EdgeInsets.only(top: level <= 2 ? 16 : 12, bottom: 6),
      decoration: level <= 2
          ? BoxDecoration(
              border: Border(bottom: BorderSide(color: _theme.dividerColor)),
            )
          : null,
      child: Semantics(header: true, child: text),
    );
  }

  Widget _quote(md.Element node) => Container(
    margin: const EdgeInsets.symmetric(vertical: 4),
    padding: const EdgeInsets.only(left: 12),
    decoration: BoxDecoration(
      border: Border(left: BorderSide(color: ctx.style.quote, width: 3)),
    ),
    child: DefaultTextStyle.merge(
      style: TextStyle(color: _theme.colorScheme.onSurfaceVariant),
      child: column(node.children ?? const []),
    ),
  );

  Widget _list(md.Element node, [int depth = 0]) {
    final ordered = node.tag == 'ol';
    final start = int.tryParse(node.attributes['start'] ?? '') ?? 1;
    ctx.log?.add([
      ordered ? 'orderedList' : 'list',
      node.children?.length ?? 0,
    ]);
    final items = <Widget>[];
    var n = start;
    for (final child in node.children ?? const <md.Node>[]) {
      if (child is! md.Element || child.tag != 'li') continue;
      final content = child.children ?? const <md.Node>[];
      final task =
          content.isNotEmpty &&
              content.first is md.Element &&
              (content.first as md.Element).tag == 'input'
          ? content.first as md.Element
          : null;
      final Widget marker;
      if (task != null) {
        final checked = task.attributes.containsKey('checked');
        ctx.log?.add(['task', checked]);
        marker = Icon(
          checked ? Icons.check_box_outlined : Icons.check_box_outline_blank,
          size: 18,
        );
      } else {
        marker = Text(
          ordered ? '${n++}.' : (depth.isEven ? '•' : '◦'),
          style: body,
        );
      }
      final rest = task == null ? content : content.sublist(1);
      items.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 26,
                child: Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: marker,
                  ),
                ),
              ),
              Expanded(child: _listItem(rest, depth)),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: items,
      ),
    );
  }

  /// A list item's content: inline runs as paragraphs, nested lists deeper.
  Widget _listItem(List<md.Node> nodes, int depth) {
    final out = <Widget>[];
    var run = <md.Node>[];
    void flush() {
      if (run.isEmpty) return;
      out.add(paragraphOf(run, body));
      run = [];
    }

    for (final n in nodes) {
      if (n is md.Element && (n.tag == 'ul' || n.tag == 'ol')) {
        flush();
        out.add(_list(n, depth + 1));
      } else if (_isBlock(n)) {
        flush();
        out.add(
          n is md.Element && n.tag == 'p'
              ? paragraphOf(n.children ?? const [], body)
              : block(n),
        );
      } else {
        run.add(n);
      }
    }
    flush();
    if (out.length == 1) return out.single;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: out,
    );
  }

  Widget _pre(md.Element node) {
    final code = node.children?.firstOrNull;
    final text = (code is md.Element ? code.textContent : node.textContent)
        .replaceAll(RegExp(r'\n$'), '');
    final language = code is md.Element
        ? (code.attributes['class'] ?? '').replaceFirst('language-', '')
        : '';
    if (language == 'mermaid') {
      ctx.log?.add(['mermaid']);
      return MdMermaidDiagram(source: text, texts: ctx.texts);
    }
    if (language == 'math') {
      return displayMath(text);
    }
    ctx.log?.add(['code', language]);
    final copy = ctx.texts.auth('code.copyIconButton');
    return Container(
      key: const ValueKey('md-code'),
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: ctx.style.codeBackground,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Stack(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 10, 40, 10),
            child: Text(text, style: mono),
          ),
          if (copy.isVisible)
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                iconSize: 16,
                visualDensity: VisualDensity.compact,
                tooltip: ctx.texts.text('code.copyIconButton.tooltip'),
                onPressed: copy.isInteractive
                    ? () => Clipboard.setData(ClipboardData(text: text))
                    : null,
                icon: const Icon(Icons.copy),
              ),
            ),
        ],
      ),
    );
  }

  /// Display math of [tex] (`$$…$$`, a ` ```math ` fence).
  Widget displayMath(String tex) {
    ctx.log?.add(['math', 'display']);
    return Container(
      key: const ValueKey('md-math'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      alignment: Alignment.center,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: TomLegacyMaterialHost(
          child: Math.tex(
            tex.trim(),
            mathStyle: MathStyle.display,
            textStyle: body,
            onErrorFallback: (e) => _mathError(e.message),
          ),
        ),
      ),
    );
  }

  Widget _mathError(String problem) => Text(
    ctx.texts.text('math.invalidMessage.text', params: {'problem': problem}),
    style: body.copyWith(color: _theme.colorScheme.error),
  );

  /// The header of a SOM form table and of a section table: shown compact,
  /// a section cell once per group (as the MD Browser page shows them).
  static const _formHeader = 'TomSpecField|Value';
  static const _sectionHeader = 'Section|TomSpecField|Value';

  Widget _table(md.Element node) {
    final rows = <md.Element>[];
    for (final part in node.children ?? const <md.Node>[]) {
      if (part is! md.Element) continue;
      for (final row in part.children ?? const <md.Node>[]) {
        if (row is md.Element && row.tag == 'tr') rows.add(row);
      }
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    List<md.Element> cellsOf(md.Element tr) =>
        (tr.children ?? const <md.Node>[]).whereType<md.Element>().toList();
    final header = cellsOf(rows.first).map(mdPlainText).join('|');
    final form = header == _formHeader || header == _sectionHeader;
    ctx.log?.add([form ? 'formTable' : 'table']);
    final width = rows
        .map((r) => cellsOf(r).length)
        .fold(0, (a, b) => a > b ? a : b);
    final pad = form
        ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2)
        : const EdgeInsets.symmetric(horizontal: 8, vertical: 6);
    String? group;
    // The rows' lines: the header, the delimiter row, then the body rows.
    int? headerLine;
    final lines = blockLines;
    if (lines != null) {
      for (var i = _tableCursor; i < lines.length; i++) {
        if (lines[i].trim().startsWith('|')) {
          headerLine = i;
          break;
        }
      }
      if (headerLine != null) _tableCursor = headerLine + rows.length + 1;
    }
    var rowIndex = 0;
    TableRow row(md.Element tr) {
      final cells = cellsOf(tr);
      final k = rowIndex++;
      _rowLine = headerLine == null
          ? null
          : blockStart + headerLine + (k == 0 ? 0 : k + 1);
      var repeat = false;
      if (header == _sectionHeader && cells.first.tag == 'td') {
        final g = mdPlainText(cells.first);
        repeat = g.isNotEmpty && g == group;
        if (g.isNotEmpty) group = g;
      }
      return TableRow(
        children: [
          for (var i = 0; i < width; i++)
            Padding(
              padding: pad,
              child: i < cells.length && !(repeat && i == 0)
                  ? paragraphOf(
                      cells[i].children ?? const [],
                      cells[i].tag == 'th'
                          ? body.copyWith(fontWeight: FontWeight.w600)
                          : body,
                      align: _align(cells[i]),
                    )
                  : const SizedBox.shrink(),
            ),
        ],
      );
    }

    final table = Padding(
      key: ValueKey(form ? 'md-form-table' : 'md-table'),
      padding: EdgeInsets.symmetric(vertical: form ? 2 : 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: form
              ? TableBorder(
                  horizontalInside: BorderSide(color: _theme.dividerColor),
                )
              : TableBorder.all(color: _theme.dividerColor),
          children: [for (final r in rows) row(r)],
        ),
      ),
    );
    _rowLine = null;
    return table;
  }

  static TextAlign _align(md.Element cell) {
    final a = cell.attributes['align'] ?? cell.attributes['style'] ?? '';
    if (a.contains('center')) return TextAlign.center;
    if (a.contains('right')) return TextAlign.right;
    return TextAlign.left;
  }

  /// A paragraph of inline [nodes] in [style].
  Widget paragraphOf(
    List<md.Node> nodes,
    TextStyle style, {
    TextAlign align = TextAlign.left,
  }) => Text.rich(TextSpan(children: spans(nodes, style)), textAlign: align);

  /// The spans of inline [nodes] in [style].
  List<InlineSpan> spans(
    List<md.Node> nodes,
    TextStyle style, {
    bool linked = false,
  }) {
    final out = <InlineSpan>[];
    for (final n in nodes) {
      if (n is md.Text) {
        // Inline HTML (`<a id="X"></a>`, `<!-- … -->`) is not shown; a line
        // break is.
        final text = n.text
            .replaceAll(_lineBreak, '\n')
            .replaceAll(_inlineHtml, '');
        if (text.isEmpty) continue;
        out.addAll(
          _searchHits(
            linked || _tap != null
                ? [
                    TextSpan(
                      text: text,
                      style: style,
                      recognizer: _tap,
                      mouseCursor: _tap == null
                          ? null
                          : SystemMouseCursors.click,
                    ),
                  ]
                : _linkified(text, style),
          ),
        );
        continue;
      }
      if (n is! md.Element) continue;
      out.addAll(_element(n, style, linked));
    }
    return out;
  }

  /// [spans] with the search hit's text highlighted (each plain text span
  /// split where a term occurs), when the hit covers this block.
  List<InlineSpan> _searchHits(List<InlineSpan> spans) {
    final hit = ctx.searchHighlight;
    final blocks = ctx.document?.blocks;
    if (hit == null ||
        blocks == null ||
        blockIndex < 0 ||
        blockIndex >= blocks.length ||
        !hit.coversLine(blocks[blockIndex].startLine)) {
      return spans;
    }
    final out = <InlineSpan>[];
    for (final span in spans) {
      final text = span is TextSpan && span.children == null ? span.text : null;
      final ranges = text == null ? const <(int, int)>[] : hit.rangesIn(text);
      if (text == null || ranges.isEmpty) {
        out.add(span);
        continue;
      }
      final s = span as TextSpan;
      TextSpan piece(int start, int end, {bool hit = false}) => TextSpan(
        text: text.substring(start, end),
        style: hit
            ? (s.style ?? const TextStyle()).copyWith(
                backgroundColor: ctx.style.searchHitBackground,
              )
            : s.style,
        recognizer: s.recognizer,
        mouseCursor: s.mouseCursor,
      );
      var at = 0;
      for (final (start, end) in ranges) {
        if (start > at) out.add(piece(at, start));
        out.add(piece(start, end, hit: true));
        ctx.log?.add(['searchHit', text.substring(start, end)]);
        at = end;
      }
      if (at < text.length) out.add(piece(at, text.length));
    }
    return out;
  }

  /// A `.md` path in plain text (as the MD Browser page links them).
  static final _mdPath = RegExp(
    r'(?<![\w./:@~-])((?:\.{1,2}/)*(?:[\w-][\w.-]*/)*[\w-][\w.-]*\.md)(?![\w/-])',
    caseSensitive: false,
  );

  /// [text] with its section references and `.md` paths as links.
  List<InlineSpan> _linkified(String text, TextStyle style) {
    final found = <(int, int, int?, String?)>[];
    for (final r in ctx.document?.sectionRefs(text) ?? const <MdSectionRef>[]) {
      // A single id inside its own heading or row is that one's name.
      if (r.ids.length == 1 &&
          (r.line == heading?.line || r.line == _rowLine)) {
        continue;
      }
      found.add((r.start, r.end, r.line, null));
    }
    for (final m in _mdPath.allMatches(text)) {
      found.add((m.start, m.end, null, m.group(0)));
    }
    if (found.isEmpty) return [TextSpan(text: text, style: style)];
    found.sort((a, b) => a.$1.compareTo(b.$1));
    final out = <InlineSpan>[];
    final linkStyle = style.copyWith(
      color: ctx.style.link,
      decoration: TextDecoration.underline,
    );
    var at = 0;
    for (final (start, end, line, path) in found) {
      if (start < at) continue;
      if (start > at) {
        out.add(TextSpan(text: text.substring(at, start), style: style));
      }
      final tap = TapGestureRecognizer();
      if (line != null) {
        // The MD Browser page writes a section reference as `href="#"`.
        ctx.log?.add(['link', '#', text.substring(start, end)]);
        tap.onTap = () => ctx.onSection(line);
      } else {
        ctx.log?.add(['link', path]);
        tap.onTap = () => ctx.onLink(path!);
      }
      _recognizers.add(tap);
      out.add(
        TextSpan(
          text: text.substring(start, end),
          style: linkStyle,
          recognizer: tap,
          mouseCursor: SystemMouseCursors.click,
        ),
      );
      at = end;
    }
    if (at < text.length) {
      out.add(TextSpan(text: text.substring(at), style: style));
    }
    return out;
  }

  static final _inlineHtml = RegExp(r'<!--[\s\S]*?-->|</?[A-Za-z][^>]*>');
  static final _lineBreak = RegExp(r'<br\s*/?>', caseSensitive: false);

  List<InlineSpan> _element(md.Element e, TextStyle style, bool linked) {
    final kids = e.children ?? const <md.Node>[];
    switch (e.tag) {
      case 'strong':
        return spans(
          kids,
          style.copyWith(fontWeight: FontWeight.w700),
          linked: linked,
        );
      case 'em':
        return spans(
          kids,
          style.copyWith(fontStyle: FontStyle.italic),
          linked: linked,
        );
      case 'del':
        return spans(
          kids,
          style.copyWith(decoration: TextDecoration.lineThrough),
          linked: linked,
        );
      case 'code':
        return [
          TextSpan(
            text: e.textContent,
            recognizer: _tap,
            style: mono.copyWith(
              color: style.color,
              backgroundColor: ctx.style.codeBackground,
            ),
          ),
        ];
      case 'br':
        return [TextSpan(text: '\n', style: style)];
      case 'a':
        final href = e.attributes['href'] ?? '';
        ctx.log?.add(['link', href]);
        final tap = TapGestureRecognizer()..onTap = () => ctx.onLink(href);
        _recognizers.add(tap);
        final outer = _tap;
        _tap = tap;
        try {
          return spans(
            kids,
            style.copyWith(
              color: ctx.style.link,
              decoration: TextDecoration.underline,
            ),
            linked: true,
          );
        } finally {
          _tap = outer;
        }
      case 'img':
        return [WidgetSpan(child: _image(e))];
      case 'input':
        final checked = e.attributes.containsKey('checked');
        return [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Icon(
              checked
                  ? Icons.check_box_outlined
                  : Icons.check_box_outline_blank,
              size: 16,
            ),
          ),
        ];
      case kMdMathTag:
        ctx.log?.add(['math', 'inline']);
        return [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: TomLegacyMaterialHost(
              child: Math.tex(
                e.textContent,
                mathStyle: MathStyle.text,
                textStyle: style,
                onErrorFallback: (err) => _mathError(err.message),
              ),
            ),
          ),
        ];
      case kMdMarkTag:
        return _mark(e, style);
      case 'sup':
        return spans(
          kids,
          style.copyWith(fontSize: (style.fontSize ?? 14) * 0.75),
          linked: linked,
        );
      default:
        return spans(kids, style, linked: linked);
    }
  }

  Widget _image(md.Element e) {
    final src = e.attributes['src'] ?? '';
    final alt = e.attributes['alt'];
    ctx.log?.add(['image', src]);
    final built = ctx.imageBuilder?.call(context, src, alt);
    if (built != null) return built;
    final missing = Text(
      ctx.texts.text('images.missingMessage.text', params: {'alt': alt ?? src}),
      style: body.copyWith(fontStyle: FontStyle.italic),
    );
    if (src.startsWith('http://') || src.startsWith('https://')) {
      return Image.network(
        src,
        semanticLabel: alt,
        errorBuilder: (_, _, _) => missing,
      );
    }
    return missing;
  }

  /// An inline mark: its text styled by kind, its comment, its chips.
  List<InlineSpan> _mark(md.Element e, TextStyle style) {
    if (e.attributes['thread'] != null) return _thread(e, style);
    final index = _marks++;
    final s = ctx.style;
    final kind = e.attributes['kind']!;
    final authors = (e.attributes['authors'] ?? '')
        .split(',')
        .where((a) => a.isNotEmpty && !mdIsAgentAuthor(a))
        .toList();
    final votes = (e.attributes['votes'] ?? '')
        .split(',')
        .where((a) => a.isNotEmpty)
        .toList();
    ctx.log?.add(['mark', kind, authors.join(','), votes.join(',')]);
    final flash = ctx.flashMark == index;
    // Another member's mark under the team filter: dimmed.
    final dim = ctx.dims(authors);
    Color? faded(Color? c) => dim ? c?.withValues(alpha: c.a * 0.35) : c;
    TextStyle look(Color? color, Color? background, TextDecoration? deco) =>
        style.copyWith(
          color: faded(color ?? (dim ? style.color : null)),
          backgroundColor: flash ? s.flash : faded(background),
          decoration: deco,
          decorationColor: faded(color),
        );
    final kids = e.children ?? const <md.Node>[];
    final out = <InlineSpan>[];
    final actions = ctx.actions;
    final outer = _tap;
    if (actions != null) {
      final tap = TapGestureRecognizer()
        ..onTapUp = (d) => actions.onMark(blockIndex, index, d.globalPosition);
      _recognizers.add(tap);
      _tap = tap;
    }
    try {
      _markSpans(out, kind, kids, e, style, look, flash);
    } finally {
      _tap = outer;
    }
    for (final a in authors) {
      out.add(
        WidgetSpan(alignment: PlaceholderAlignment.middle, child: chip(a)),
      );
    }
    for (final v in votes) {
      out.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: chip(v.substring(1), prefix: v.startsWith('+') ? '✓ ' : '✗ '),
        ),
      );
    }
    return out;
  }

  void _markSpans(
    List<InlineSpan> out,
    String kind,
    List<md.Node> kids,
    md.Element e,
    TextStyle style,
    TextStyle Function(Color?, Color?, TextDecoration?) look,
    bool flash,
  ) {
    final s = ctx.style;
    switch (kind) {
      case 'insertion':
        out.addAll(
          spans(
            kids,
            look(s.insertion, s.insertionBackground, TextDecoration.underline),
          ),
        );
      case 'deletion':
        out.addAll(
          spans(
            kids,
            look(s.deletion, s.deletionBackground, TextDecoration.lineThrough),
          ),
        );
      case 'substitution':
        out
          ..addAll(
            spans(
              kids,
              look(
                s.deletion,
                s.deletionBackground,
                TextDecoration.lineThrough,
              ),
            ),
          )
          ..addAll(
            spans(
              parseInline(e.attributes['new'] ?? ''),
              look(
                s.insertion,
                s.insertionBackground,
                TextDecoration.underline,
              ),
            ),
          );
      case 'highlight':
        out.addAll(spans(kids, look(null, s.highlightBackground, null)));
    }
    final comment = e.attributes['comment'];
    if (comment != null) {
      out.add(
        TextSpan(
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Icon(Icons.comment_outlined, size: 14, color: s.comment),
            ),
            // The comment's text carries the mark's recognizer.
            TextSpan(text: ' '),
            ...spans(
              kind == 'comment' ? kids : parseInline(comment),
              style.copyWith(
                color: s.comment,
                fontStyle: FontStyle.italic,
                backgroundColor: flash ? s.flash : null,
              ),
            ),
          ],
        ),
      );
    }
  }

  /// The number of the next inline comment of the block (its badge).
  var _threads = 0;

  /// An inline comment in the text: the passage highlighted (resolved: left
  /// plain), with the comment's numbered badge; the comment, its answers
  /// and its actions are in the margin ([MdInlineCommentCard]).
  List<InlineSpan> _thread(md.Element e, TextStyle style) {
    final index = _marks;
    final answers = int.tryParse(e.attributes['answers'] ?? '') ?? 0;
    _marks += 1 + answers;
    final number = ++_threads;
    final resolved = e.attributes['thread'] == 'resolved';
    final s = ctx.style;
    final authors = (e.attributes['authors'] ?? '')
        .split(',')
        .where((a) => a.isNotEmpty && !mdIsAgentAuthor(a))
        .toList();
    // The MD Browser page shows each answer as a mark of its own.
    ctx.log?.add([
      'mark',
      resolved ? 'comment' : 'highlight',
      authors.join(','),
      e.attributes['votes'] ?? '',
    ]);
    for (final a in authors) {
      _logChip(a);
    }
    for (final group
        in (e.attributes['answerAuthors'] ?? '').split('|').take(answers)) {
      final members = group
          .split(',')
          .where((a) => a.isNotEmpty && !mdIsAgentAuthor(a))
          .toList();
      ctx.log?.add(['mark', 'comment', members.join(','), '']);
      members.forEach(_logChip);
    }
    final flash =
        ctx.flashMark != null &&
        ctx.flashMark! >= index &&
        ctx.flashMark! <= index + answers;
    final out = <InlineSpan>[];
    final actions = ctx.actions;
    final outer = _tap;
    if (actions != null && !resolved) {
      final tap = TapGestureRecognizer()
        ..onTapUp = (d) => actions.onMark(blockIndex, index, d.globalPosition);
      _recognizers.add(tap);
      _tap = tap;
    }
    try {
      if (!resolved) {
        out.addAll(
          spans(
            e.children ?? const [],
            style.copyWith(
              backgroundColor: flash ? s.flash : s.highlightBackground,
            ),
          ),
        );
      }
    } finally {
      _tap = outer;
    }
    out.add(
      WidgetSpan(
        alignment: PlaceholderAlignment.top,
        child: Container(
          key: ValueKey('md-inline-badge-$number'),
          margin: const EdgeInsets.only(left: 2),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: (resolved ? _theme.disabledColor : s.comment).withValues(
              alpha: flash ? 0.5 : 0.2,
            ),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            '$number',
            style: _theme.textTheme.labelSmall?.copyWith(
              color: resolved ? _theme.disabledColor : s.comment,
            ),
          ),
        ),
      ),
    );
    return out;
  }

  /// Records a chip of member [id] as the page would show it, drawing none.
  void _logChip(String id) => ctx.log?.add(['chip', ctx.memberName(id)]);

  /// A team-review chip of member [id] (named and coloured by the team).
  Widget chip(String id, {String prefix = '', bool tappable = true}) {
    final name = ctx.memberName(id);
    final color = ctx.style.memberColor(id, ctx.team);
    ctx.log?.add(['chip', '$prefix$name']);
    final actions = ctx.actions;
    final box = Container(
      key: ValueKey('md-chip-$id'),
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$prefix$name',
        style: _theme.textTheme.labelSmall?.copyWith(color: color),
      ),
    );
    if (actions == null || prefix.isNotEmpty || !tappable) return box;
    return GestureDetector(
      onTapUp: (d) => actions.onChip(id, d.globalPosition),
      child: box,
    );
  }
}
