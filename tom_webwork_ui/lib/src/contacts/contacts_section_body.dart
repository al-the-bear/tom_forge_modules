/// The contacts section's body (D41 §2.1, §4, §7; MIME type
/// `application/vnd.tom.webwork.contacts+yaml`): `tom_contacts_ui`'s contact
/// list beside a contact — its view, or its editor — over the section's
/// records.
///
/// - **Writes** go through the D2 §2.3 mutation API, one undoable step each:
///   a contact saved (`webworkPutContact`), deleted (`webworkRemoveContact`),
///   an import applied. Records that do not read are kept as written.
/// - **Import** reads a `.vcf` file the host lets the user pick (pasted text
///   where it has no file dialog), shows the review — new, updated,
///   unchanged, not readable — and applies it as one step.
/// - **Export** writes a contact, the list shown or a group as one `.vcf`
///   file through the host's Save as (the clipboard where it has none).
/// - **Read-only** (the read grade, a locked KDBX document, an embed): the
///   contacts are shown, Export stays, nothing is edited.
/// - **Narrow** (a phone): list, then the contact, with Back.
///
/// The actions are also the frame's commands (`actions.importVcfAction`,
/// `exportVcfAction`, `deleteContactAction`), each checked when it runs.
library;

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_contacts_ui/tom_contacts_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../content/attachment.dart';
import '../content/content_view_registry.dart';
import '../texts/package_scope.dart';
import 'contacts_state.dart';

/// The width below which the list and the contact are shown one at a time.
const double webworkContactsNarrowWidth = 640;

/// The body of a contacts section.
class WebworkContactsSectionBody extends StatefulWidget {
  const WebworkContactsSectionBody({super.key, required this.data});

  final WebworkContentViewContext data;

  static const emptyKey = Key('webwork-contacts-choose');
  static const searchKey = Key('webwork-contacts-search');
  static const backKey = Key('webwork-contacts-back');
  static const pasteFieldKey = Key('webwork-contacts-paste-field');
  static const pasteImportKey = Key('webwork-contacts-paste-import');
  static const deleteConfirmKey = Key('webwork-contacts-delete-confirm');

  @override
  State<WebworkContactsSectionBody> createState() =>
      _WebworkContactsSectionBodyState();
}

class _WebworkContactsSectionBodyState
    extends State<WebworkContactsSectionBody> {
  WebworkContactsSelection? _own;

  /// The selection the last build showed: the area's, else the body's own.
  WebworkContactsSelection? _shown;
  final _search = TextEditingController();
  StreamSubscription<WebworkChangeEvent>? _changes;
  VoidCallback? _withdrawCommands;

  WebworkContentViewContext get _data => widget.data;

  WebworkSection get _section =>
      _data.document.sections[_data.section.id] ?? _data.section;

  bool get _readOnly => _data.readOnly;

  ForgeTextScope get _texts => ForgeTextScope(webworkUiScope());

  @override
  void initState() {
    super.initState();
    _changes = _data.document.changes.listen((event) {
      if (mounted && event.sectionId == _data.section.id) setState(() {});
    });
    _withdrawCommands = _data.onFrameCommands?.call(_commands);
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    _withdrawCommands?.call();
    _own?.dispose();
    _search.dispose();
    super.dispose();
  }

  WebworkContactsSelection _selectionOf(BuildContext context) =>
      WebworkContactsSelectionScope.maybeOf(context) ??
      (_own ??= WebworkContactsSelection()..addListener(_ownChanged));

  void _ownChanged() {
    if (mounted) setState(() {});
  }

  bool _can(String action) => _texts.auth(action).isInteractive;

  bool _shows(String action) => _texts.auth(action).isVisible;

  List<WebworkFrameCommand> _commands() {
    final selection = _shown;
    final contacts = webworkContactsOf(_section);
    final shown = tomFilterContacts(
      contacts,
      group: selection?.group,
      query: selection?.query ?? '',
    );
    Contact? selected;
    for (final c in contacts) {
      if (c.uid == selection?.uid) selected = c;
    }
    return [
      if (!_readOnly && _shows('actions.importVcfAction'))
        WebworkFrameCommand(
          id: 'contacts.import',
          label: _texts.text('actions.importVcfAction.label'),
          enabled: _can('actions.importVcfAction'),
          run: _import,
        ),
      if (_shows('actions.exportVcfAction'))
        WebworkFrameCommand(
          id: 'contacts.export',
          label: _texts.text('actions.exportVcfAction.label'),
          enabled: _can('actions.exportVcfAction') && shown.isNotEmpty,
          run: () => _export(
            selected == null ? shown : [selected],
            selected?.displayName ?? selection?.group ?? _section.headline,
          ),
        ),
      if (!_readOnly && _shows('actions.deleteContactAction'))
        WebworkFrameCommand(
          id: 'contacts.delete',
          label: _texts.text('actions.deleteContactAction.label'),
          enabled: _can('actions.deleteContactAction') && selected != null,
          run: () async {
            if (selected != null && selection != null) {
              await _delete(selected, selection);
            }
          },
        ),
    ];
  }

  // ── Acts ─────────────────────────────────────────────────────────────

  void _save(Contact? contact, WebworkContactsSelection selection) {
    if (contact == null || _readOnly) {
      selection.done();
      return;
    }
    webworkPutContact(_section, contact);
    _data.onChanged?.call();
    selection.done(contact.uid);
  }

  Future<void> _delete(
    Contact contact,
    WebworkContactsSelection selection,
  ) async {
    if (_readOnly || !_can('actions.deleteContactAction')) return;
    final texts = _texts;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          texts.text(
            'contacts.deleteDialog.title',
            params: {'name': contact.displayName},
          ),
        ),
        content: Text(texts.text('contacts.deleteDialogText.label')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(texts.text('contacts.cancelButton.label')),
          ),
          FilledButton(
            key: WebworkContactsSectionBody.deleteConfirmKey,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(texts.text('contacts.deleteButton.label')),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    webworkRemoveContact(_section, contact.uid);
    _data.onChanged?.call();
    selection.select(null);
  }

  Future<void> _import() async {
    if (_readOnly || !_can('actions.importVcfAction')) return;
    final host = _data.scope.host;
    final texts = _texts;
    String? text;
    if (host?.filePick case final pick?) {
      final file = await pick.pickFile(
        label: texts.text('contacts.vcfFilesText.label'),
        extensions: const ['vcf', 'vcard'],
      );
      if (file == null) return;
      text = utf8.decode(file.bytes, allowMalformed: true);
    } else {
      text = await _paste();
    }
    if (text == null || !mounted) return;
    final import = webworkPlanContactsImport(_section, text);
    final apply = await webworkInPackageScope(
      'tom_contacts_ui',
      () => showTomVcfImportReview(context, plan: import.plan),
    );
    if (!apply || !mounted) return;
    import.apply();
    _data.onChanged?.call();
    host?.notice(
      context,
      texts.text(
        'contacts.importedMessage.text',
        params: {
          'added': '${import.added}',
          'updated': '${import.updated}',
          'problems': '${import.problems}',
        },
      ),
      kind: 'contacts-imported',
    );
  }

  Future<String?> _paste() {
    final texts = _texts;
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(texts.text('contacts.pasteDialog.title')),
        content: SizedBox(
          width: 480,
          child: TextField(
            key: WebworkContactsSectionBody.pasteFieldKey,
            controller: controller,
            minLines: 6,
            maxLines: 14,
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: InputDecoration(
              labelText: texts.text('contacts.pasteField.label'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(texts.text('contacts.cancelButton.label')),
          ),
          FilledButton(
            key: WebworkContactsSectionBody.pasteImportKey,
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: Text(texts.text('contacts.importButton.label')),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  Future<void> _export(List<Contact> contacts, String name) async {
    if (contacts.isEmpty || !_can('actions.exportVcfAction')) return;
    final host = _data.scope.host;
    final texts = _texts;
    final vcf = tomContactsVcf(contacts);
    if (host?.attachmentActions case final actions?) {
      final where = await actions.saveAs(
        WebworkAttachmentFile(
          name: tomContactsVcfFileName(name),
          mimeType: 'text/vcard',
          bytes: utf8.encode(vcf),
        ),
      );
      if (where == null || !mounted) return;
      host!.notice(
        context,
        texts.text('contacts.exportedMessage.text', params: {'where': where}),
        kind: 'contacts-exported',
      );
      return;
    }
    if (host == null) return;
    await host.clipboard.setText(vcf);
    if (!mounted) return;
    host.notice(
      context,
      texts.text('contacts.copiedMessage.text'),
      kind: 'contacts-exported',
    );
  }

  // ── Building ─────────────────────────────────────────────────────────

  /// An embed (D6 §3.3: a view of a section that lives elsewhere): the
  /// contacts by name with their first address, laid out at its height.
  Widget _embedded() {
    final contacts = [...webworkContactsOf(_section)]
      ..sort((a, b) => a.displayName.compareTo(b.displayName));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final contact in contacts)
          ListTile(
            key: ValueKey('webwork-contacts-embedded-${contact.uid}'),
            dense: true,
            leading: const Icon(Icons.person_outline, size: 18),
            title: Text(contact.displayName),
            subtitle: switch (webworkContactAddress(contact)) {
              final address? => Text(address),
              null => null,
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_data.depth > 0) return _embedded();
    final inArea = WebworkContactsSelectionScope.maybeOf(context) != null;
    final selection = _shown = _selectionOf(context);
    final contacts = webworkContactsOf(_section);
    Contact? selected;
    for (final c in contacts) {
      if (c.uid == selection.uid) selected = c;
    }
    final canEdit = !_readOnly;
    final now = _data.scope.host?.clock.now() ?? DateTime.now();
    final contactList = webworkInPackageScope(
      'tom_contacts_ui',
      () => TomContactList(
        contacts: contacts,
        selectedUid: selection.uid,
        group: selection.group,
        query: selection.query,
        onSelect: (c) => selection.select(c.uid),
        onGroup: selection.showGroup,
        onNew: canEdit ? selection.create : null,
        onImport: canEdit && _shows('actions.importVcfAction') ? _import : null,
        onExport: _shows('actions.exportVcfAction')
            ? (shown) => _export(shown, selection.group ?? _section.headline)
            : null,
      ),
    );
    // The Contacts area searches in its Search tab; a tab searches here.
    final list = inArea
        ? contactList
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: TextField(
                  key: WebworkContactsSectionBody.searchKey,
                  controller: _search,
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search),
                    hintText: _texts.text('contacts.searchField.label'),
                  ),
                  onChanged: (text) => selection.query = text,
                ),
              ),
              Expanded(child: contactList),
            ],
          );
    final Widget? detail;
    if (selection.creating && canEdit) {
      detail = webworkInPackageScope(
        'tom_contacts_ui',
        () => TomContactEditor(
          key: const ValueKey('webwork-contacts-new'),
          now: now,
          onDone: (c) => _save(c, selection),
        ),
      );
    } else if (selected != null && selection.editing && canEdit) {
      final contact = selected;
      detail = webworkInPackageScope(
        'tom_contacts_ui',
        () => TomContactEditor(
          key: ValueKey('webwork-contacts-edit-${contact.uid}'),
          contact: contact,
          now: now,
          onDone: (c) => _save(c, selection),
        ),
      );
    } else if (selected != null) {
      final contact = selected;
      detail = webworkInPackageScope(
        'tom_contacts_ui',
        () => TomContactView(
          key: ValueKey('webwork-contacts-view-${contact.uid}'),
          contact: contact,
          onEdit: canEdit ? selection.edit : null,
          onExport: _shows('actions.exportVcfAction')
              ? () => _export([contact], contact.displayName)
              : null,
          onDelete: canEdit && _shows('actions.deleteContactAction')
              ? () => _delete(contact, selection)
              : null,
        ),
      );
    } else {
      detail = null;
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < webworkContactsNarrowWidth) {
          if (detail == null) return list;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: IconButton(
                  key: WebworkContactsSectionBody.backKey,
                  tooltip: _texts.text('contacts.backIconButton.tooltip'),
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => selection.select(null),
                ),
              ),
              Expanded(child: detail),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 320, child: list),
            const VerticalDivider(width: 1),
            Expanded(
              child:
                  detail ??
                  Center(
                    child: Text(
                      _texts.text('contacts.chooseContactText.label'),
                      key: WebworkContactsSectionBody.emptyKey,
                    ),
                  ),
            ),
          ],
        );
      },
    );
  }
}
