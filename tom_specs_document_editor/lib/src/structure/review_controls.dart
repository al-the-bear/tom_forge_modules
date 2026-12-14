import 'package:flutter/material.dart';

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

  /// Set while the user may only read the document: both controls are
  /// inert and show this text as their tooltip (Forge's not-permitted
  /// tooltip); the scope dot and the summary still show the review state.
  final String? notPermittedTooltip;

  const ReviewControls({
    super.key,
    required this.store,
    required this.path,
    required this.nodeLabel,
    this.notPermittedTooltip,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mutedColor = theme.colorScheme.onSurfaceVariant;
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
            Tooltip(
              message: notPermittedTooltip ?? _tooltip(entry),
              child: InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: notPermittedTooltip != null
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
            Tooltip(
              message:
                  notPermittedTooltip ??
                  (reviewed ? 'Reviewed — click to clear' : 'Mark as reviewed'),
              child: InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: notPermittedTooltip != null
                    ? null
                    : () => store.update(path, (e) => e.reviewed = !e.reviewed),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 2,
                  ),
                  child: Icon(
                    reviewed ? Icons.check_circle : Icons.check_circle_outline,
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
    if (entry.scope != ReviewScope.none) parts.add(entry.scope.label);
    if (entry.stopHere) parts.add('stop');
    if (entry.addDetails) parts.add('+details');
    if (entry.mustBeList) parts.add('must-be-list');
    if (entry.singleEntry) parts.add('single-entry');
    if (entry.mustBeContentString) parts.add('content-not-form');
    if (entry.convertFormToContent) parts.add('→content-subsection');
    if (entry.comment.trim().isNotEmpty) {
      var c = entry.comment.trim().replaceAll('\n', ' ');
      if (c.length > 60) c = '${c.substring(0, 60)}…';
      parts.add('“$c”');
    }
    return parts.join(' · ');
  }

  String _tooltip(ReviewEntry? entry) {
    if (entry == null || entry.isEmpty) return 'Not reviewed — click to set';
    final summary = _summary(entry);
    return summary.isEmpty ? 'Edit review' : summary;
  }

  void _openDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) =>
          _ReviewDialog(store: store, path: path, nodeLabel: nodeLabel),
    );
  }
}

/// Editing dialog for a single node's review entry. Each change is written
/// straight through to the store (which persists immediately).
class _ReviewDialog extends StatefulWidget {
  final ReviewStore store;
  final String path;
  final String nodeLabel;

  const _ReviewDialog({
    required this.store,
    required this.path,
    required this.nodeLabel,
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
    return AlertDialog(
      title: const Text('Review node'),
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
              const Text(
                'Scope',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              RadioGroup<ReviewScope>(
                groupValue: entry.scope,
                onChanged: (value) {
                  if (value == null) return;
                  widget.store.update(widget.path, (e) => e.scope = value);
                  setState(() {});
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final scope in ReviewScope.values)
                      RadioListTile<ReviewScope>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: scope,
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
                            Text(scope.label),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 20),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: entry.stopHere,
                title: const Text('Stop here'),
                subtitle: const Text('Do not descend further into this branch'),
                onChanged: (value) {
                  widget.store.update(
                    widget.path,
                    (e) => e.stopHere = value ?? false,
                  );
                  setState(() {});
                },
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: entry.addDetails,
                title: const Text('Add details'),
                subtitle: const Text('This node needs further specification'),
                onChanged: (value) {
                  widget.store.update(
                    widget.path,
                    (e) => e.addDetails = value ?? false,
                  );
                  setState(() {});
                },
              ),
              const Divider(height: 20),
              const Text(
                'Structure',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: entry.mustBeList,
                title: const Text('Must be a list'),
                onChanged: (value) {
                  widget.store.update(
                    widget.path,
                    (e) => e.mustBeList = value ?? false,
                  );
                  setState(() {});
                },
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: entry.singleEntry,
                title: const Text('Is only a single entry (not a list)'),
                onChanged: (value) {
                  widget.store.update(
                    widget.path,
                    (e) => e.singleEntry = value ?? false,
                  );
                  setState(() {});
                },
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: entry.mustBeContentString,
                title: const Text(
                  'Must be a content string (not a form field)',
                ),
                onChanged: (value) {
                  widget.store.update(
                    widget.path,
                    (e) => e.mustBeContentString = value ?? false,
                  );
                  setState(() {});
                },
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: entry.convertFormToContent,
                title: const Text(
                  'Convert form field → content string subsection',
                ),
                onChanged: (value) {
                  widget.store.update(
                    widget.path,
                    (e) => e.convertFormToContent = value ?? false,
                  );
                  setState(() {});
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _comment,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Comment',
                  border: OutlineInputBorder(),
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
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
