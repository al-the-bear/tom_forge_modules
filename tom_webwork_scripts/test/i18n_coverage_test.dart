// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_webwork_scripts_en.json, no entry is unused, parameters
// match, and no user-visible literal is left in lib/ but the ones below.
//
// Not user text, and skipped by call:
// - the D35 tool schema (`_Tool`, `AgentToolArgument`, `AgentToolSchema`):
//   the tool and argument descriptions the model reads, a protocol like the
//   argument names, in English; the shell shows none of them;
// - what the stub writer and the interpreter set-up write (`write`,
//   `writeln`): Dart source.
import 'package:test/test.dart';
import 'package:tom_webwork_testkit/text_coverage.dart';

const _code = 'Dart source or a script type name the interpreter knows';
const _developer = 'an English developer message for the log, never shown';

void main() {
  test('texts and code agree', () {
    expectWebworkTextCoverage(
      'tom_webwork_scripts',
      nonUserCalls: [
        r'^(_Tool|AgentToolArgument|AgentToolSchema)$',
        r'(^|\.)writeln?$',
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/agents/agent_tool.dart',
          text: '(current document)',
          reason: 'the locator of a run that names none: data an agent echoes',
        ),
        AllowedLiteral(
          file: 'lib/src/d4rt_formula_backend.dart',
          text: "import '{}';\nvoid main() {}",
          reason: _code,
        ),
        AllowedLiteral(
          file: 'lib/src/d4rt_formula_backend.dart',
          text: 'Formula',
          reason: _code,
        ),
        AllowedLiteral(
          file: 'lib/src/dom/dom.dart',
          text: 'WebworkDomBudgetException: the run exceeded its budget of {} ',
          reason: _developer,
        ),
        AllowedLiteral(
          file: 'lib/src/dom/dom.dart',
          text: 'document mutations.',
          reason: _developer,
        ),
        AllowedLiteral(
          file: 'lib/src/dom/dom.dart',
          text: 'The target is not fully visible to this handle.',
          reason: _developer,
        ),
        AllowedLiteral(
          file: 'lib/src/script_bridges.dart',
          text: 'Document',
          reason: _code,
        ),
        AllowedLiteral(
          file: 'lib/src/script_bridges.dart',
          text: 'Dom',
          reason: _code,
        ),
        AllowedLiteral(
          file: 'lib/src/script_bridges.dart',
          text: 'Section?',
          reason: _code,
        ),
        AllowedLiteral(
          file: 'lib/src/script_bridges.dart',
          text: 'Formula',
          reason: _code,
        ),
        AllowedLiteral(
          file: 'lib/src/script_bridges.dart',
          text: 'Ref',
          reason: _code,
        ),
        AllowedLiteral(
          file: 'lib/src/script_bridges.dart',
          text: 'Section',
          reason: _code,
        ),
        AllowedLiteral(
          file: 'lib/src/script_bridges.dart',
          text: 'Appointment',
          reason: _code,
        ),
      ],
    );
  });
}
