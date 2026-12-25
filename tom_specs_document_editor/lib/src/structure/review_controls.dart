import 'package:material_ui/material_ui.dart';

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;

import '../specs_document_editor_texts.dart';
import 'review_store.dart';

/// Colour associated with each review scope, used for the indicator dot.
///
/// Ported from the prototype (step 10). The scope accent colours read on both
/// light and dark surfaces, so they are kept as-is; the surrounding chrome is
/// theme-derived for the dark Forge shell.
Color scopeColor(ReviewScope scope) {
  switch (scope) {
    case ReviewScope.none:
      return Colors.grey.shade400;
    case ReviewScope.onlyThisDocument:
      return Colors.blue.shade400;
    case ReviewScope.global:
      return Colors.green.shade400;
    case ReviewScope.globalWithAdaptations:
      return Colors.orange.shade400;
  }
}

/// Inline review controls shown on every tree node, immediately behind its
/// headline.
///
/// Layout: an **edit** button (scope dot + pencil — opens the flags/comment
/// dialog), a separate **reviewed** checkmark toggle (progress tracking), and a
/// compact **summary** of the comment and any checked boxes. All three reflect
/// the live [ReviewEntry] for [path] and update when the store changes.
class ReviewControls extends StatelessWidget {
  final ReviewStore store;
  final String path;
  final String nodeLabel;

  /// The editor's texts and grades (the document controller's, or one made
  /// in the scope the host mounts `tom_specs_document_editor` under).
  final SpecDocumentTexts texts;

  /// Set while the user may only read the document: both controls are
  /// inert and show this text as their tooltip (Forge's not-permitted
  /// tooltip); the scope dot and the summary still show the review state.
  final String? notPermittedTooltip;

  const ReviewControls({
    super.key,
    required this.store,
    required this.path,
    required this.nodeLabel,
    required this.texts,
    this.notPermittedTooltip,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mutedColor = theme.colorScheme.onSurfaceVariant;
    final edit = texts.auth('review.editIconButton');
    final toggle = texts.auth('review.reviewedIconButton');
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final entry = store.entryFor(path);
        final scope = entry?.scope ?? ReviewScope.none;
        final reviewed = entry?.reviewed ?? false;
        final summary = _summary(entry);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (edit.isVisible)
              Tooltip(
                message: notPermittedTooltip ?? _tooltip(entry),
                child: InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: notPermittedTooltip != null || !edit.isInteractive
                      ? null
                      : () => _openDialog(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _dot(scope, entry?.stopHere ?? false),
                        const SizedBox(width: 2),
                        Icon(Icons.edit_note, size: 16, color: mutedColor),
                      ],
                    ),
                  ),
                ),
              ),
            if (toggle.isVisible)
              Tooltip(
                message:
                    notPermittedTooltip ??
                    (reviewed
                        ? texts.text('review.reviewedMessage.text')
                        : texts.text('review.reviewedIconButton.tooltip')),
                child: InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: notPermittedTooltip != null || !toggle.isInteractive
                      ? null
                      : () =>
                            store.update(path, (e) => e.reviewed = !e.reviewed),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 2,
                    ),
                    child: Icon(
                      reviewed
                          ? Icons.check_circle
                          : Icons.check_circle_outline,
                      size: 17,
                      color: reviewed ? Colors.green.shade400 : mutedColor,
                    ),
                  ),
                ),
              ),
            if (summary.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  summary,
                  style: TextStyle(fontSize: 11, color: mutedColor),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _dot(ReviewScope scope, bool stopHere) {
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: scopeColor(scope),
        shape: BoxShape.circle,
        border: stopHere
            ? Border.all(color: Colors.red.shade400, width: 2.5)
            : Border.all(color: Colors.white24, width: 1),
      ),
    );
  }

  /// One-line summary of the comment and checked boxes, shown behind the
  /// buttons.
  String _summary(ReviewEntry? entry) {
    if (entry == null || entry.isEmpty) return '';
    final parts = <String>[];
    if (entry.scope != ReviewScope.none) {
      parts.add(reviewScopeLabel(entry.scope, texts));
    }
    if (entry.stopHere) {
      parts.add(texts.text('review.summary.stopText.label'));
    }
    if (entry.addDetails) {
      parts.add(texts.text('review.summary.detailsText.label'));
    }
    if (entry.mustBeList) {
      parts.add(texts.text('review.summary.listText.label'));
    }
    if (entry.singleEntry) {
      parts.add(texts.text('review.summary.singleText.label'));
    }
    if (entry.mustBeContentString) {
      parts.add(texts.text('review.summary.contentText.label'));
    }
    if (entry.convertFormToContent) {
      parts.add(texts.text('review.summary.subsectionText.label'));
    }
    if (entry.comment.trim().isNotEmpty) {
      var c = entry.comment.trim().replaceAll('\n', ' ');
      if (c.length > 60) c = '${c.substring(0, 60)}…';
      parts.add(
        texts.text('review.summary.commentText.label', params: {'comment': c}),
      );
    }
    return parts.join(' · ');
  }

  String _tooltip(ReviewEntry? entry) {
    if (entry == null || entry.isEmpty) {
      return texts.text('review.notReviewedMessage.text');
    }
    final summary = _summary(entry);
    return summary.isEmpty
        ? texts.text('review.editIconButton.tooltip')
        : summary;
  }

  void _openDialog(BuildContext context) {
    if (!texts.auth('review.reviewDialog').isVisible) return;
    showDialog<void>(
      context: context,
      builder: (_) => _ReviewDialog(
        store: store,
        path: path,
        nodeLabel: nodeLabel,
        texts: texts,
      ),
    );
  }
}

/// The grade of [scope]'s choice in the review dialog.
TomAuthState reviewScopeGrade(ReviewScope scope, SpecDocumentTexts texts) =>
    switch (scope) {
      ReviewScope.none => texts.auth('review.undecidedRadio'),
      ReviewScope.onlyThisDocument => texts.auth('review.thisDocumentRadio'),
      ReviewScope.global => texts.auth('review.globalRadio'),
      ReviewScope.globalWithAdaptations => texts.auth('review.adaptedRadio'),
    };

/// The label of [scope] in [texts]: the review dialog's scope choice.
String reviewScopeLabel(
  ReviewScope scope,
  SpecDocumentTexts texts,
) => switch (scope) {
  ReviewScope.none => texts.text('review.undecidedRadio.label'),
  ReviewScope.onlyThisDocument => texts.text('review.thisDocumentRadio.label'),
  ReviewScope.global => texts.text('review.globalRadio.label'),
  ReviewScope.globalWithAdaptations => texts.text('review.adaptedRadio.label'),
};

/// Editing dialog for a single node's review entry. Each change is written
/// straight through to the store (which persists immediately).
class _ReviewDialog extends StatefulWidget {
  final ReviewStore store;
  final String path;
  final String nodeLabel;
  final SpecDocumentTexts texts;

  const _ReviewDialog({
    required this.store,
    required this.path,
    required this.nodeLabel,
    required this.texts,
  });

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  late final TextEditingController _comment;

  @override
  void initState() {
    super.initState();
    final entry = widget.store.entryFor(widget.path);
    _comment = TextEditingController(text: entry?.comment ?? '');
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  ReviewEntry get _current =>
      widget.store.entryFor(widget.path) ?? ReviewEntry();

  @override
  Widget build(BuildContext context) {
    final entry = _current;
    final theme = Theme.of(context);
    final texts = widget.texts;
    // Every choice of the dialog changes the review: one grade for the
    // dialog's inputs (inert below `full`).
    final editable = texts.auth('review.reviewDialog').isInteractive;
    void Function(T?)? onChange<T>(void Function(T?) change) =>
        editable ? change : null;
    Widget flag(
      TomAuthState grade,
      String label,
      bool value,
      void Function(ReviewEntry, bool) set, {
      String? subtitle,
    }) => !grade.isVisible
        ? const SizedBox.shrink()
        : CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: value,
            title: Text(label),
            subtitle: subtitle == null ? null : Text(subtitle),
            onChanged: grade.isInteractive
                ? onChange<bool>((v) {
                    widget.store.update(widget.path, (e) => set(e, v ?? false));
                    setState(() {});
                  })
                : null,
          );
    return AlertDialog(
      title: Text(texts.text('review.reviewDialog.title')),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.nodeLabel,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              SelectableText(
                widget.path,
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFamily: 'monospace',
                ),
              ),
              const Divider(height: 20),
              Text(
                texts.text('review.scopeText.label'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              RadioGroup<ReviewScope>(
                groupValue: entry.scope,
                onChanged: (value) {
                  if (value == null || !editable) return;
                  widget.store.update(widget.path, (e) => e.scope = value);
                  setState(() {});
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final scope in ReviewScope.values)
                      if (reviewScopeGrade(scope, texts).isVisible)
                        RadioListTile<ReviewScope>(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: scope,
                          enabled:
                              editable &&
                              reviewScopeGrade(scope, texts).isInteractive,
                          title: Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: scopeColor(scope),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(reviewScopeLabel(scope, texts)),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
              const Divider(height: 20),
              flag(
                texts.auth('review.stopHereCheckbox'),
                texts.text('review.stopHereCheckbox.label'),
                entry.stopHere,
                (e, v) => e.stopHere = v,
                subtitle: texts.text('review.stopHereCheckbox.subtitle'),
              ),
              flag(
                texts.auth('review.addDetailsCheckbox'),
                texts.text('review.addDetailsCheckbox.label'),
                entry.addDetails,
                (e, v) => e.addDetails = v,
                subtitle: texts.text('review.addDetailsCheckbox.subtitle'),
              ),
              const Divider(height: 20),
              Text(
                texts.text('review.structureText.label'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              flag(
                texts.auth('review.mustBeListCheckbox'),
                texts.text('review.mustBeListCheckbox.label'),
                entry.mustBeList,
                (e, v) => e.mustBeList = v,
              ),
              flag(
                texts.auth('review.singleEntryCheckbox'),
                texts.text('review.singleEntryCheckbox.label'),
                entry.singleEntry,
                (e, v) => e.singleEntry = v,
              ),
              flag(
                texts.auth('review.contentStringCheckbox'),
                texts.text('review.contentStringCheckbox.label'),
                entry.mustBeContentString,
                (e, v) => e.mustBeContentString = v,
              ),
              flag(
                texts.auth('review.convertToContentCheckbox'),
                texts.text('review.convertToContentCheckbox.label'),
                entry.convertFormToContent,
                (e, v) => e.convertFormToContent = v,
              ),
              const SizedBox(height: 8),
              if (texts.auth('review.commentField').isVisible)
                TextField(
                  controller: _comment,
                  minLines: 2,
                  maxLines: 5,
                  readOnly:
                      !editable ||
                      !texts.auth('review.commentField').isInteractive,
                  decoration: InputDecoration(
                    labelText: texts.text('review.commentField.label'),
                    border: const OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                  onChanged: (value) {
                    widget.store.update(widget.path, (e) => e.comment = value);
                  },
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (texts.auth('common.closeButton').isVisible)
          TextButton(
            onPressed: texts.auth('common.closeButton').isInteractive
                ? () => Navigator.of(context).pop()
                : null,
            child: Text(texts.text('common.closeButton.label')),
          ),
      ],
    );
  }
}
