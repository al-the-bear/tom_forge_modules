// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;

import '../editing/md_inline_comments.dart';
import '../md_browser_texts.dart';

/// An editor open in a block: where it is ([key]), what it starts with, and
/// what Save does (it answers a message to show, or null when done).
class MdOpenEditor {
  /// An editor at [key] of block [block].
  const MdOpenEditor({
    required this.block,
    required this.key,
    required this.initial,
    required this.save,
    this.notice,
    this.controller,
    this.inPlace = false,
    this.label,
  });

  /// Makes the field's controller (a block edited with track changes shows
  /// its changes as typed); null: a plain one over [initial].
  final TextEditingController Function()? controller;

  /// Whether the editor takes the block's place (a block edited in edit
  /// mode) instead of standing below it.
  final bool inPlace;

  /// The field's label, or null for the plain one.
  final String? label;

  /// What the editor says when it opens (a selection cut to one block), or
  /// null.
  final String? notice;

  /// The block's index.
  final int block;

  /// Which editor of the block (`answer:Q-1`, `comment:C-2`, `add`, ...).
  final String key;

  /// The text it opens with.
  final String initial;

  /// Writes the value; answers what to show when it did not close.
  final Future<String?> Function(String value) save;
}

/// What the rendered review notation can ask the view to do. Null in the
/// render context when the browser cannot change the document.
class MdReviewActions {
  /// The actions over [texts].
  const MdReviewActions({
    required this.texts,
    required this.readOnly,
    required this.editor,
    required this.onMark,
    required this.onAnswer,
    required this.onOption,
    required this.onProposal,
    required this.onAddComment,
    required this.onEditComment,
    required this.onRemoveComment,
    required this.onChip,
    required this.onThread,
    required this.onCloseEditor,
    this.editMode = false,
    this.onEditBlock,
    this.isEditable,
    this.onKeepOpen,
    this.onConflict,
  });

  /// The question on [line] is to be answered `open:` with the members'
  /// positions (Keep open…).
  final void Function(int block, int line)? onKeepOpen;

  /// The conflict on [line]: `decide` with alternative [letter] (`base`),
  /// `rewrite` (the editor starting from [letter]'s text) or `open`.
  final void Function(int block, int line, String action, String? letter)?
  onConflict;

  /// Whether block [block] is edited in place in edit mode.
  final bool Function(int block)? isEditable;

  /// Whether blocks are edited in place (edit mode).
  final bool editMode;

  /// Block [block] is to be edited in place, or null when it cannot be.
  final void Function(int block)? onEditBlock;

  /// An action on inline comment [thread] of block [block]: `answer`,
  /// `resolve`, `reopen`, `remove`.
  final void Function(int block, MdInlineThread thread, String action) onThread;

  /// The component's texts and grades.
  final MdBrowserTexts texts;

  /// Whether nothing may be typed (marks are still decided).
  final bool readOnly;

  /// The editor open, or null.
  final MdOpenEditor? editor;

  /// A mark (index [mark] of block [block]) was tapped at [at].
  final void Function(int block, int mark, Offset at) onMark;

  /// The answer field of the question on [line] was opened.
  final void Function(int block, int line) onAnswer;

  /// Option [letter] of the question on [line] was picked.
  final void Function(int line, String letter) onOption;

  /// The proposed answer of the question on [line]: `accept`, `edit`,
  /// `discard`.
  final void Function(int block, int line, String action) onProposal;

  /// A comment is to be added after block [block].
  final void Function(int block) onAddComment;

  /// The comment on [line] is to be edited.
  final void Function(int block, int line) onEditComment;

  /// The comment on [line] is to be removed.
  final void Function(int line) onRemoveComment;

  /// The chip of member [id] was tapped at [at].
  final void Function(String id, Offset at) onChip;

  /// The editor is closed without saving.
  final VoidCallback onCloseEditor;

  /// The grade of element [id]; typed actions of a read-only document are
  /// shown inactive.
  TomAuthState grade(String id, {bool typed = false}) {
    final g = texts.auth(id);
    if (typed && readOnly && g.isVisible) return TomAuthState.disabled;
    return g;
  }

  /// An icon button of element [id] (its tooltip [tooltip]) doing [onPressed].
  Widget iconButton(
    String id,
    String tooltip,
    IconData icon,
    VoidCallback onPressed, {
    bool typed = false,
  }) {
    final g = grade(id, typed: typed);
    if (!g.isVisible) return const SizedBox.shrink();
    return IconButton(
      key: ValueKey('md-action-$id'),
      iconSize: 16,
      visualDensity: VisualDensity.compact,
      tooltip: tooltip,
      onPressed: g.isInteractive ? onPressed : null,
      icon: Icon(icon),
    );
  }
}

/// The editor of an answer, a comment or a proposal, in place: the text,
/// Save and Cancel, and what went wrong.
class MdInlineEditor extends StatefulWidget {
  /// The editor [editor].
  const MdInlineEditor({
    super.key,
    required this.editor,
    required this.texts,
    required this.onClose,
  });

  /// What it edits.
  final MdOpenEditor editor;

  /// The component's texts.
  final MdBrowserTexts texts;

  /// Closes it.
  final VoidCallback onClose;

  @override
  State<MdInlineEditor> createState() => _MdInlineEditorState();
}

class _MdInlineEditorState extends State<MdInlineEditor> {
  late final _text =
      widget.editor.controller?.call() ??
      TextEditingController(text: widget.editor.initial);
  late String? _status = widget.editor.notice;
  var _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final message = await widget.editor.save(_text.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final texts = widget.texts;
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey('md-inline-editor'),
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.primary),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('md-inline-editor-text'),
            controller: _text,
            autofocus: true,
            minLines: 2,
            maxLines: widget.editor.inPlace ? 30 : 12,
            decoration: InputDecoration(
              labelText:
                  widget.editor.label ?? texts.text('editor.textField.label'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              FilledButton(
                key: const ValueKey('md-inline-editor-save'),
                onPressed: _busy ? null : _save,
                child: Text(texts.text('editor.saveButton.label')),
              ),
              const SizedBox(width: 8),
              TextButton(
                key: const ValueKey('md-inline-editor-cancel'),
                onPressed: _busy ? null : widget.onClose,
                child: Text(texts.text('editor.cancelButton.label')),
              ),
              const SizedBox(width: 12),
              if (_status != null)
                Expanded(
                  child: Text(
                    _status!,
                    key: const ValueKey('md-inline-editor-status'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
