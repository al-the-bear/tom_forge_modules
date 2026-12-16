// resource_mounts.dart: a root's mounts against the packages of its graph
// with and without a resource file.
import 'package:test/test.dart';
import 'package:tom_webwork_testkit/resource_mounts.dart';

const _root = 'test/fixtures/mounts/root';

void main() {
  test('WTKMOUNT-1: the packages with and without a file are found', () {
    final mounts = webworkResourceMounts(_root);
    expect(mounts.mounted, {'mounts_root', 'pkg_a'});
    expect(mounts.withFile, {'mounts_root', 'pkg_a'});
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
}
