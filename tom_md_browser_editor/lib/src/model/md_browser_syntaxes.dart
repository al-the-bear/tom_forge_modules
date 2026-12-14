// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The inline syntaxes the MD Browser adds to Markdown: CriticMarkup marks
/// with their attribution and change-item tokens (SOM §11.9.3, §11.9.8,
/// §11.9.10), and inline math (`$…$`).
library;

import 'package:markdown/markdown.dart' as md;

/// The element tag of an inline mark.
const kMdMarkTag = 'mdb-mark';

/// The element tag of inline math.
const kMdMathTag = 'mdb-math';

/// The syntaxes, the marks first.
List<md.InlineSyntax> mdBrowserInlineSyntaxes() => [
  MdCriticMarkSyntax(),
  MdInlineMathSyntax(),
];

/// A CriticMarkup mark as one element: `kind` (insertion, deletion,
/// substitution, highlight, comment), the old and new text as children
/// (`old`, `new` attributes for a substitution), the comment of a commented
/// highlight, and the attribution token's `authors`, `votes` and `time`.
class MdCriticMarkSyntax extends md.InlineSyntax {
  /// The syntax.
  MdCriticMarkSyntax()
    : super(
        r'(?:\{\+\+([\s\S]*?)\+\+\}|\{--([\s\S]*?)--\}'
        r'|\{~~([\s\S]*?)~>([\s\S]*?)~~\}'
        r'|\{==([\s\S]*?)==\}(?:\{>>([\s\S]*?)<<\})?'
        r'|\{>>([\s\S]*?)<<\})'
        r'(?:\{@([^}\n]*)\})?(?:\{#([^}\n]*)\})?',
        startCharacter: 0x7B, // {
      );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final (kind, body) = switch (match) {
      _ when match.group(1) != null => ('insertion', match.group(1)!),
      _ when match.group(2) != null => ('deletion', match.group(2)!),
      _ when match.group(3) != null => ('substitution', match.group(3)!),
      _ when match.group(5) != null => ('highlight', match.group(5)!),
      _ => ('comment', match.group(7) ?? ''),
    };
    final element = md.Element(kMdMarkTag, _inline(parser, body))
      ..attributes['kind'] = kind;
    if (kind == 'substitution') {
      element.attributes['new'] = match.group(4)!;
    }
    final comment = match.group(6) ?? (kind == 'comment' ? body : null);
    if (comment != null) element.attributes['comment'] = comment.trim();
    final token = match.group(8);
    if (token != null) {
      final t = MdAttribution.parse(token);
      if (t.authors.isNotEmpty) {
        element.attributes['authors'] = t.authors.join(',');
      }
      if (t.votes.isNotEmpty) element.attributes['votes'] = t.votes.join(',');
      if (t.time != null) element.attributes['time'] = t.time!;
    }
    final items = match.group(9);
    if (items != null) element.attributes['changes'] = items;
    // An inline comment (a commented highlight, or a resolved comment
    // quoting its passage) takes the answers right after it along.
    final resolved = kind == 'comment' && _resolved.hasMatch(body);
    if ((kind == 'highlight' && match.group(6) != null) || resolved) {
      element.attributes['thread'] = resolved ? 'resolved' : 'open';
      final answers = <String>[];
      var at = parser.pos + match.group(0)!.length;
      while (true) {
        final r = _answer.matchAsPrefix(parser.source, at);
        if (r == null || RegExp(r'^\s*\[').hasMatch(r.group(1)!)) break;
        final t = r.group(2) == null ? null : MdAttribution.parse(r.group(2)!);
        answers.add((t?.authors ?? const []).join(','));
        at = r.end;
      }
      if (answers.isNotEmpty) {
        element.attributes['answers'] = '${answers.length}';
        element.attributes['answerAuthors'] = answers.join('|');
        parser.consume(at - parser.pos - match.group(0)!.length);
      }
    }
    parser.addNode(element);
    return true;
  }

  static final _resolved = RegExp(r'^\s*\[==[\s\S]*?==\|\s*resolved\]');
  static final _answer = RegExp(r'\{>>([\s\S]*?)<<\}(?:\{@([^}\n]*)\})?');

  List<md.Node> _inline(md.InlineParser parser, String text) {
    if (text.trim().isEmpty) return [md.Text(text)];
    return md.InlineParser(text, parser.document).parse();
  }
}

/// Whether [author] is an agent (`agent`, `agent_<role>`, `agent:<x>`): its
/// marks and comments carry no member chip.
bool mdIsAgentAuthor(String author) =>
    RegExp(r'^agent(?:[_:].+)?$', caseSensitive: false).hasMatch(author.trim());

/// An attribution token's parts: `{@alice,bob +carol -dave <time>}`.
class MdAttribution {
  const MdAttribution._(this.authors, this.votes, this.time);

  /// Reads the inside of a token (without `{@` and `}`).
  factory MdAttribution.parse(String inside) {
    final authors = <String>[];
    final votes = <String>[];
    String? time;
    for (final word in inside.trim().split(RegExp(r'\s+'))) {
      if (word.isEmpty) continue;
      if (_time.hasMatch(word)) {
        time = word;
      } else if (word.startsWith('+') || word.startsWith('-')) {
        votes.add(word);
      } else {
        authors.addAll(word.split(',').where((a) => a.isNotEmpty));
      }
    }
    return MdAttribution._(authors, votes, time);
  }

  static final _time = RegExp(r'^\d{4}-\d{2}-\d{2}(T|$)');

  /// The members who made the change.
  final List<String> authors;

  /// The votes: `+member` accepted, `-member` rejected.
  final List<String> votes;

  /// The change time, or null.
  final String? time;
}

/// Inline math `$…$`: no space inside either dollar, no digit after the
/// closing one (`$5 and $6` is money).
class MdInlineMathSyntax extends md.InlineSyntax {
  /// The syntax.
  MdInlineMathSyntax()
    : super(
        r'\$(?!\$)(?!\s)([^$\n]+?)(?<!\s)\$(?![\d$])',
        startCharacter: 0x24, // $
      );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text(kMdMathTag, match.group(1)!));
    return true;
  }
}

/// The text a reader sees of [node]: its text without inline HTML, white
/// space collapsed.
String mdPlainText(md.Node node) => node.textContent
    .replaceAll(RegExp(r'<!--[\s\S]*?-->|</?[A-Za-z][^>]*>'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
