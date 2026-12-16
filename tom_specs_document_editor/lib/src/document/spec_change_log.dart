// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The change log of a document being edited (`tom_specs_editor_specification.md`
/// §9): every mutation the controller makes — a person's or an agent's —
/// with the turn and tool call it belongs to, the value before and after the
/// edit and the value at the last save, for a host's three-way review. The
/// package names no agent: a host maps the entries to its own review panel.
library;

import 'package:flutter/foundation.dart';

import '../specs_document_editor_texts.dart';

/// What a change did.
enum SpecChangeKind {
  /// A section's content was set.
  content,

  /// A form field was set.
  formField,

  /// A list item was added.
  listAdd,

  /// A list item was removed.
  listRemove,

  /// A structural-review decision was recorded.
  review,
}

/// A pane of the three-way review (`tom_specs_editor_specification.md` §9).
enum SpecReviewPane {
  /// The value at the last save.
  base,

  /// The value this edit wrote.
  thisEdit,

  /// The value now.
  current,
}

/// One change of the document.
class SpecChange {
  /// A change.
  SpecChange({
    required this.id,
    required this.sectionId,
    required this.kind,
    required this.turnId,
    this.field,
    this.beforeThisEdit,
    this.afterThisEdit,
    this.baseAtLastSave,
    this.toolCallId,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  /// Its id in the log.
  final String id;

  /// The storage path of the section changed.
  final String sectionId;

  /// What it did.
  final SpecChangeKind kind;

  /// The form field, for [SpecChangeKind.formField].
  final String? field;

  /// The value before this edit.
  final String? beforeThisEdit;

  /// The value this edit wrote.
  final String? afterThisEdit;

  /// The value at the last save.
  final String? baseAtLastSave;

  /// When it was made.
  final DateTime timestamp;

  /// The turn it belongs to: an agent's turn, or the person's edit.
  final String turnId;

  /// The agent's tool call that made it, or null.
  final String? toolCallId;

  /// The value [pane] shows; [current] is the value now.
  String? valueForPane(SpecReviewPane pane, {String? current}) =>
      switch (pane) {
        SpecReviewPane.base => baseAtLastSave,
        SpecReviewPane.thisEdit => afterThisEdit,
        SpecReviewPane.current => current,
      };

  /// A one-line description, in the editor's [texts].
  String summary(SpecDocumentTexts texts) => switch (kind) {
    SpecChangeKind.content => texts.text('changes.contentMessage.text'),
    SpecChangeKind.formField =>
      field == null
          ? texts.text('changes.formFieldMessage.text')
          : texts.text(
              'changes.namedFormFieldMessage.text',
              params: {'field': field},
            ),
    SpecChangeKind.listAdd => texts.text('changes.listAddMessage.text'),
    SpecChangeKind.listRemove => texts.text('changes.listRemoveMessage.text'),
    SpecChangeKind.review => texts.text('changes.reviewMessage.text'),
  };
}

/// The changes of one turn.
class SpecChangeGroup {
  /// The changes of [turnId].
  SpecChangeGroup({required this.turnId, required this.entries});

  /// The turn.
  final String turnId;

  /// Its changes, oldest first.
  final List<SpecChange> entries;

  /// When the turn's first change was made.
  DateTime get startedAt => entries.first.timestamp;
}

/// The changes since the last save, in order.
class SpecChangeLog extends ChangeNotifier {
  final List<SpecChange> _entries = [];

  /// The changes, oldest first.
  List<SpecChange> get entries => List.unmodifiable(_entries);

  /// The changes, newest first.
  List<SpecChange> get entriesNewestFirst => _entries.reversed.toList();

  /// Whether nothing changed.
  bool get isEmpty => _entries.isEmpty;

  /// How many changes there are.
  int get length => _entries.length;

  /// The changes by turn, the newest turn first.
  List<SpecChangeGroup> get groups {
    final order = <String>[];
    final byTurn = <String, List<SpecChange>>{};
    for (final e in _entries) {
      byTurn
          .putIfAbsent(e.turnId, () {
            order.add(e.turnId);
            return [];
          })
          .add(e);
    }
    return [
      for (final turnId in order.reversed)
        SpecChangeGroup(turnId: turnId, entries: byTurn[turnId]!),
    ];
  }

  /// Records [entry].
  void record(SpecChange entry) {
    _entries.add(entry);
    notifyListeners();
  }

  /// Forgets every change (a save, a load).
  void reset() {
    if (_entries.isEmpty) return;
    _entries.clear();
    notifyListeners();
  }

  /// The change with [id], or null.
  SpecChange? byId(String id) {
    for (final e in _entries) {
      if (e.id == id) return e;
    }
    return null;
  }
}
