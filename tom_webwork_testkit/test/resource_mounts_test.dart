// resource_mounts.dart: a root's mounts against the packages of its graph
// with and without a resource file.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_webwork_testkit/resource_mounts.dart';

const _root = 'test/fixtures/mounts/root';

void main() {
  test('WTKMOUNT-1: the packages with and without a file are found', () {
    final mounts = webworkResourceMounts(_root);
    expect(mounts.mounted, {'mounts_root', 'pkg_a', 'pkg_d'});
    expect(mounts.withFile, {'mounts_root', 'pkg_a', 'pkg_d'});
    expect(mounts.withoutFile, {'pkg_b'});
  });

  test('WTKMOUNT-2: the list matching the packages without a file holds', () {
    expect(
      webworkResourceMounts(_root).findings({'pkg_b': 'no texts yet'}),
      isEmpty,
    );
  });

  test('WTKMOUNT-3: a list that drifts either way is reported', () {
    final findings = webworkResourceMounts(
      _root,
    ).findings({'pkg_a': 'stale', 'pkg_c': 'gone'});
    expect(findings, [
      'pkg_b has no resource file and is not on the not-yet-mounted list',
      'pkg_a is on the not-yet-mounted list but has a resource file',
      'pkg_c is on the not-yet-mounted list but is not in the graph',
    ]);
  });

  test('WTKMOUNT-4: a pure-Dart package with a resource file is mounted like '
      'a Flutter one; one without a file shows nothing and is not listed', () {
    final mounts = webworkResourceMounts(_root);
    expect(mounts.withFile, contains('pkg_d'));
    expect(mounts.withoutFile, isNot(contains('pkg_e')));
    expect(
      WebworkResourceMounts(
        mounted: mounts.mounted.difference({'pkg_d'}),
        withFile: mounts.withFile,
        withoutFile: mounts.withoutFile,
      ).findings({'pkg_b': 'no texts yet'}),
      ['pkg_d has a resource file and is not mounted in buildkit.yaml'],
    );
  });

  test('WTKMOUNT-5: a hosted tom_* package (Tom Core from pub.dev) counts, '
      'found through the root\'s package config; other hosted packages do '
      'not', () {
    final dir = Directory.systemTemp.createTempSync('wtkmount5_');
    addTearDown(() => dir.deleteSync(recursive: true));
    void file(String path, String text) => (File(
      p.join(dir.path, path),
    )..createSync(recursive: true)).writeAsStringSync(text);
    file('root/pubspec.yaml', 'name: hosted_root\n');
    file('root/lib/hosted_root.dart', '');
    file('root/lib/resources/hosted_root_en.json', '{}');
    file(
      'root/buildkit.yaml',
      'tom-resources:\n  mounts:\n    - package: hosted_root\n',
    );
    file('root/pubspec.lock', """
packages:
  tom_hosted_ui:
    dependency: transitive
    description:
      name: tom_hosted_ui
      url: "https://pub.dev"
    source: hosted
    version: "1.0.0"
  other_hosted:
    dependency: transitive
    description:
      name: other_hosted
      url: "https://pub.dev"
    source: hosted
    version: "1.0.0"
""");
    for (final name in ['tom_hosted_ui', 'other_hosted']) {
      file(
        'cache/$name-1.0.0/pubspec.yaml',
        'name: $name\ndependencies:\n  flutter:\n    sdk: flutter\n',
      );
      file('cache/$name-1.0.0/lib/$name.dart', '');
    }
    file(
      'root/.dart_tool/package_config.json',
      jsonEncode({
        'configVersion': 2,
        'packages': [
          for (final name in ['tom_hosted_ui', 'other_hosted'])
            {
              'name': name,
              'rootUri': Directory(
                p.join(dir.path, 'cache', '$name-1.0.0'),
              ).uri.toString(),
              'packageUri': 'lib/',
            },
        ],
      }),
    );
    final mounts = webworkResourceMounts(p.join(dir.path, 'root'));
    expect(mounts.withoutFile, {'tom_hosted_ui'});
    expect(mounts.findings({'tom_hosted_ui': 'no texts yet'}), isEmpty);
  });
}
