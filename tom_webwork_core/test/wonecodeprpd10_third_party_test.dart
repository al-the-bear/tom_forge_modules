/// `THIRD_PARTY.md` covers what the product actually ships.
///
/// The attribution file is hand-maintained on purpose: the part that needs
/// prose is what was changed in the forks, and a generator cannot write that.
/// What a hand-maintained list cannot do on its own is notice a dependency
/// somebody added. So the list is written by a person and *checked* by this
/// file, against the one source that cannot be out of date — the `pubspec.yaml`
/// of every package in the repository, and the Node payload's `package.json`.
///
/// **What is checked is the direct set.** Every non-dev dependency of every
/// `tom_webwork_*` package of this repository — Webwork's libraries; Forge's
/// packages beside them are not Webwork's, and the applications in
/// `app_webwork` are held to that repository's own file by
/// `tom_webwork_build/test/third_party_test.dart`, which also checks the AI
/// server payload the desktop roots carry. Dev dependencies are not conveyed with the product and are not
/// listed. Transitive packages are not listed either: their notices travel in
/// the built application, and a list of them is resolved per platform and per
/// machine.
///
/// **One transitive set is checked too: the script editor's path packages.**
/// D33 §3.6 rests on the licence of everything `tom_dart_editor` links, and a
/// package it reaches by `path:` is a fork in the Tom workspace, not a pub.dev
/// release whose notice the build collects. Those that no `tom_webwork_*`
/// package declares are listed in their own section, and that section is held
/// to the pubspecs in both directions.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'package:tom_test_support/roots.dart';

final Directory _repoRoot = tomFindRepositoryRoot();

/// The pubspec of `tom_rich_text_editor`, the module that pins the
/// `appflowy_editor` fork, as `tom_webwork_documents` declares its path.
String _richTextEditorPubspec() {
  final documents = p.join(_repoRoot.path, 'tom_webwork_documents');
  final spec = _dependenciesAt(documents)['tom_rich_text_editor'] as YamlMap;
  return p.normalize(p.join(documents, spec['path'] as String, 'pubspec.yaml'));
}

/// The pubspec of `tom_kdbx_store`, the one package that takes the KDBX
/// library (`tom_kpasslib`, the workspace's fork of `kpasslib`), as
/// `tom_webwork_core` resolves it: by its `path:` dependency, or where the
/// package config puts the version it takes from pub.dev.
String _kdbxStorePubspec() {
  final core = p.join(_repoRoot.path, 'tom_webwork_core');
  final spec = _dependenciesAt(core)['tom_kdbx_store'];
  if (spec is YamlMap && spec['path'] is String) {
    return p.normalize(p.join(core, spec['path'] as String, 'pubspec.yaml'));
  }
  final config = jsonDecode(File(
    p.join(core, '.dart_tool', 'package_config.json'),
  ).readAsStringSync()) as Map;
  final entry = (config['packages'] as List)
      .cast<Map>()
      .singleWhere((e) => e['name'] == 'tom_kdbx_store');
  return p.join(
    Uri.parse(entry['rootUri'] as String).toFilePath(),
    'pubspec.yaml',
  );
}

/// Webwork's packages in this repository: the `tom_webwork_*` directories.
Iterable<Directory> _webworkPackageDirs() => _repoRoot
    .listSync()
    .whereType<Directory>()
    .where((d) => p.basename(d.path).startsWith('tom_webwork_'));

/// `name -> packages that declare it`, over Webwork's packages here.
Map<String, List<String>> _directDependencies() {
  final found = <String, List<String>>{};
  for (final entity in _webworkPackageDirs()) {
    final pubspec = File(p.join(entity.path, 'pubspec.yaml'));
    if (!pubspec.existsSync()) continue;
    // A probe (`buildkit_skip.yaml`) is never shipped: no part of the work.
    if (File(p.join(entity.path, 'buildkit_skip.yaml')).existsSync()) continue;
    final yaml = loadYaml(pubspec.readAsStringSync()) as YamlMap;
    final dependencies = yaml['dependencies'] as YamlMap? ?? YamlMap();
    for (final name in dependencies.keys.cast<String>()) {
      // The repository's own packages are the work, not a third party to it.
      if (name.startsWith('tom_webwork_')) continue;
      found.putIfAbsent(name, () => []).add(p.basename(entity.path));
    }
  }
  return found;
}

/// The `pubspec.yaml` dependencies of the package at [directory].
YamlMap _dependenciesAt(String directory) {
  final yaml =
      loadYaml(File(p.join(directory, 'pubspec.yaml')).readAsStringSync())
          as YamlMap;
  return yaml['dependencies'] as YamlMap? ?? YamlMap();
}

/// `name -> directory` of every package `tom_dart_editor` reaches through
/// `path:` dependencies, itself included, starting from where a
/// `tom_webwork_*` package declares it.
Map<String, String> _editorPathPackages() {
  String? editor;
  for (final entity in _webworkPackageDirs()) {
    if (!File(p.join(entity.path, 'pubspec.yaml')).existsSync()) continue;
    final spec = _dependenciesAt(entity.path)['tom_dart_editor'];
    if (spec is YamlMap && spec['path'] is String) {
      editor = p.normalize(p.join(entity.path, spec['path'] as String));
      break;
    }
  }
  if (editor == null) return const {};
  final found = <String, String>{};
  void visit(String directory) {
    final yaml =
        loadYaml(File(p.join(directory, 'pubspec.yaml')).readAsStringSync())
            as YamlMap;
    final name = yaml['name'] as String;
    if (found.containsKey(name)) return;
    found[name] = directory;
    for (final spec in _dependenciesAt(directory).values) {
      if (spec is YamlMap && spec['path'] is String) {
        visit(p.normalize(p.join(directory, spec['path'] as String)));
      }
    }
  }

  visit(editor);
  return found;
}

/// The text of the `## <heading>` section of [text], up to the next `## `.
String _section(String text, String heading) {
  final start = text.indexOf('## $heading');
  if (start < 0) return '';
  final end = text.indexOf('\n## ', start + 3);
  return text.substring(start, end < 0 ? text.length : end);
}

final RegExp _row = RegExp(r'^\| `([a-z0-9_]+)` \|', multiLine: true);

void main() {
  group('WONECODEPRPD10 third-party attribution', () {
    final file = File(p.join(_repoRoot.path, 'THIRD_PARTY.md'));

    test('WONECODEPRPD10-1: the file exists at the repository root', () {
      expect(
        file.existsSync(),
        isTrue,
        reason:
            'Webwork\'s libraries\' repository has no THIRD_PARTY.md. The '
            'product ships other people\'s work and must say whose.',
      );
    });

    test('WONECODEPRPD10-2: every direct dependency has an entry', () {
      final text = file.readAsStringSync();
      final dependencies = _directDependencies();
      // Anti-vacuity: a walk that found nothing would pass everything.
      expect(
        dependencies.keys,
        containsAll(['tom_kdbx_store', 'tom_rich_text_editor']),
      );

      final missing = {
        for (final entry in dependencies.entries)
          if (!text.contains('| `${entry.key}` |')) entry.key: entry.value,
      };
      expect(
        missing,
        isEmpty,
        reason:
            'THIRD_PARTY.md has no row for: '
            '${missing.entries.map((e) => "${e.key} "
                "(declared by ${e.value.join(", ")})").join("; ")}. '
            'Add a row stating upstream and licence.',
      );
    });

    test('WONECODEPRPD10-3: no entry names a dependency nothing declares', () {
      // The other direction. A row that outlives its dependency is a claim
      // about the product that is no longer true.
      final text = file.readAsStringSync();
      final section = _section(text, 'Dart and Flutter packages');
      final listed = _row.allMatches(section).map((m) => m.group(1)!).toSet();
      expect(listed, isNotEmpty);
      expect(
        listed.difference(_directDependencies().keys.toSet()),
        isEmpty,
        reason: 'THIRD_PARTY.md lists packages no pubspec declares.',
      );
    });

    test('WONECODEPRPD10-4: both forks are stated as modified, with where '
        'the changes are', () {
      final text = file.readAsStringSync();
      // appflowy_editor is a git dependency on the fork, pinned by the
      // rich-text editor module the Webwork packages take it through: the
      // file must name the fork and the ref that pubspec pins, so moving the
      // pin without moving the attribution fails here.
      final documents = _richTextEditorPubspec();
      final git =
          ((loadYaml(File(documents).readAsStringSync())
                      as YamlMap)['dependencies']
                  as YamlMap)
              .values
              .whereType<YamlMap>()
              .map((d) => d['git'])
              .whereType<YamlMap>()
              .single;
      final url = (git['url'] as String).replaceFirst(RegExp(r'\.git$'), '');
      expect(text, contains(url), reason: '$documents pins $url');
      expect(
        text,
        contains('`${git['ref']}`'),
        reason: '$documents pins ref ${git['ref']}',
      );

      // The kpasslib fork is published as tom_kpasslib and taken by version
      // by tom_kdbx_store: the file must name the published package and the
      // release the constraint starts from, so raising the constraint without
      // the attribution fails here.
      final store =
          loadYaml(File(_kdbxStorePubspec()).readAsStringSync()) as YamlMap;
      final constraint =
          (store['dependencies'] as YamlMap)['tom_kpasslib'] as String;
      final release = constraint.replaceFirst(RegExp(r'^[\^>=]+'), '');
      expect(text, contains('https://pub.dev/packages/tom_kpasslib'));
      expect(
        text,
        contains('`$release`'),
        reason: 'tom_kdbx_store takes tom_kpasslib $constraint',
      );
      expect(text, contains('https://github.com/al-the-bear/tom_kpasslib'));
      expect(text, contains('`tom/1.1.2-patches`'));

      // The dcli fork is published as tom_dcli, without the LGPL-3.0 ini
      // package, and reaches Webwork through tom_d4rt_dcli (kpass4).
      expect(text, contains('https://pub.dev/packages/tom_dcli'));
      expect(text, contains('https://github.com/al-the-bear/tom_dcli'));
      expect(text, contains('`tom/10.4.7-no-ini`'));
      expect(text, contains('https://github.com/onepub-dev/dcli'));

      expect('Modified'.allMatches(text).length, greaterThanOrEqualTo(3));
      expect(text, contains('https://github.com/korovan-software/kpasslib'));
      // The retired library is gone from the attribution, not just unused.
      expect(text, isNot(contains('tom_kdbx`')));
      expect(text, isNot(contains('authpass/kdbx.dart')));
      expect(text, contains('https://github.com/AppFlowy-IO/appflowy-editor'));
    });

    test('WONECODEPRPD10-6: appflowy_editor is used under MPL-2.0, and the '
        'file says so in its section and in the row of the module that '
        'declares it', () {
      // Upstream offers the editor under AGPL-3.0 or MPL-2.0; Webwork elects
      // the MPL so the AGPL's network clause stays out of Webwork and
      // Webforge. An election nobody wrote down is no election: Webwork
      // reaches the editor through tom_rich_text_editor, whose row must name
      // the licence the fork is used under, and the section must state it
      // with what a release carries for it.
      final text = file.readAsStringSync();
      final row = RegExp(
        r'^\| `tom_rich_text_editor` \|[^|]*\|([^|]*)\|',
        multiLine: true,
      ).firstMatch(text);
      expect(row, isNotNull, reason: 'no tom_rich_text_editor row');
      final licence = row!.group(1)!.trim();
      expect(licence, contains('`appflowy_editor`'));
      expect(licence, contains('used under MPL-2.0'));

      final section = text.substring(
        text.indexOf('### `appflowy_editor`'),
        text.indexOf('\n### ', text.indexOf('### `appflowy_editor`') + 4),
      );
      expect(section, startsWith('### `appflowy_editor` — used under MPL-2.0'));
      expect(section, contains('**Used under MPL-2.0.**'));
      expect(
        section,
        contains('MPL §3.2'),
        reason: 'what a release carries for the MPL: the source form',
      );
      expect(section, contains('https://mozilla.org/MPL/2.0/'));
    });

    test('WONEQR49-2-C: the script editor\'s path packages that no '
        'Webwork package declares are listed, and only they', () {
      final section = _section(
        file.readAsStringSync(),
        "On the script editor's path",
      );
      expect(
        section,
        isNotEmpty,
        reason:
            "THIRD_PARTY.md has no \"On the script editor's path\" "
            'section',
      );
      final direct = _directDependencies().keys.toSet();
      final reached = _editorPathPackages();
      // Anti-vacuity: the walk reached the editor and the editor kit's
      // controls below it.
      expect(reached.keys, containsAll(['tom_dart_editor', 'tom_ui_controls']));
      final undeclared = {
        for (final name in reached.keys)
          if (!direct.contains(name) && !name.startsWith('tom_webwork_')) name,
      };

      // Every one is named — a row of its own, or a federated companion in
      // its family's row.
      final missing = [
        for (final name in undeclared)
          if (!section.contains('`$name`')) name,
      ];
      expect(
        missing,
        isEmpty,
        reason:
            'the script editor reaches ${missing.join(', ')} by path '
            "and THIRD_PARTY.md's editor-path section does not name it",
      );

      // And every row is one of them.
      final rows = _row.allMatches(section).map((m) => m.group(1)!).toSet();
      expect(rows, isNotEmpty);
      expect(
        rows.difference(undeclared),
        isEmpty,
        reason:
            'rows that the script editor does not reach by path, or '
            'that a Webwork package declares directly and the table above '
            'already lists',
      );
    });
  });
}
