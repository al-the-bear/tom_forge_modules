/// The office editor's passwords, from several hosts (webwork 07_woneb22): an
/// application composed of several parts — Forge with Webwork in Webforge —
/// hands the one office module one password host, and each part adds its
/// own. A host may also keep passwords (`TomOfficePasswordKeeper`): the
/// prompt then names where a file is kept and offers to remember it there.
library;

import 'package:tom_office_editor/tom_office_editor.dart'
    show TomOfficePasswordKeeper, TomOfficePasswordPlace, TomOfficePasswords;

/// Several password hosts as one, in the order they were added.
///
/// - A password is asked of each host in turn; the first that has one gives
///   it, and is the one told whether it fitted.
/// - A file is kept by the first keeper that names a place for it: it names
///   the place in the prompt and remembers the password typed there, offers
///   it the way it does (`offersAfterOpen`: the bar after the open) and is
///   told *Never for this file*.
/// - Every keeper is told when a save of a document was written (`saved`):
///   a keeper that names a file by its content re-keys what it keeps.
///
/// Hosts can be added after the office module is made with this as its
/// `passwords`: a part of the application that is made later (an extension
/// of `ForgeSuite`) adds its own when it is ready.
class ForgeOfficePasswordHosts
    implements TomOfficePasswords, TomOfficePasswordKeeper {
  /// The hosts as one; [hosts] are the first ones.
  ForgeOfficePasswordHosts([Iterable<TomOfficePasswords> hosts = const []])
    : _hosts = [...hosts];

  final List<TomOfficePasswords> _hosts;

  /// Which host gave a password, by document and kind, so that one is told
  /// whether it fitted.
  final _gaveBy = <(String, bool), TomOfficePasswords>{};

  /// The keeper that named the place [placeOf] answered last, whose
  /// `offersAfterOpen` the editor reads right after it.
  TomOfficePasswordKeeper? _lastKeeper;

  /// The hosts, in the order they are asked.
  List<TomOfficePasswords> get hosts => List.unmodifiable(_hosts);

  /// Adds [host], asked after the ones there; a host added twice is asked
  /// once.
  void add(TomOfficePasswords host) {
    if (!_hosts.contains(host)) _hosts.add(host);
  }

  /// Removes [host] (a part of the application that went away).
  void remove(TomOfficePasswords host) {
    _hosts.remove(host);
    _gaveBy.removeWhere((_, giver) => identical(giver, host));
    if (identical(_lastKeeper, host)) _lastKeeper = null;
  }

  @override
  Future<String?> passwordFor(String document, {required bool toModify}) async {
    for (final host in [..._hosts]) {
      final password = await host.passwordFor(document, toModify: toModify);
      if (password != null) {
        _gaveBy[(document, toModify)] = host;
        return password;
      }
    }
    return null;
  }

  @override
  void passwordFitted(
    String document, {
    required bool toModify,
    required bool fitted,
  }) => _gaveBy
      .remove((document, toModify))
      ?.passwordFitted(document, toModify: toModify, fitted: fitted);

  @override
  TomOfficePasswordPlace? placeOf(String document) {
    final kept = _keeperOf(document);
    _lastKeeper = kept?.keeper;
    return kept?.place;
  }

  /// The way of the keeper that named the place [placeOf] answered last
  /// (the editor reads it right after); false when none named one.
  @override
  bool get offersAfterOpen => _lastKeeper?.offersAfterOpen ?? false;

  @override
  Future<void> neverFor(String document) async {
    await _keeperOf(document)?.keeper.neverFor(document);
  }

  @override
  Future<void> saved(String document) async {
    for (final host in [..._hosts]) {
      if (host is TomOfficePasswordKeeper) {
        await (host as TomOfficePasswordKeeper).saved(document);
      }
    }
  }

  @override
  Future<void> remember(
    String document, {
    required String password,
    required bool toModify,
  }) async {
    await _keeperOf(document)?.keeper
        .remember(document, password: password, toModify: toModify);
  }

  /// The first keeper that names a place for [document], with the place.
  ({TomOfficePasswordKeeper keeper, TomOfficePasswordPlace place})? _keeperOf(
    String document,
  ) {
    for (final host in _hosts) {
      if (host is! TomOfficePasswordKeeper) continue;
      final keeper = host as TomOfficePasswordKeeper;
      final place = keeper.placeOf(document);
      if (place != null) return (keeper: keeper, place: place);
    }
    return null;
  }
}
