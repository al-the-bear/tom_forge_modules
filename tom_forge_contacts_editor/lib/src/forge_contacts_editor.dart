import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_contacts_ui/tom_contacts_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show EditorCapabilities, EditorStateSnapshot, StandardEditingActions;
import 'package:tom_forge_core/tom_forge_core.dart' show FileHandlingResult;
import 'package:tom_forge_kit/tom_forge_kit.dart';

import 'contacts_editor_type.dart';

/// A vCard file in the contacts widgets of `tom_contacts_ui`, as a Forge
/// editor: the file's cards read into contacts (`VCardCodec`), shown as the
/// contact list beside the selected contact, created, edited and deleted
/// there, and written back as vCard when the application saves
/// ([getContent]). A card the codec reads with problems keeps what it could
/// read; properties the record does not name are kept as they were.
///
/// **History.** Every change of the contacts (a new, edited or deleted
/// contact) is one step; *Undo* and *Redo* are the kit's standard editing
/// actions.
///
/// **Read.** While the user may only read the file
/// ([authorizationReadOnly]) the list offers no *New*, the view no *Edit*
/// and no *Delete*, an open editor shows read-only, and *Undo* and *Redo*
/// are refused.
class ForgeContactsEditor extends ForgeEditor implements ForgeEditorOfType {
  ForgeContactsEditor({
    required this.uri,
    required String content,
    required this.module,
    this.api,
    ForgeTextScope? textScope,
    VCardCodec? codec,
    DateTime Function()? now,
  }) : textScope = textScope ?? ForgeTextScope(),
       codec = codec ?? VCardCodec(),
       _now = now ?? DateTime.now {
    _contacts = this.codec.decode(content).contacts;
    _saved = this.codec.encode(_contacts);
    authorizationReadOnly.addListener(_changed);
  }

  @override
  final Uri uri;

  /// The module the editor belongs to.
  final ForgeKitModule module;

  /// The application, when the module is activated.
  final ForgeKitApi? api;

  /// The scope the editor's words are read and its grade checked in.
  final ForgeTextScope textScope;

  /// How the file's text becomes contacts and back.
  final VCardCodec codec;

  final DateTime Function() _now;

  late List<Contact> _contacts;
  late String _saved;
  final _undo = <List<Contact>>[];
  final _redo = <List<Contact>>[];
  final _dirty = ValueNotifier<bool>(false);
  final _states = StreamController<void>.broadcast();

  /// What the detail shows: the selected contact, an editor of it (or of a
  /// new contact), or nothing.
  final _view = ValueNotifier<_ContactsView>(const _ContactsView());

  late final _title = ValueNotifier<String>(
    uri.pathSegments.isEmpty
        ? textScope.text('editors.contactsEditor.untitledText.label')
        : uri.pathSegments.last,
  );
  final _titleExtension = ValueNotifier<String?>(null);

  /// The contacts, in the order of the file.
  List<Contact> get contacts => List.unmodifiable(_contacts);

  @override
  String get editorTypeId => forgeContactsEditorTypeId;

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  IconData get icon => Icons.contacts_outlined;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  ValueListenable<bool> get isDirty => _dirty;

  bool get _mayEdit => !authorizationReadOnly.value;

  void _changed() {
    _dirty.value = codec.encode(_contacts) != _saved;
    _states.add(null);
    _view.value = _view.value.copy();
  }

  /// Makes [next] the contacts, one step of the history.
  void _apply(List<Contact> next) {
    _undo.add(_contacts);
    _redo.clear();
    _contacts = next;
    _changed();
  }

  /// Selects [contact] (null: none) and closes an open editor.
  void select(Contact? contact) =>
      _view.value = _ContactsView(selectedUid: contact?.uid);

  /// Opens the editor of [contact], or of a new contact when null.
  void edit(Contact? contact) {
    if (!_mayEdit) return;
    _view.value = _ContactsView(
      selectedUid: contact?.uid,
      editing: true,
      editingUid: contact?.uid,
    );
  }

  /// The editor is done: [result] replaces the contact it edited, or is
  /// added when it edited a new one; null (Cancel) changes nothing.
  void finishEditing(Contact? result) {
    final view = _view.value;
    if (result == null || !_mayEdit) {
      _view.value = _ContactsView(selectedUid: view.selectedUid);
      return;
    }
    final index = _contacts.indexWhere((c) => c.uid == view.editingUid);
    _view.value = _ContactsView(selectedUid: result.uid);
    _apply([
      for (final (i, c) in _contacts.indexed) i == index ? result : c,
      if (index < 0) result,
    ]);
  }

  /// Deletes [contact].
  void delete(Contact contact) {
    if (!_mayEdit) return;
    _view.value = const _ContactsView();
    _apply([
      for (final c in _contacts)
        if (c.uid != contact.uid) c,
    ]);
  }

  @override
  Widget buildMain(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([authorizationReadOnly, _view]),
    // The widgets read their words below this adapter's scope, where the
    // applications mount tom_contacts_ui (`<this scope>.tom_contacts_ui`).
    builder: (context, _) => forgeContactsEditorScoped(textScope, () {
      final view = _view.value;
      final readOnly = !_mayEdit;
      final selected = _contacts
          .where((c) => c.uid == view.selectedUid)
          .firstOrNull;
      return Row(
        key: const Key('forge-contacts-editor'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 320,
            child: TomContactList(
              contacts: _contacts,
              selectedUid: view.selectedUid,
              onSelect: select,
              onNew: readOnly ? null : () => edit(null),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: view.editing
                ? TomContactEditor(
                    key: ValueKey('forge-contacts-editing-${view.editingUid}'),
                    contact: _contacts
                        .where((c) => c.uid == view.editingUid)
                        .firstOrNull,
                    now: _now(),
                    readOnly: readOnly,
                    onDone: finishEditing,
                  )
                : selected == null
                ? const SizedBox.shrink()
                : TomContactView(
                    contact: selected,
                    onEdit: readOnly ? null : () => edit(selected),
                    onDelete: readOnly ? null : () => delete(selected),
                  ),
          ),
        ],
      );
    }),
  );

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);

  @override
  FileHandlingResult canHandle(Uri uri) => switch (forgeExtensionOf(uri)) {
    '.vcf' || '.vcard' => FileHandlingResult.accept,
    _ => FileHandlingResult.reject,
  };

  /// The contacts as vCard 4.0: what the application saves.
  @override
  String? getContent() => codec.encode(_contacts);

  /// The file as read again (changed outside the editor): its contacts,
  /// with a fresh history.
  @override
  bool replaceContent(String content) {
    _undo.clear();
    _redo.clear();
    _contacts = codec.decode(content).contacts;
    _saved = codec.encode(_contacts);
    _view.value = const _ContactsView();
    _changed();
    return true;
  }

  @override
  void markClean() {
    _saved = codec.encode(_contacts);
    _changed();
  }

  // ── Actions ──

  @override
  Set<String> get supportedActionIds => const {
    StandardEditingActions.undoActionId,
    StandardEditingActions.redoActionId,
  };

  @override
  EditorCapabilities get capabilities => EditorCapabilities(
    hasTextBuffer: false,
    supportsUndoRedo: true,
    supportsClipboard: false,
    supportsLineEditing: false,
    supportsSelection: false,
    isReadOnly: authorizationReadOnly.value,
  );

  @override
  EditorStateSnapshot get stateSnapshot => EditorStateSnapshot(
    hasContent: _contacts.isNotEmpty,
    isEditable: _mayEdit,
    canUndo: _mayEdit && _undo.isNotEmpty,
    canRedo: _mayEdit && _redo.isNotEmpty,
  );

  @override
  bool isActionEnabled(String actionId) => switch (actionId) {
    StandardEditingActions.undoActionId => _mayEdit && _undo.isNotEmpty,
    StandardEditingActions.redoActionId => _mayEdit && _redo.isNotEmpty,
    _ => false,
  };

  @override
  bool executeAction(String actionId) {
    if (!isActionEnabled(actionId)) return false;
    if (actionId == StandardEditingActions.undoActionId) {
      _redo.add(_contacts);
      _contacts = _undo.removeLast();
    } else {
      _undo.add(_contacts);
      _contacts = _redo.removeLast();
    }
    _changed();
    return true;
  }

  @override
  Stream<void> get onStateChanged => _states.stream;
}

/// What the detail beside the list shows.
@immutable
class _ContactsView {
  const _ContactsView({
    this.selectedUid,
    this.editing = false,
    this.editingUid,
  });

  final String? selectedUid;

  /// Whether the editor is open: of [editingUid], or of a new contact when
  /// that is null.
  final bool editing;
  final String? editingUid;

  /// The same view as a new value, so its listeners redraw.
  _ContactsView copy() => _ContactsView(
    selectedUid: selectedUid,
    editing: editing,
    editingUid: editingUid,
  );
}

/// Runs [body] in the scope the contacts widgets read their words in:
/// `tom_contacts_ui` below [textScope], the adapter's.
T forgeContactsEditorScoped<T>(ForgeTextScope textScope, T Function() body) =>
    textScope.scope.runInScope(
      () => TomScope.withScope('tom_contacts_ui', body),
    );
