/// webwork 07_woneb22 — several password hosts as the office editor's one.
///
/// - FOFF-PW-1: a password is asked of each host in turn, the first that has
///   one gives it and is the one told whether it fitted;
/// - FOFF-PW-2: the first keeper naming a place keeps the file: its place is
///   named, a typed password is remembered there; a plain host keeps nothing;
/// - FOFF-PW-3: a host added after the editor was made is asked too; a
///   removed one is not.
/// - FOFF-PW-4: `offersAfterOpen` is the way of the keeper that named the
///   place last; *Never for this file* goes to the file's keeper, a save to
///   every keeper (webwork wwtsm1).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_office_lok/tom_forge_office_lok.dart';

class _Host implements TomOfficePasswords {
  _Host(this.passwords);

  final Map<String, String> passwords;
  final asked = <String>[];
  final fitted = <(String, bool)>[];

  @override
  Future<String?> passwordFor(String document, {required bool toModify}) async {
    asked.add(document);
    return passwords[document];
  }

  @override
  void passwordFitted(
    String document, {
    required bool toModify,
    required bool fitted,
  }) => this.fitted.add((document, fitted));
}

class _Keeper extends _Host implements TomOfficePasswordKeeper {
  _Keeper(super.passwords, this.keeps, {this.offersAfterOpen = false});

  final Set<String> keeps;
  final remembered = <(String, String)>[];
  final never = <String>[];
  final saves = <String>[];

  @override
  final bool offersAfterOpen;

  @override
  Future<void> neverFor(String document) async => never.add(document);

  @override
  Future<void> saved(String document) async => saves.add(document);

  @override
  TomOfficePasswordPlace? placeOf(String document) => keeps.contains(document)
      ? TomOfficePasswordPlace(headline: document, container: 'plans')
      : null;

  @override
  Future<void> remember(
    String document, {
    required String password,
    required bool toModify,
  }) async => remembered.add((document, password));
}

void main() {
  test('FOFF-PW-1: the first host with a password gives it and hears whether '
      'it fitted [1228]', () async {
    final first = _Host({'a': 'from-first'});
    final second = _Host({'a': 'from-second', 'b': 'only-second'});
    final hosts = ForgeOfficePasswordHosts([first, second]);

    expect(await hosts.passwordFor('a', toModify: false), 'from-first');
    expect(second.asked, isEmpty);
    expect(await hosts.passwordFor('b', toModify: false), 'only-second');
    expect(first.asked, ['a', 'b']);
    expect(await hosts.passwordFor('c', toModify: false), isNull);

    hosts.passwordFitted('b', toModify: false, fitted: false);
    expect(second.fitted, [('b', false)]);
    expect(first.fitted, isEmpty);
    hosts.passwordFitted('c', toModify: false, fitted: true);
    expect([...first.fitted, ...second.fitted], [('b', false)]);
  });

  test(
    'FOFF-PW-2: the first keeper naming a place keeps the file [1228]',
    () async {
      final plain = _Host({});
      final keeper = _Keeper({}, {'kept.odt'});
      final hosts = ForgeOfficePasswordHosts([plain, keeper]);

      final place = hosts.placeOf('kept.odt')!;
      expect(place.headline, 'kept.odt');
      expect(place.container, 'plans');
      await hosts.remember('kept.odt', password: 'pw', toModify: false);
      expect(keeper.remembered, [('kept.odt', 'pw')]);

      expect(hosts.placeOf('other.odt'), isNull);
      await hosts.remember('other.odt', password: 'pw', toModify: false);
      expect(keeper.remembered, hasLength(1));
    },
  );

  test('FOFF-PW-3: a host added later is asked; a removed one is not '
      '[1228]', () async {
    final hosts = ForgeOfficePasswordHosts();
    final module = ForgeOfficeLokModule(passwords: hosts);
    expect(module.passwords, same(hosts));
    expect(await hosts.passwordFor('a', toModify: false), isNull);

    final late = _Keeper({'a': 'pw'}, {'a'});
    hosts
      ..add(late)
      ..add(late);
    expect(hosts.hosts, [late]);
    expect(await hosts.passwordFor('a', toModify: false), 'pw');
    expect(hosts.placeOf('a'), isNotNull);

    hosts.remove(late);
    expect(await hosts.passwordFor('a', toModify: false), isNull);
    expect(hosts.placeOf('a'), isNull);
  });

  test(
    'FOFF-PW-4: offersAfterOpen follows the keeper that named the place; '
    'never goes to the file\'s keeper, saved to every keeper [1229]',
    () async {
      final inDocument = _Keeper({}, {'section.odt'});
      final manager = _Keeper({}, {
        'section.odt',
        'loose.odt',
      }, offersAfterOpen: true);
      final hosts = ForgeOfficePasswordHosts([_Host({}), inDocument, manager]);

      expect(hosts.offersAfterOpen, isFalse, reason: 'no place asked yet');
      expect(hosts.placeOf('section.odt')!.headline, 'section.odt');
      expect(hosts.offersAfterOpen, isFalse, reason: 'the document keeps it');
      expect(hosts.placeOf('loose.odt'), isNotNull);
      expect(hosts.offersAfterOpen, isTrue, reason: 'the manager keeps it');
      expect(hosts.placeOf('other.odt'), isNull);
      expect(hosts.offersAfterOpen, isFalse);

      await hosts.neverFor('loose.odt');
      await hosts.neverFor('section.odt');
      expect(manager.never, ['loose.odt']);
      expect(inDocument.never, ['section.odt']);

      await hosts.saved('loose.odt');
      expect(inDocument.saves, ['loose.odt']);
      expect(manager.saves, ['loose.odt']);

      expect(hosts.placeOf('loose.odt'), isNotNull);
      hosts.remove(manager);
      expect(hosts.offersAfterOpen, isFalse, reason: 'a removed keeper');
    },
  );
}
