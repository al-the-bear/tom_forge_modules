import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_credentials_ui/tom_credentials_ui.dart';
import 'package:tom_document_format/tom_document_format.dart';
import 'package:tom_file_system/tom_file_system.dart' show TomFileConflict;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';

import 'section_document.dart';
import 'section_kind.dart';

/// The single-section documents of an application: a `.webwork` folder, a
/// `.webwork.zip` or a `.webwork.kdbx` file whose root holds one section,
/// opened in the editor of the section's kind ([ForgeSectionKind]).
///
/// **Opening.** The module claims a document of the three forms before the
/// host reads it as text ([openUri]), reads it (asking a KDBX document's key
/// with [keyFor], kept for the session), and opens it through the editor
/// picker as content of its body type — so the user's default for that type
/// decides, every module's choices for it are offered (Webwork's own editors
/// in Webforge beside the kinds'), and the choice's grade holds (a `read`
/// grade opens the editor read-only, `none` withholds it). A document with
/// more than one section, or of a kind nothing opens, is said so.
///
/// **Choices.** Each kind is offered for content of its body type
/// ([contentTypeEditorChoices]) and, under *Open With*, for a document's URI
/// ([editorChoicesFor]); a kind chosen for a document of another kind says
/// so and opens nothing.
class ForgeSectionDocumentsModule extends ForgeKitModule {
  /// The module for [kinds]. [keyFor] answers a KDBX document's key; without
  /// it the key is asked in the key dialog (`tom_credentials_ui`) over
  /// [navigatorKey]'s context, and without either a KDBX document does not
  /// open.
  ForgeSectionDocumentsModule({
    required List<ForgeSectionKind> kinds,
    this.keyFor,
    this.navigatorKey,
  }) : kinds = List.unmodifiable(kinds);

  /// The kinds this module opens.
  final List<ForgeSectionKind> kinds;

  /// A KDBX document's key, asked when it is opened.
  final ForgeSectionDocumentKey? keyFor;

  /// The navigator the key dialog is shown over.
  final GlobalKey<NavigatorState>? navigatorKey;

  ForgeKitApi? _api;
  final _editors = <Uri, ForgeEditor>{};
  final _pending = <Uri, ForgeSectionDocument>{};
  final _keys = <Uri, Credentials>{};
  StreamSubscription<Object?>? _closing;

  @override
  String get displayName => textScope.text('module.nameText.label');

  @override
  void activate(ForgeKitApi api) {
    _api = api;
    _closing = api.state.onEditorsChanged.listen((change) {
      for (final closed in change.closed) {
        _editors.removeWhere((_, editor) => identical(editor, closed));
      }
    });
  }

  @override
  void deactivate() {
    unawaited(_closing?.cancel());
    _closing = null;
    _api = null;
    _editors.clear();
    _pending.clear();
    _keys.clear();
  }

  @override
  List<ForgeEditor> get editors => List.unmodifiable(_editors.values);

  @override
  List<ForgeView> get views => const [];

  @override
  List<ForgeAction> get actions => const [];

  @override
  List<ForgeShortcutBinding> get shortcuts => const [];

  /// Whether [uri] is a document this module may open: one of the three
  /// forms, in a file system of the application.
  bool handles(Uri uri) {
    final api = _api;
    return api != null &&
        TomDocumentForm.names(uri) &&
        forgeFileSystemFor(api, uri).pathOf(uri) != null;
  }

  @override
  bool openUri(Uri uri) {
    final api = _api;
    if (api == null || !handles(uri)) return false;
    final open = _editors[uri];
    if (open != null && api.state.openEditors.contains(open)) {
      unawaited(api.editorHost.showEditor(open));
      return true;
    }
    unawaited(_route(api, uri));
    return true;
  }

  @override
  List<ForgeKitEditorChoice> editorChoicesFor(Uri uri) =>
      handles(uri) ? _choices : const [];

  @override
  List<ForgeKitEditorChoice> get contentTypeEditorChoices => _choices;

  /// An item of a known content type (a document opened as content of its
  /// body type) is offered only the kinds of that type; an item without one
  /// (*Open With* on a document) every kind ([editorChoicesFor]).
  @override
  List<ForgeKitEditorChoice> editorChoicesForContent(ForgeContentItem item) {
    if (item.contentType == null) return editorChoicesFor(item.uri);
    return [
      for (final choice in _choices)
        if (choice.acceptsContentType(item.contentType)) choice,
    ];
  }

  late final List<ForgeKitEditorChoice> _choices = [
    for (final kind in kinds)
      ForgeKitEditorChoice(
        id: kind.id,
        label: kind.labelText,
        description: kind.descriptionText,
        icon: kind.icon,
        contentTypes: [kind.bodyType],
        textScope: kind.textScope,
        open: (uri) => unawaited(_openWith(kind, uri)),
      ),
  ];

  /// Reads [uri] and opens it through the editor picker as content of its
  /// body type. A document of a body type none of this module's kinds takes
  /// is handed on first to the modules registered after this one
  /// (`ForgeKitApi.handOnUri`: in Webforge, Webwork opens it as a whole);
  /// only when none takes it does the picker offer the other modules'
  /// choices for the type, or the notice say that no editor opens it.
  Future<void> _route(ForgeKitApi api, Uri uri) async {
    final document = await _read(api, uri, handOn: true);
    if (document == null) return;
    final ownKind = kinds.any((k) => k.bodyType == document.bodyType);
    if (!ownKind && api.handOnUri(this, uri)) return;
    _pending[uri] = document;
    final item = ForgeContentItem(uri, contentType: document.bodyType);
    final answer = await api.editorPicker.choicesFor(item);
    if (answer.choices.isEmpty) {
      _pending.remove(uri);
      if (answer.isRefused) {
        await api.editorPicker.open(item);
        return;
      }
      await api.notifications.showWarning(
        textScope.text(
          'notifications.noEditorMessage.text',
          params: {'file': _name(uri), 'type': document.bodyType},
        ),
      );
      return;
    }
    final chosen = await api.editorPicker.open(item);
    // Another module's choice (or none) took it: the document read for a
    // kind of this module is not needed.
    if (chosen == null || !kinds.any((k) => k.id == chosen.id)) {
      _pending.remove(uri);
    }
  }

  /// Opens [uri] in [kind]'s editor: the one already open for it, or a new
  /// one over the document read.
  Future<void> _openWith(ForgeSectionKind kind, Uri uri) async {
    final api = _api;
    if (api == null) return;
    final open = _editors[uri];
    if (open != null && api.state.openEditors.contains(open)) {
      _pending.remove(uri);
      await api.editorHost.showEditor(open);
      return;
    }
    final document = _pending.remove(uri) ?? await _read(api, uri);
    if (document == null) return;
    if (document.bodyType != kind.bodyType) {
      await api.notifications.showWarning(
        textScope.text(
          'notifications.otherKindMessage.text',
          params: {
            'file': _name(uri),
            'type': document.bodyType,
            'editor': kind.labelText,
          },
        ),
      );
      return;
    }
    final editor = kind.textScope.scope.runInScope(
      () => kind.create(
        ForgeSectionEditorRequest(
          document: document,
          module: this,
          api: api,
          save: (body, {children}) =>
              _save(api, document, body, children: children),
        ),
      ),
    );
    _editors[uri] = editor;
    await api.editorHost.showEditor(editor);
  }

  /// Writes [body] into [document]; says why when it fails.
  Future<bool> _save(
    ForgeKitApi api,
    ForgeSectionDocument document,
    Object? body, {
    List<Object?>? children,
  }) async {
    final file = _name(document.uri);
    try {
      await document.save(body, children: children);
      return true;
    } on TomFileConflict {
      await api.notifications.showError(
        textScope.text(
          'notifications.changedMessage.text',
          params: {'file': file},
        ),
      );
    } on Object catch (e) {
      await api.notifications.showError(
        textScope.text(
          'notifications.saveFailedMessage.text',
          params: {'file': file, 'detail': '$e'},
        ),
      );
    }
    return false;
  }

  /// The single-section document at [uri], or null after saying why it is
  /// not one (or that it did not open). A cancelled key prompt says nothing.
  /// With [handOn] (a document claimed in [openUri]), one that is not a
  /// single-section document, or that this module cannot read, is handed on
  /// to the modules registered after this one (`ForgeKitApi.handOnUri`)
  /// before the notice is shown; a wrong key is said at once.
  Future<ForgeSectionDocument?> _read(
    ForgeKitApi api,
    Uri uri, {
    bool handOn = false,
  }) async {
    final file = _name(uri);
    try {
      final document = await ForgeSectionDocument.open(
        forgeFileSystemFor(api, uri),
        uri,
        keyFor: _key,
      );
      // A document this module claimed but cannot open (more than one
      // section) goes to the modules registered after it — Webforge's
      // Webwork module opens it as a whole; the notice only when none does.
      if (document == null && handOn && api.handOnUri(this, uri)) return null;
      if (document == null) {
        await api.notifications.showWarning(
          textScope.text(
            'notifications.notSingleSectionMessage.text',
            params: {'file': file},
          ),
        );
      }
      return document;
    } on ForgeSectionDocumentCancelled {
      return null;
    } on KdbxInvalidKeyException {
      _keys.remove(uri);
      await api.notifications.showError(
        textScope.text(
          'notifications.wrongKeyMessage.text',
          params: {'file': file},
        ),
      );
    } on TomDocumentFormatException catch (e) {
      // Another module may read it (a file system or format of its own).
      if (handOn && api.handOnUri(this, uri)) return null;
      await api.notifications.showError(
        textScope.text(
          'notifications.unreadableMessage.text',
          params: {'file': file, 'detail': e.message},
        ),
      );
    } on Object catch (e) {
      if (handOn && api.handOnUri(this, uri)) return null;
      await api.notifications.showError(
        textScope.text(
          'notifications.unreadableMessage.text',
          params: {'file': file, 'detail': '$e'},
        ),
      );
    }
    return null;
  }

  /// [uri]'s key: the one given for it this session, else [keyFor]'s, else
  /// the key dialog's.
  Future<Credentials?> _key(Uri uri) async {
    final kept = _keys[uri];
    if (kept != null) return kept;
    final Credentials? key;
    final ask = keyFor;
    if (ask != null) {
      key = await ask(uri);
    } else {
      key = await _askKey(uri);
    }
    if (key != null) _keys[uri] = key;
    return key;
  }

  Future<Credentials?> _askKey(Uri uri) async {
    final context = navigatorKey?.currentContext;
    if (context == null) return null;
    final reason = textScope.text('keys.reasonText.label');
    final request = await textScope.scope.runInScope(
      () => TomScope.withScope(
        'tom_credentials_ui',
        () =>
            showTomKeyDialog(context, locator: uri.toString(), reason: reason),
      ),
    );
    return request?.material.toCredentials();
  }

  static String _name(Uri uri) =>
      uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '$uri';
}
