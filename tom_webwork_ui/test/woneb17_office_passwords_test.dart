/// 07_woneb17 — an office file's password remembered in its KDBX Webwork
/// document (WF-5 / FQ-2 (a)): the store an office editor's password host
/// asks.
///
/// - K1: a file section of a KDBX document names its place and keeps a
///   password; a YAML bundle's names none, keeps nothing and asks nothing;
/// - K2: once remembered, the file's password comes from the document (the
///   file opens without asking), each kind on its own;
/// - K3: two or more protected files without a password: the first opened
///   asks for all of them in one dialog, a field each and *Skip* per file;
///   what is entered is remembered, a skipped file is asked by the editor;
///   the dialog comes once per document;
/// - K4: *Not now* remembers nothing; a single protected file gets no list;
/// - K5: a replaced password replaces the remembered one.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _kdbx = 'mem:/w/plans.webwork.kdbx';
const _bundle = 'mem:/w/plans.webwork';
const _root = '17000000-0000-4000-9000-0000000b1700';
const _budget = '17000000-0000-4000-9000-0000000b1701';
const _letter = '17000000-0000-4000-9000-0000000b1702';
const _plain = '17000000-0000-4000-9000-0000000b1703';

/// An OpenDocument file whose manifest names encryption data when
/// [encrypted].
Uint8List _odf({required bool encrypted}) {
  final manifest = encrypted
      ? '<manifest:file-entry><manifest:encryption-data/></manifest:file-entry>'
      : '<manifest:file-entry/>';
  final archive = Archive()
    ..add(ArchiveFile.bytes('mimetype', utf8.encode('x')))
    ..add(ArchiveFile.bytes('META-INF/manifest.xml', utf8.encode(manifest)));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

WebworkAppState _newApp() {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  return WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: [TomMemoryStorage(TomMemoryRemote())],
    ),
    keys: keys,
  );
}

/// Opens a document at [locator] with protected `budget.ods` and
/// `letter.odt` (only `budget.ods` when not [twoProtected]) and a plain
/// `notes.odt`.
WebworkDocument _open(
  WebworkAppState app,
  String locator, {
  bool twoProtected = true,
}) {
  final document = WebworkDocument(rootId: _root)
    ..attachSection(
      WebworkSection(
        id: _root,
        headline: 'Plans',
        type: WebworkBodyKind.container,
      ),
    );
  for (final (id, name, encrypted) in [
    (_budget, 'budget.ods', true),
    (_letter, 'letter.odt', twoProtected),
    (_plain, 'notes.odt', false),
  ]) {
    webworkAddFileSection(
      document,
      id: id,
      fileName: name,
      bytes: _odf(encrypted: encrypted),
      parentId: _root,
    );
  }
  document.markClean();
  app.workspace.openDocument(
    WebworkOpenDocument(locator: locator, document: document),
  );
  return document;
}

String _uri(WebworkAppState app, String locator, String section) =>
    app.sectionFiles.uriOfSection(locator, section).toString();

/// A store whose list dialog is never shown (the tests of K1, K2, K5).
WebworkOfficePasswordStore _quietStore(WebworkAppState app) =>
    WebworkOfficePasswordStore(
      app,
      ask: (context, document, files) =>
          throw StateError('no list dialog expected'),
    );

/// Pumps a page whose context the store's dialog is shown from.
Future<void> _pumpHost(WidgetTester tester, WebworkAppState app) async {
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: Scaffold(
          body: Builder(
            builder: (context) {
              app.flowContext = () => context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('K1 only a KDBX document keeps a password', () {
    test('K1a: a KDBX document\'s file section names its place [1228]', () {
      final app = _newApp();
      addTearDown(app.dispose);
      _open(app, _kdbx);
      final store = _quietStore(app);
      final place = store.placeOf(_uri(app, _kdbx, _budget))!;
      expect(place.headline, 'budget.ods');
      expect(place.document, 'plans.webwork.kdbx');
    });

    test('K1b: a YAML bundle\'s names none, keeps nothing, asks nothing '
        '[1228]', () async {
      final app = _newApp();
      addTearDown(app.dispose);
      final document = _open(app, _bundle);
      final store = _quietStore(app);
      final uri = _uri(app, _bundle, _budget);
      expect(store.placeOf(uri), isNull);
      expect(await store.passwordFor(uri, toModify: false), isNull);
      await store.remember(uri, password: 'secret', toModify: false);
      expect(document.officePasswords.isEmpty, isTrue);
    });

    test('K1c: a file outside the documents gets nothing [1228]', () async {
      final app = _newApp();
      addTearDown(app.dispose);
      final store = _quietStore(app);
      expect(store.placeOf('file:///tmp/a.odt'), isNull);
      expect(
        await store.passwordFor('file:///tmp/a.odt', toModify: false),
        isNull,
      );
    });
  });

  group('K2 a remembered password opens the file', () {
    test('K2a: remembered, it comes from the document, each kind on its '
        'own [1228]', () async {
      final app = _newApp();
      addTearDown(app.dispose);
      final document = _open(app, _kdbx);
      final store = _quietStore(app);
      final uri = _uri(app, _kdbx, _budget);
      await store.remember(uri, password: 'open-me', toModify: false);
      expect(
        document.officePasswords[_budget]!.open,
        TomProtectedValue.of('open-me'),
      );
      expect(document.dirty, isTrue, reason: 'the document saves it');
      expect(await store.passwordFor(uri, toModify: false), 'open-me');
      expect(await store.passwordFor(uri, toModify: true), isNull);
    });
  });

  group('K3 the list dialog', () {
    testWidgets('K3a: the first protected file asks for all; entered ones '
        'are remembered, a skipped one is asked by the editor; once per '
        'document [1228]', (tester) async {
      final app = _newApp();
      addTearDown(app.dispose);
      final document = _open(app, _kdbx);
      await _pumpHost(tester, app);
      final store = WebworkOfficePasswordStore(app);

      String? answer;
      var done = false;
      unawaited(
        store.passwordFor(_uri(app, _kdbx, _budget), toModify: false).then((a) {
          answer = a;
          done = true;
        }),
      );
      for (
        var i = 0;
        i < 10 &&
            find
                .byKey(const Key('webwork-office-passwords'))
                .evaluate()
                .isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(find.byKey(const Key('webwork-office-passwords')), findsOneWidget);
      expect(
        find.byKey(const Key('webwork-office-password-$_budget')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('webwork-office-password-$_letter')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('webwork-office-password-$_plain')),
        findsNothing,
        reason: 'a plain file needs no password',
      );
      await tester.enterText(
        find.byKey(const Key('webwork-office-password-$_budget')),
        'budget-pw',
      );
      await tester.enterText(
        find.byKey(const Key('webwork-office-password-$_letter')),
        'typed-then-skipped',
      );
      await tester.tap(
        find.byKey(const Key('webwork-office-password-skip-$_letter')),
      );
      await tester.pump();
      expect(find.text("Don't skip"), findsOneWidget);
      await tester.tap(find.byKey(const Key('webwork-office-passwords-ok')));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));

      expect(done, isTrue);
      expect(answer, 'budget-pw');
      expect(
        document.officePasswords[_budget]!.open,
        TomProtectedValue.of('budget-pw'),
      );
      expect(document.officePasswords[_letter], isNull);

      // The skipped file: no second list; the editor's prompt asks.
      final again = await tester.runAsync(
        () => store.passwordFor(_uri(app, _kdbx, _letter), toModify: false),
      );
      expect(again, isNull);
      expect(find.byKey(const Key('webwork-office-passwords')), findsNothing);
    });

    testWidgets('K4a: *Not now* remembers nothing [1228]', (tester) async {
      final app = _newApp();
      addTearDown(app.dispose);
      final document = _open(app, _kdbx);
      await _pumpHost(tester, app);
      final store = WebworkOfficePasswordStore(app);
      String? answer = 'unset';
      unawaited(
        store
            .passwordFor(_uri(app, _kdbx, _letter), toModify: false)
            .then((a) => answer = a),
      );
      for (
        var i = 0;
        i < 10 &&
            find
                .byKey(const Key('webwork-office-passwords'))
                .evaluate()
                .isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.tap(
        find.byKey(const Key('webwork-office-passwords-cancel')),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(answer, isNull);
      expect(document.officePasswords.isEmpty, isTrue);
    });

    testWidgets('K4b: a single protected file gets no list [1228]', (
      tester,
    ) async {
      final app = _newApp();
      addTearDown(app.dispose);
      _open(app, _kdbx, twoProtected: false);
      await _pumpHost(tester, app);
      final store = _quietStore(app);
      final answer = await tester.runAsync(
        () => store.passwordFor(_uri(app, _kdbx, _budget), toModify: false),
      );
      expect(answer, isNull);
    });
  });

  group('K5 replacing', () {
    test(
      'K5a: a replaced password replaces the remembered one [1228]',
      () async {
        final app = _newApp();
        addTearDown(app.dispose);
        final document = _open(app, _kdbx);
        final store = _quietStore(app);
        final uri = _uri(app, _kdbx, _budget);
        await store.remember(uri, password: 'old', toModify: false);
        expect(await store.passwordFor(uri, toModify: false), 'old');
        await store.remember(uri, password: 'new', toModify: false);
        expect(await store.passwordFor(uri, toModify: false), 'new');
        expect(document.officePasswords.length, 1);
      },
    );
  });
}
