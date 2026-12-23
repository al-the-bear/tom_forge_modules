// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_editors_shared_en.json, no entry is unused, every
// element has its type suffix and keys, parameters match, and no
// user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _toStringFiles = {
  'EditorActionDescriptor({}, category={}, ':
      'lib/src/forge_bridge/editor_action_descriptor.dart',
  'ForgeAction({}, menu={}, ': 'lib/src/forge_bridge/forge_action.dart',
  'TextEditingContextImpl({} chars, ':
      'lib/src/text_editing/forge_text_context.dart',
  '{} selections, cursor={})': 'lib/src/text_editing/forge_text_context.dart',
  'ForgeTextState({} chars, {})':
      'lib/src/text_editing/history/forge_text_history.dart',
};

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_editors_shared',
      carriers: const [
        TextIdCarrier.call(
          r'\bEditorsSharedText',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(
          r'\bForgeText\.id',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(
          r'\b[tT]extScope\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      nonUserCalls: const [
        r'^ForgeText\.literal$',
        // Developer logs.
        r'(^|\.)_?log$',
      ],
      allowedLiterals: [
        for (final key in const ['Ctrl', 'Shift', 'Alt'])
          AllowedLiteral(
            file: 'lib/src/forge_bridge/forge_shortcut_key.dart',
            text: key,
            reason: 'the name printed on a modifier key, as in every menu',
          ),
        const AllowedLiteral(
          file: 'lib/src/forge_bridge/forge_validation_bridge.dart',
          text: 'Schema',
          reason: "a diagnostic's source, the producer's id",
        ),
        for (final text in const [
          'EditorActionDescriptor({}, category={}, ',
          'ForgeAction({}, menu={}, ',
          'TextEditingContextImpl({} chars, ',
          '{} selections, cursor={})',
          'ForgeTextState({} chars, {})',
        ])
          AllowedLiteral(
            file: _toStringFiles[text]!,
            text: text,
            reason: 'toString or a debug line, for developers',
          ),
      ],
    );
  });
}
