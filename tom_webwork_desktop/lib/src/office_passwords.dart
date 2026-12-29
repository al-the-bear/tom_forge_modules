/// The office editor's password host of the desktop applications (webwork
/// 07_woneb17, 07_woneb22): the session's `WebworkOfficePasswordStore`
/// (`WebworkAppState.officePasswords`) as the office editor's
/// `TomOfficePasswords` and `TomOfficePasswordKeeper`. A file section of a
/// KDBX document opens with its remembered password and its prompt offers
/// *Remember in this document*; a YAML bundle's, or a file outside the
/// documents, gets nothing. The desktop root hands it to its LibreOfficeKit
/// module, Webforge's Webwork module to the suite's (`ForgeSuiteExtension
/// .officePasswords`).
library;

import 'package:tom_office_editor/tom_office_editor.dart'
    show TomOfficePasswordKeeper, TomOfficePasswordPlace, TomOfficePasswords;
import 'package:tom_webwork_ui/tom_webwork_ui.dart'
    show WebworkAppState, WebworkOfficePasswordStore;

/// The office password host over the session [app] answers: read when the
/// editor asks, so a session that starts later (Webforge's Webwork module,
/// between its activation and deactivation) is the one asked; nothing while
/// there is none.
class WebworkOfficePasswordHost
    implements TomOfficePasswords, TomOfficePasswordKeeper {
  /// The host over the session [app] answers.
  WebworkOfficePasswordHost(this.app);

  /// The session whose documents keep the passwords, or null.
  final WebworkAppState? Function() app;

  WebworkOfficePasswordStore? get _store => app()?.officePasswords;

  @override
  Future<String?> passwordFor(
    String document, {
    required bool toModify,
  }) async => _store?.passwordFor(document, toModify: toModify);

  // A remembered password that did not fit stays until the user types the
  // one that does: the prompt says so and offers to replace it.
  @override
  void passwordFitted(
    String document, {
    required bool toModify,
    required bool fitted,
  }) {}

  @override
  TomOfficePasswordPlace? placeOf(String document) {
    final place = _store?.placeOf(document);
    return place == null
        ? null
        : TomOfficePasswordPlace(
            headline: place.headline,
            container: place.document,
          );
  }

  @override
  Future<void> remember(
    String document, {
    required String password,
    required bool toModify,
  }) async =>
      _store?.remember(document, password: password, toModify: toModify);

  /// The prompt's *Remember in this document* is the offer: a password kept
  /// in the document the file belongs to is not offered after the open.
  @override
  bool get offersAfterOpen => false;

  /// Never asked: this host offers in the prompt, not after the open.
  @override
  Future<void> neverFor(String document) async {}

  /// Nothing to re-key: a file section's password is kept by the section,
  /// not by the file's content.
  @override
  Future<void> saved(String document) async {}
}
