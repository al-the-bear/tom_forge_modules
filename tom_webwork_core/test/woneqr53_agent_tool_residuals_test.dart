/// woneqr53 — the D35 residuals in core: AI-off documents are not discovered
/// (§3.2, D13 §4 rule 2), `E_SCRIPT_FAILED` names its step (§3.6), the MCP
/// server stamps its own entries (§6.2), the registry is closed by type
/// (§7.1), the preview's dry run (§7.4, D31 §3.2), the `agentTools` master
/// switch and default scope (§10), and the D35-2 audit against the real tree.
library;

// Section references: D35

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_build_base/seams.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../tool/package_seams.dart';

import 'support/texts.dart';

const idRootA = '00000000-0000-4000-8000-0000000053a0';
const idNoteA = '00000000-0000-4000-8000-0000000053a1';
const idScriptA = '00000000-0000-4000-8000-0000000053a2';
const idMadeByScript = '00000000-0000-4000-8000-0000000053a3';
const idRootB = '00000000-0000-4000-8000-0000000053b0';
const idNoteB = '00000000-0000-4000-8000-0000000053b1';

WebworkDocument docA() => WebworkDocument.of(
  rootId: idRootA,
  sections: [
    WebworkSection(
      id: idRootA,
      headline: 'Handbook',
      type: WebworkBodyKind.container,
      children: const [
        WebworkChild(ref: WebworkRef(sectionId: idNoteA)),
        WebworkChild(ref: WebworkRef(sectionId: idScriptA)),
      ],
    ),
    WebworkSection(
      id: idNoteA,
      headline: 'Shared plans',
      type: WebworkBodyKind.richtext,
    ),
    WebworkSection(
      id: idScriptA,
      headline: 'Tidy',
      type: WebworkBodyKind.script,
      content: const {'language': 'dart', 'source': 'void main() {}'},
    ),
  ],
);

WebworkDocument docB() => WebworkDocument.of(
  rootId: idRootB,
  sections: [
    WebworkSection(
      id: idRootB,
      headline: 'Private diary',
      type: WebworkBodyKind.container,
      children: const [WebworkChild(ref: WebworkRef(sectionId: idNoteB))],
    ),
    WebworkSection(
      id: idNoteB,
      headline: 'Secret plans',
      type: WebworkBodyKind.richtext,
    ),
  ],
);

void main() {
  group('WONEQR53-6 the binding takes the closed registry (§7.1)', () {
    test('WONEQR53-6-B: the registry is constructed once, in '
        'agent_tool_set.dart, and every other set is derived from it — the '
        'D35-2R seam over the real tree', () {
      expect(
        auditToolRegistryClosure(resolveWebworkRoot(Directory.current.path)),
        isEmpty,
      );
      final source = File(
        webworkJoin(
          resolveWebworkRoot(Directory.current.path),
          toolRegistryHome,
        ),
      ).readAsStringSync();
      expect(
        RegExp(r'\bAgentToolRegistry\s*(<[^>]*>)?\s*\(').allMatches(source),
        hasLength(1),
        reason: 'one construction: the closed set',
      );
    });
  });

  group('WONEQR53-8 agentTools.enabled and agentTools.defaultScope (§10)', () {
    test('WONEQR53-8-A: both default on, round-trip, and an untouched group '
        'stays empty', () {
      const defaults = WebworkAgentToolSettings.defaults;
      expect(defaults.enabled, isTrue);
      expect(defaults.defaultScope.allowWrite, isTrue);
      expect(defaults.toMap(), isEmpty);
      const edited = WebworkAgentToolSettings(
        enabled: false,
        defaultScope: WebworkAgentDefaultScope(allowWrite: false),
      );
      expect(edited.toMap(), {
        'enabled': false,
        'defaultScope': {'allowWrite': false},
      });
      expect(WebworkAgentToolSettings.decode(edited.encode()), edited);
    });

    test('WONEQR53-8-B: the decoder refuses what is not a setting — consent '
        'in the scope above all', () {
      for (final bad in [
        'enabled: yes please',
        'defaultScope: [1]',
        'defaultScope: {allowWrite: 1}',
        'defaultScope: {allowedTypes: [password]}',
        'defaultScope: {allowScriptExecution: true}',
      ]) {
        expect(
          () => WebworkAgentToolSettings.decode(bad),
          throwsA(isA<WebworkFormatException>()),
          reason: bad,
        );
      }
      expect(
        () => WebworkAgentToolSettings.decode(
          'defaultScope: {allowScriptExecution: true}',
        ),
        throwsA(
          isA<WebworkFormatException>().having(
            (e) => e.message,
            'message',
            contains('per invocation'),
          ),
        ),
      );
    });

    test('WONEQR53-8-D: the effective state conjoins the switch, after the '
        'global one and before folder and document', () {
      const ai = WebworkAiSettings();
      const off = WebworkAgentToolSettings(enabled: false);
      expect(
        webworkAiSwitchFor(settings: ai, agentTools: off),
        WebworkAiSwitch.offByAgentTools,
      );
      expect(
        webworkAiSwitchFor(
          settings: const WebworkAiSettings(enabled: false),
          agentTools: off,
        ),
        WebworkAiSwitch.offBySettings,
      );
      expect(
        webworkAiSwitchFor(
          settings: ai,
          agentTools: WebworkAgentToolSettings.defaults,
        ),
        WebworkAiSwitch.on,
      );
      expect(
        webworkAiSwitchFor(settings: ai),
        WebworkAiSwitch.on,
        reason: 'the switch governs the agent surface only',
      );
      expect(
        coreText(WebworkAiSwitch.offByAgentTools.reason),
        'Agent tools are switched off in settings.',
      );
    });
  });

  group('WONEQR53-10 the D35-2 audit, against the real tree', () {
    final webworkRoot = resolveWebworkRoot(Directory.current.path);

    test('WONEQR53-10-A: the real tree holds — the scripts package renders the '
        'derived set and never names the full registry', () {
      expect(auditScriptToolSet(webworkRoot), isEmpty);
      final bridges = File(
        p.join(webworkRoot, 'tom_webwork_scripts/lib/src/script_bridges.dart'),
      ).readAsStringSync();
      expect(bridges, contains(scriptToolSetSymbol));
    });

    test('WONEQR53-10-B: and it would notice — a fixture naming the full '
        'registry is a D35-2 violation', () {
      final workspaceRoot = resolveWorkspaceRoot(webworkRoot);
      final root = Directory(p.join(workspaceRoot, 'ztmp', 'woneqr53', 'tree'));
      if (root.existsSync()) root.deleteSync(recursive: true);
      addTearDown(() {
        if (root.existsSync()) root.deleteSync(recursive: true);
      });
      final pkg = p.join(root.path, interpreterHostPackage);
      File(p.join(pkg, 'pubspec.yaml'))
        ..createSync(recursive: true)
        ..writeAsStringSync('name: $interpreterHostPackage\n');
      File(p.join(pkg, 'lib', 'bridges.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          'final a = $scriptToolSetSymbol;\nfinal b = $fullToolSetSymbol;\n',
        );
      final violations = auditScriptToolSet(root.path);
      expect(violations, hasLength(1));
      expect(violations.single.seam, 'D35-2');
      expect(violations.single.message, contains('bridges.dart'));
    });
  });
}
