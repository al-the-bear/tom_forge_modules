// The element a policy grades an action by (the workspace guideline
// ui_authorization.md): ForgeAction.authPath.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_editors_shared/text_types.dart';
import 'package:tom_forge_core/tom_forge_core.dart'
    show ForgeText, ForgeTextResolver;

class _Resolver implements ForgeTextResolver {
  @override
  String resolve(ForgeText text) => 'resolved ${text.key}';
}

ForgeAction _action({String label = '', ForgeText? title, String? authId}) =>
    ForgeAction(
      id: 'a.run',
      label: label,
      title: title,
      authId: authId,
      execute: (_) async => null,
      isEnabled: () => true,
      isVisible: () => true,
    );

void main() {
  test('the path is the title\'s element: the id without its key', () {
    expect(
      _action(title: const ForgeText.id('actions.saveAction.label')).authPath,
      'actions.saveAction',
    );
    expect(
      _action(title: const ForgeText.id('files.rename.renameAction.tooltip'))
          .authPath,
      'files.rename.renameAction',
    );
  });

  test('authId overrides the title, and serves a literal label', () {
    expect(
      _action(
        title: const ForgeText.id('actions.saveAction.label'),
        authId: 'actions.saveAllAction',
      ).authPath,
      'actions.saveAllAction',
    );
    expect(
      _action(label: 'Save', authId: 'actions.saveAction').authPath,
      'actions.saveAction',
    );
  });

  test(
      'no path: a literal label, a key with a fallback, a literal title, '
      'an id without a key', () {
    expect(_action(label: 'Save').authPath, isNull);
    expect(
      _action(title: const ForgeText('forge.save.label', 'Save')).authPath,
      isNull,
    );
    expect(_action(title: const ForgeText.literal('Save')).authPath, isNull);
    expect(_action(title: const ForgeText.id('save')).authPath, isNull);
  });

  test(
      'withTextResolver keeps the authId, and binds an action that has '
      'only an authId', () {
    final resolver = _Resolver();
    final titled = _action(
      title: const ForgeText.id('actions.saveAction.label'),
      authId: 'actions.other',
    ).withTextResolver(resolver);
    expect(titled.textResolver, same(resolver));
    expect(titled.authPath, 'actions.other');

    final labelled = _action(
      label: 'Save',
      authId: 'actions.saveAction',
    ).withTextResolver(resolver);
    expect(labelled.textResolver, same(resolver));
    expect(labelled.label, 'Save');

    final plain = _action(label: 'Save');
    expect(plain.withTextResolver(resolver), same(plain));
  });
}
