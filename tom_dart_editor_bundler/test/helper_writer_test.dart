@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_dart_editor_bundler/tom_dart_editor_bundler.dart';
import 'package:test/test.dart';

import 'support/package_root.dart';

/// The two fully-specified scopes from `summary_scopes.md` §3.4 (an sdk-only scope and a
/// package scope with implicit imports + allowed prefixes). Pinning these two
/// reproduces the worked example in the spec verbatim.
BundlerConfig _goldenConfig() => const BundlerConfig(
      outDir: 'assets/summaries',
      generatedHelper: 'lib/generated/summary_scopes.g.dart',
      sdkSummary: 'sdk_summary.sum',
      bundles: [
        SummaryBundleSpec(
          name: 'dart-plain',
          sdkOnly: true,
          implicitImports: ['dart:async', 'dart:collection', 'dart:math'],
        ),
        SummaryBundleSpec(
          name: 'd4rt-flutter',
          packages: ['pkgs/d4rt_flutter'],
          implicitImports: ['package:flutter/material.dart'],
          allowedPackagePrefixes: ['package:flutter/', 'package:vector_math/'],
        ),
      ],
    );

/// The exact source the golden config must produce — mirrors `summary_scopes.md` §3.4.
const String _goldenSource = '''
// GENERATED — do not edit. Produced by tom_dart_editor_bundler.
import 'package:tom_dart_analysis/tom_dart_analysis.dart';

abstract final class SummaryScopes {
  static const dartPlain = 'dart-plain';
  static const d4rtFlutter = 'd4rt-flutter';

  /// Loads + parses every bundle once and registers it by name. Idempotent.
  static Future<void> initialize() async {
    await SummaryScopeRegistry.instance.register(
      const SummaryScopeAsset(
        name: dartPlain,
        sdkSummaryAsset: 'assets/summaries/sdk_summary.sum',
        packageSummaryAsset: null,
        implicitImports: ['dart:async', 'dart:collection', 'dart:math'],
      ),
    );
    await SummaryScopeRegistry.instance.register(
      const SummaryScopeAsset(
        name: d4rtFlutter,
        sdkSummaryAsset: 'assets/summaries/sdk_summary.sum',
        packageSummaryAsset: 'assets/summaries/d4rt-flutter/packages.sum',
        implicitImports: ['package:flutter/material.dart'],
        allowedPackagePrefixes: ['package:flutter/', 'package:vector_math/'],
      ),
    );
  }
}
''';

/// Minimal stub of the `tom_dart_analysis` API surface the generated helper
/// targets (`SummaryScopeAsset` + `SummaryScopeRegistry`). The real types are
/// in `tom_dart_analysis`; this fixture proves the generated source *analyzes
/// clean against the documented contract* without the analyzer.
const String _tomDartAnalysisStub = '''
/// Test stub mirroring the `summary_scopes.md` §4 descriptor + registry surface.
class SummaryScopeAsset {
  final String name;
  final String sdkSummaryAsset;
  final String? packageSummaryAsset;
  final List<String> implicitImports;
  final List<String> allowedPackagePrefixes;
  const SummaryScopeAsset({
    required this.name,
    required this.sdkSummaryAsset,
    this.packageSummaryAsset,
    this.implicitImports = const [],
    this.allowedPackagePrefixes = const [],
  });
}

class SummaryScopeRegistry {
  static final SummaryScopeRegistry instance = SummaryScopeRegistry._();
  SummaryScopeRegistry._();
  Future<void> register(SummaryScopeAsset asset) async {}
}
''';

void main() {
  group('generateScopeInitHelper', () {
    test('matches the `summary_scopes.md` §3.4 golden source exactly', () {
      expect(generateScopeInitHelper(_goldenConfig()), _goldenSource);
    });

    test('camelCases names and omits empty allowed-prefixes', () {
      const config = BundlerConfig(
        outDir: 'assets/summaries',
        generatedHelper: 'lib/generated/summary_scopes.g.dart',
        sdkSummary: 'sdk_summary.sum',
        bundles: [
          SummaryBundleSpec(name: 'dart-plain', sdkOnly: true),
        ],
      );
      final src = generateScopeInitHelper(config);
      expect(src, contains("static const dartPlain = 'dart-plain';"));
      // sdk-only → null package asset, empty implicit imports.
      expect(src, contains('packageSummaryAsset: null,'));
      expect(src, contains('implicitImports: [],'));
      // No allowed-prefixes line when the list is empty.
      expect(src, isNot(contains('allowedPackagePrefixes:')));
    });
  });

  group('writeScopeInitHelper', () {
    test('writes the file at generatedHelper relative to baseDir', () {
      final base = Directory(p.join(
        bundlerPackageRoot,
        'ztmp',
        'helper_writer_test',
        DateTime.now().microsecondsSinceEpoch.toString(),
      ))
        ..createSync(recursive: true);
      addTearDown(() => base.deleteSync(recursive: true));

      final result = writeScopeInitHelper(
        config: _goldenConfig(),
        baseDir: base.path,
      );

      final expected =
          p.normalize(p.join(base.path, 'lib/generated/summary_scopes.g.dart'));
      expect(result.path, expected);
      expect(result.scopeCount, 2);
      expect(File(expected).readAsStringSync(), _goldenSource);
    });
  });

  group('generated helper analyzes clean against the documented API', () {
    test('dart analyze reports no issues for the emitted source', () async {
      final pkg = Directory(p.join(
        bundlerPackageRoot,
        'ztmp',
        'helper_writer_test',
        'consumer-${DateTime.now().microsecondsSinceEpoch}',
      ))
        ..createSync(recursive: true);
      addTearDown(() => pkg.deleteSync(recursive: true));

      // A self-contained package literally named `tom_dart_analysis` so the
      // generated `import 'package:tom_dart_analysis/...'` resolves to the
      // stub.
      File(p.join(pkg.path, 'pubspec.yaml')).writeAsStringSync('''
name: tom_dart_analysis
environment:
  sdk: ^3.0.0
''');
      final libDir = Directory(p.join(pkg.path, 'lib'))
        ..createSync(recursive: true);
      File(p.join(libDir.path, 'tom_dart_analysis.dart'))
          .writeAsStringSync(_tomDartAnalysisStub);

      // Emit the helper into the stub package at its configured location.
      writeScopeInitHelper(config: _goldenConfig(), baseDir: pkg.path);

      final pubGet = await Process.run(
        'dart',
        ['pub', 'get'],
        workingDirectory: pkg.path,
      );
      expect(pubGet.exitCode, 0,
          reason: 'pub get failed: ${pubGet.stderr}\n${pubGet.stdout}');

      final analyze = await Process.run(
        'dart',
        ['analyze', '--fatal-infos', '--fatal-warnings'],
        workingDirectory: pkg.path,
      );
      expect(analyze.exitCode, 0,
          reason: 'analyze reported issues:\n${analyze.stdout}\n${analyze.stderr}');
    });
  });
}
