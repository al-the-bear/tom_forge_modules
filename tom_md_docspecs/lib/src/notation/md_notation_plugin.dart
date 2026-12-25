import 'package:material_ui/material_ui.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomTexts;
import 'package:tom_md_editor/tom_md_editor.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_ui_support/tom_ui_support.dart';

/// The reading notation (DocSpecs *Reading Notation*) in the Markdown
/// preview: fenced divs as a block syntax, bracketed spans and citation shapes
/// as inline syntaxes, each element shown in the mode [modes] gives its kind.
///
/// The extent and kind of every element come from the runtime's scanner
/// ([scanNotation]), so the preview reads a value as the validator and the
/// renderers do: a div closes at its own fence (code fences and nested divs
/// included), an unclosed div runs to the end of the text.
///
/// - `shown`: the content as Markdown, the markers hidden;
/// - `collapsed`: one line `▸ <kind> — <first words>` that opens on a tap;
/// - `compact`: the content in a smaller type;
/// - `marker`: a superscript `†`, the text on hover, opened on a tap;
/// - `dimmed`: the text in the muted colour.
///
/// Pass it to `createDefaultPluginRegistry(plugins: [MdNotationPlugin()])`.
class MdNotationPlugin extends MdContentPlugin {
  /// The plugin showing each kind in its mode of [modes].
  MdNotationPlugin({this.modes = const NotationReadingModes()});

  /// The reader's modes per kind.
  final NotationReadingModes modes;

  /// The tag of a div element.
  static const divTag = 'notation-div';

  /// The tag of a span or citation element.
  static const spanTag = 'notation-span';

  @override
  String get id => 'notation';

  @override
  String get textPackage => 'tom_md_docspecs';

  @override
  String displayName(TomTexts texts) => texts.text('notation.pluginText.label');

  @override
  IconData get icon => Icons.short_text;

  @override
  bool get canInsert => false;

  @override
  String get insertTemplate => '';

  @override
  List<String> get languages => const [];

  @override
  Widget? buildPreview(
    String content,
    MdBasicTheme theme, {
    VoidCallback? onEdit,
  }) => null;

  @override
  Future<String?> openEditor(
    BuildContext context,
    String currentContent,
    MdEditorTheme theme,
  ) => Future.value();

  @override
  String wrapForMarkdown(String content) => content;

  @override
  List<md.BlockSyntax> get blockSyntaxes => [MdNotationDivSyntax(modes)];

  @override
  List<md.InlineSyntax> get inlineSyntaxes => [
    MdNotationSpanSyntax(modes),
    MdNotationCitationSyntax(modes),
  ];

  @override
  Map<String, MarkdownElementBuilder> inlineBuilders(MdBasicTheme theme) => {
    divTag: _DivBuilder(theme, this),
    spanTag: _SpanBuilder(theme),
  };
}

/// A fenced div (`::: {.kind}` … `:::`) as a [MdNotationPlugin.divTag]
/// element carrying its kind, mode and content.
class MdNotationDivSyntax extends md.BlockSyntax {
  /// The syntax showing divs in their mode of [modes].
  MdNotationDivSyntax(this.modes);

  /// The reader's modes per kind.
  final NotationReadingModes modes;

  static final RegExp _open = RegExp(r'^ {0,3}:{3,}[ \t]*\S');

  @override
  RegExp get pattern => _open;

  @override
  md.Node? parse(md.BlockParser parser) {
    final rest = <String>[];
    for (var i = 0; parser.peek(i) != null; i++) {
      rest.add(parser.peek(i)!.content);
    }
    final text = rest.join('\n');
    final scan = scanNotation(text);
    final div = scan.elements.firstOrNull;
    if (div == null || div.type != NotationElementType.div || div.start != 0) {
      // Not a div opening fence after all: one line as a paragraph.
      parser.advance();
      return md.Element('p', [md.Text(rest.first)]);
    }
    for (var line = 0; line < div.endLine; line++) {
      parser.advance();
    }
    final content = text.substring(div.contentStart, div.contentEnd);
    final element = md.Element(
      MdNotationPlugin.divTag,
      md.BlockParser(_lines(content), parser.document).parseLines(),
    );
    element.attributes
      ..['kind'] = div.kind ?? ''
      ..['mode'] = modes.modeOfElement(div).name
      ..['content'] = content;
    return element;
  }

  static List<md.Line> _lines(String text) => [
    for (final line in text.replaceFirst(RegExp(r'\n$'), '').split('\n'))
      md.Line(line),
  ];
}

/// The span or citation at the start of [text], from the runtime's scan; null
/// when the text does not start with one.
NotationElement? _inlineElementAt(String text, NotationElementType type) {
  final element = scanNotation(text).elements.firstOrNull;
  if (element == null || element.type != type || element.start != 0) {
    return null;
  }
  return element;
}

md.Element _inlineElement(
  md.InlineParser parser,
  NotationElement element,
  String text,
  NotationReadingModes modes,
) {
  final content = text.substring(element.contentStart, element.contentEnd);
  final mode = modes.modeOfElement(element);
  final children = md.InlineParser(content, parser.document).parse();
  // Why: a builder's widget replaces only the first inline child, so a mode
  // that draws the text itself gets it as one text node, nested markers gone.
  final node = md.Element(
    MdNotationPlugin.spanTag,
    mode == NotationReadingMode.shown
        ? children
        : [md.Text(children.map((c) => c.textContent).join())],
  );
  node.attributes
    ..['kind'] = element.kind ?? ''
    ..['mode'] = mode.name
    ..['content'] = content;
  return node;
}

/// A bracketed span (`[text]{.kind}`) as a [MdNotationPlugin.spanTag]
/// element; its text is parsed inline, so spans nest.
class MdNotationSpanSyntax extends md.InlineSyntax {
  /// The syntax showing spans in their mode of [modes].
  MdNotationSpanSyntax(this.modes)
    : super(
        r'\[(?:[^\[\]\\\n]|\\.|\[(?:[^\[\]\\\n]|\\.)*\](?:\{[^}\n]*\})?)*\]'
        r'\{[^}\n]*\}',
        startCharacter: 0x5B, // [
      );

  /// The reader's modes per kind.
  final NotationReadingModes modes;

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final text = match[0]!;
    final element = _inlineElementAt(text, NotationElementType.span);
    if (element == null || element.end != text.length) return false;
    parser.addNode(_inlineElement(parser, element, text, modes));
    return true;
  }
}

/// A citation shape (`(-> ids)`, `(<- source)`, `(<~ source)`) as a
/// [MdNotationPlugin.spanTag] element of kind `trace` or `provenance`.
class MdNotationCitationSyntax extends md.InlineSyntax {
  /// The syntax showing citations in their mode of [modes].
  MdNotationCitationSyntax(this.modes)
    : super(
        r'\((?:->|<-|<~) (?:[^()\n]|\([^()\n]*\))+\)',
        startCharacter: 0x28, // (
      );

  /// The reader's modes per kind.
  final NotationReadingModes modes;

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final text = match[0]!;
    final element = _inlineElementAt(text, NotationElementType.citation);
    if (element == null || element.end != text.length) return false;
    parser.addNode(_inlineElement(parser, element, text, modes));
    return true;
  }
}

class _DivBuilder extends MarkdownElementBuilder {
  _DivBuilder(this.theme, this.plugin);

  final MdBasicTheme theme;
  final MdNotationPlugin plugin;

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final mode = NotationReadingMode.byName(element.attributes['mode']);
    final content = element.attributes['content'] ?? '';
    // Shown: the children as parsed, which flutter_markdown lays out.
    if (mode == NotationReadingMode.shown) return null;
    final body = TomLegacyMaterialHost(
      child: MarkdownBody(
        data: content,
        extensionSet: md.ExtensionSet(
          [...plugin.blockSyntaxes, ...md.ExtensionSet.gitHubWeb.blockSyntaxes],
          [
            ...plugin.inlineSyntaxes,
            ...md.ExtensionSet.gitHubWeb.inlineSyntaxes,
          ],
        ),
        builders: plugin.inlineBuilders(theme),
      ),
    );
    if (mode == NotationReadingMode.compact) {
      return DefaultTextStyle.merge(
        style: TextStyle(fontSize: theme.baseFontSize * 0.85),
        child: body,
      );
    }
    return MdNotationCollapsedBlock(
      kind: element.attributes['kind'] ?? '',
      summary: content,
      theme: theme,
      child: body,
    );
  }
}

/// A collapsed div: one line `▸ <kind> — <first words>`; a tap opens it,
/// as the grade of `notation.collapsedBlockButton` allows.
class MdNotationCollapsedBlock extends StatefulWidget {
  /// A collapsed div of [kind] whose text starts with [summary], showing
  /// [child] when opened.
  const MdNotationCollapsedBlock({
    super.key,
    required this.kind,
    required this.summary,
    required this.theme,
    required this.child,
  });

  /// The div's kind.
  final String kind;

  /// The div's source text; its first line is the summary.
  final String summary;

  /// The preview theme.
  final MdBasicTheme theme;

  /// The div's content, shown when open.
  final Widget child;

  @override
  State<MdNotationCollapsedBlock> createState() =>
      _MdNotationCollapsedBlockState();
}

class _MdNotationCollapsedBlockState extends State<MdNotationCollapsedBlock> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final first = widget.summary.trim().split('\n').first;
    final style = TextStyle(
      color: widget.theme.textMuted,
      fontSize: widget.theme.baseFontSize * 0.9,
    );
    final texts = MdEditorTexts.forPackage(context, 'tom_md_docspecs');
    final grade = texts.auth('notation.collapsedBlockButton');
    final open = _open && grade.isInteractive;
    final line = Text(
      '${open ? '▾' : '▸'} ${widget.kind} — $first',
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Hidden: the summary line without the toggle; disabled: the line
        // with the not-permitted tooltip.
        if (!grade.isVisible)
          line
        else if (!grade.isInteractive)
          Tooltip(message: MdEditorTexts.of(context).notPermitted, child: line)
        else
          InkWell(onTap: () => setState(() => _open = !_open), child: line),
        if (open)
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: widget.child,
          ),
      ],
    );
  }
}

class _SpanBuilder extends MarkdownElementBuilder {
  _SpanBuilder(this.theme);

  final MdBasicTheme theme;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final mode = NotationReadingMode.byName(element.attributes['mode']);
    final text = element.textContent;
    final base = parentStyle ?? TextStyle(fontSize: theme.baseFontSize);
    switch (mode) {
      case NotationReadingMode.marker:
        return Tooltip(
          message: '${element.attributes['kind']}: $text',
          child: Text(
            '†',
            style: base.copyWith(
              color: theme.accent,
              fontSize: (base.fontSize ?? theme.baseFontSize) * 0.75,
            ),
          ),
        );
      case NotationReadingMode.dimmed:
        return Text(text, style: base.copyWith(color: theme.textMuted));
      case NotationReadingMode.compact:
        return Text(
          text,
          style: base.copyWith(
            fontSize: (base.fontSize ?? theme.baseFontSize) * 0.85,
          ),
        );
      case NotationReadingMode.shown || NotationReadingMode.collapsed || null:
        // Shown: the children as parsed, the markers gone.
        return null;
    }
  }
}
