/// woneprpc18 — the D3 §1.2 `identity` group, where a person sets it.
///
/// The group existed, the container read and wrote it, and the annotation
/// controller stamped it on everything the D11 §8.1 panel authored. What was
/// missing is the one thing that makes it a *setting* rather than a constant:
/// somewhere to say who you are. Without it every installation writes the
/// sentinel and every annotation in a shared folder is attributed to `unknown`.
///
/// The group is a tile of the Account area (D4 §2.1), its two fields typed
/// settings, because they are not interchangeable and the difference is
/// invisible everywhere else — the id travels into every annotation's author
/// and a rename must not touch it. A refused write is still in effect; the
/// Configuration area's storage banner says what is not kept.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_forge_core/tom_forge_core.dart' show ForgeSetting;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeConfigurationValues;
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

final class _Store extends TomAnnotationStoreBase {
  _Store(this.scope);

  @override
  final TomAnnotationScope scope;

  @override
  Future<void> loadAll() async {}

  @override
  Future<void> persist(Set<String> sections) async {}

  @override
  Future<void> retireSource() async {}
}

/// The app state, with the identities each test needs and a record of what the
/// host was asked to persist.
({WebworkAppState app, List<TomIdentity> written}) _state({
  TomIdentity identity = TomIdentity.unknown,
  bool persistSucceeds = true,
  bool withAnnotations = true,
}) {
  final written = <TomIdentity>[];
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final app = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: const [TomLocalFileSystemStorage()],
    ),
    keys: keys,
    annotations: !withAnnotations
        ? null
        : TomAnnotationController(
            scopeFor: webworkAnnotationScopeFor,
            settings: TomCollaborationSettings(),
            identity: identity,
            createStore: (scope, backend, form) =>
                TomAnnotationStoreResult(_Store(scope)),
            persistIdentity: (next) async {
              written.add(next);
              return persistSucceeds;
            },
          ),
  );
  return (app: app, written: written);
}

/// The identity tile's setting [id] (D4 §2.1: a configuration description
/// of the Account area).
ForgeSetting<Object> _setting(String id) =>
    webworkIdentityDescription.settings.singleWhere((s) => s.id == id);

Future<ForgeConfigurationValues> _values(
  WidgetTester tester,
  WebworkAppState app,
) async {
  await tester.runAsync(() => app.configuration.load());
  return app.configuration.values;
}

/// Writes both fields through the tile's values, as edits in the tile do.
Future<void> _fill(
  WidgetTester tester,
  ForgeConfigurationValues values,
  String id,
  String name,
) async {
  await tester.runAsync(() async {
    await values.set(_setting('authorId'), id);
    await values.set(_setting('displayName'), name);
    await values.flushed();
  });
}

void main() {
  testWidgets('WONEPRPC18-10: the group shows what is set', (tester) async {
    final built = _state(
      identity: const TomIdentity(displayName: 'Alexis K', authorId: 'alexis'),
    );
    addTearDown(built.app.dispose);
    final values = await _values(tester, built.app);

    expect(
      built.app.configuration.isAvailable(WebworkConfigurationIds.identity),
      isTrue,
    );
    expect(values.valueOf(_setting('authorId')), 'alexis');
    expect(values.valueOf(_setting('displayName')), 'Alexis K');
  });

  testWidgets('WONEPRPC18-11: an unset identity shows an EMPTY id, not the '
      'sentinel', (tester) async {
    final built = _state();
    addTearDown(built.app.dispose);
    final values = await _values(tester, built.app);

    // `unknown` is a value the *model* needs, not one to put in front of a
    // person as though they had chosen it.
    expect(values.valueOf(_setting('authorId')), isEmpty);
  });

  testWidgets('WONEPRPC18-12: both fields are adopted and persisted', (
    tester,
  ) async {
    final built = _state();
    addTearDown(built.app.dispose);
    final values = await _values(tester, built.app);

    await _fill(tester, values, 'alexis', 'Alexis K');

    expect(built.written.last.authorId, 'alexis');
    expect(built.written.last.displayName, 'Alexis K');
    // Adopted, so the *next* annotation is attributed without a restart.
    expect(built.app.annotations!.author, 'alexis');
  });

  testWidgets('WONEPRPC18-13: an empty id falls back to the sentinel rather '
      'than storing a blank', (tester) async {
    final built = _state();
    addTearDown(built.app.dispose);
    final values = await _values(tester, built.app);

    await _fill(tester, values, '   ', 'Nameless');

    // D11 §1.2 makes `author` REQUIRED, and the group's own default is a
    // sentinel. An empty string beside it would give a §7.2 merge two
    // spellings of one fact to disagree about.
    expect(built.written.last.authorId, TomIdentity.unknownAuthorId);
    expect(built.app.annotations!.author, TomIdentity.unknownAuthorId);
  });

  testWidgets('WONEPRPC18-14: a refused write is still in effect', (
    tester,
  ) async {
    final built = _state(persistSucceeds: false);
    addTearDown(built.app.dispose);
    final values = await _values(tester, built.app);

    await _fill(tester, values, 'alexis', 'Alexis K');

    // The value is in effect — declining to attribute the next annotation to
    // somebody who has just said who they are would be the worse answer; the
    // storage banner says what is not kept.
    expect(built.app.annotations!.author, 'alexis');
  });

  testWidgets('WONEPRPD22-1: the field says where the name is shown, and '
      'that annotations show the id', (tester) async {
    final help = _setting('displayName').help!;
    final text = webworkConfigurationTextScope().resolve(help);
    expect(text, contains('shown only here'));
    expect(text, contains("author's id"));
  });

  testWidgets('WONEPRPD22-2: setting a display name changes nobody\'s '
      'author, the user\'s own included', (tester) async {
    final built = _state();
    addTearDown(built.app.dispose);
    final values = await _values(tester, built.app);

    await _fill(tester, values, 'alexis', 'Alexis K');

    expect(built.app.annotations!.identity.displayName, 'Alexis K');
    expect(
      built.app.annotations!.author,
      'alexis',
      reason: 'what is stamped, and therefore what is shown, is the id',
    );
  });

  testWidgets('WONEPRPC18-15: no annotation controller, no identity tile', (
    tester,
  ) async {
    final built = _state(withAnnotations: false);
    addTearDown(built.app.dispose);
    // Absent rather than disabled: with nothing to attribute and nowhere to
    // keep the answer, a control would be asking a question that has no
    // consumer.
    expect(
      built.app.configuration.isAvailable(WebworkConfigurationIds.identity),
      isFalse,
    );
  });
}
