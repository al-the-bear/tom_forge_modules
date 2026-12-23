/// An in-place edit of a Markdown file's lines, guarded by the text the
/// reader was shown: lines `startLine..endLine` (0-based, end exclusive) are
/// replaced only while they still hold [MdLineEdit.expected]. A file changed
/// since — in an editor, by another session, by an agent — is refused rather
/// than overwritten.
///
/// A CRLF file keeps its line endings; the comparison ignores them. The same
/// rule as the VS Code extension's Markdown Browser (`markdownBrowserEdits.ts`),
/// so the two produce the same file.
library;

import 'package:tom_forge_core/tom_forge_core.dart' show ForgeText;

/// One guarded line edit.
class MdLineEdit {
  const MdLineEdit({
    required this.startLine,
    required this.endLine,
    required this.expected,
    required this.replacement,
  });

  /// The first line replaced (0-based).
  final int startLine;

  /// The line after the last one replaced (exclusive).
  final int endLine;

  /// What lines `startLine..endLine` held when shown, joined by `\n`.
  final String expected;

  /// What they become.
  final String replacement;
}

/// How a guarded edit ended.
sealed class MdLineEditResult {
  const MdLineEditResult();
}

/// The edit applied: [text] is the whole file after it.
final class MdLineEditApplied extends MdLineEditResult {
  const MdLineEditApplied(this.text);

  final String text;
}

/// The edit was refused, and nothing changed: [reason] says why, in a sentence
/// a reader can act on.
///
/// [reason] is a text reference, an id of `tom_md_editor`'s resource file
/// (`lineEdit.*`): whoever shows it resolves it under the scope it mounts
/// `tom_md_editor` under (the editor's `MdEditorTexts`, or a Forge text
/// scope there).
final class MdLineEditRefused extends MdLineEditResult {
  const MdLineEditRefused(this.reason);

  /// A review mark ([markup]) a change was to replace is not in the text
  /// (any more); `tom_md_review` refuses with it, in this package's words.
  MdLineEditRefused.markMissing(String markup)
    : reason = ForgeText.id(
        'lineEdit.markMissingMessage.text',
        params: {'markup': markup},
      );

  final ForgeText reason;
}

final _lineBreak = RegExp(r'\r?\n');

/// [fileText] with [edit] applied, or the reason it was refused.
MdLineEditResult mdApplyLineEdit(String fileText, MdLineEdit edit) {
  final eol = fileText.contains('\r\n') ? '\r\n' : '\n';
  final lines = fileText.split(_lineBreak);
  final start = edit.startLine;
  final end = edit.endLine;
  if (start < 0 || end < start || end > lines.length) {
    return MdLineEditRefused(
      ForgeText.id(
        'lineEdit.outOfRangeMessage.text',
        params: {'first': start + 1, 'last': end, 'count': lines.length},
      ),
    );
  }
  final current = lines.sublist(start, end).join('\n');
  if (current != edit.expected.replaceAll('\r\n', '\n')) {
    return const MdLineEditRefused(
      ForgeText.id('lineEdit.changedMessage.text'),
    );
  }
  final replacement = edit.replacement
      .replaceAll(RegExp(r'\r\n|\r'), '\n')
      .split('\n');
  final next = [
    ...lines.sublist(0, start),
    ...replacement,
    ...lines.sublist(end),
  ];
  return MdLineEditApplied(next.join(eol));
}
