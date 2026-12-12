import 'package:flutter/widgets.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthorizer;
import 'package:tom_editors_shared/text_types.dart' show StandardEditingActions;
import 'package:tom_forge_core/tom_forge_core.dart'
    show
        ForgeActionSetting,
        ForgeBoolSetting,
        ForgeChoiceSetting,
        ForgeConfigurationDescription,
        ForgeFontFamilySetting,
        ForgeSetting,
        ForgeSettingsGroup;

import '../components/forge_editor.dart';
import '../components/forge_view.dart';
import '../text/forge_text_scope.dart';
import 'forge_action_auth.dart';

/// [id] as the name of a screen element of type [suffix] (the workspace
/// guideline `i18n.md` section 3): the id's words in lowerCamelCase, then
/// the suffix — `outline` and `View` give `outlineView`, `md.preview` and
/// `Editor` give `mdPreviewEditor`, `plain-text` gives `plainTextEditor`.
/// An id that already ends in the suffix keeps it once (`yamlEditor`).
String forgeElementName(String id, String suffix) {
  final words = id
      .split(RegExp('[^A-Za-z0-9]+'))
      .where((word) => word.isNotEmpty)
      .toList();
  if (words.isEmpty) return suffix[0].toLowerCase() + suffix.substring(1);
  final buffer = StringBuffer(words.first[0].toLowerCase())
    ..write(words.first.substring(1));
  for (final word in words.skip(1)) {
    buffer
      ..write(word[0].toUpperCase())
      ..write(word.substring(1));
  }
  final name = buffer.toString();
  return name.endsWith(suffix) && name.length > suffix.length
      ? name
      : '$name$suffix';
}

/// The authorization id of the view a module contributes with the placement
/// id [viewId] (`forge.view.outline`), relative to the module's package:
/// `views.<name>View`, the name from the id's last segment
/// (`views.outlineView`).
String forgeViewAuthId(String viewId) =>
    'views.${forgeElementName(viewId.split('.').last, 'View')}';

/// The authorization id of the editor [editorId] (an editor type's or an
/// editor choice's id), relative to the package of the module that offers
/// it: `editors.<name>Editor` (`editors.yamlEditor`).
String forgeEditorAuthId(String editorId) =>
    'editors.${forgeElementName(editorId, 'Editor')}';

/// The authorization id of the configuration tile of the description
/// [descriptionId], relative to the package of the module that contributes
/// it: `configuration.<name>Panel`.
String forgeConfigurationAuthId(String descriptionId) =>
    'configuration.${forgeElementName(descriptionId, 'Panel')}';

/// The authorization id of the section [sectionId] of the description
/// [descriptionId] (one configuration tile): a child of the description's
/// element, `configuration.<name>Panel.<section>Section`. Its title is the
/// element's `title`.
String forgeSectionAuthId(String descriptionId, String sectionId) =>
    '${forgeConfigurationAuthId(descriptionId)}.'
    '${forgeElementName(sectionId, 'Section')}';

/// The authorization id of the group [groupId] of a section
/// ([forgeSectionAuthId]): a child of the section,
/// `...<section>Section.<group>Section`. It narrows the settings it holds.
String forgeGroupAuthId(
  String descriptionId,
  String sectionId,
  String groupId,
) =>
    '${forgeSectionAuthId(descriptionId, sectionId)}.'
    '${forgeElementName(groupId, 'Section')}';

/// The authorization id of the setting [settingId] of the description
/// [descriptionId]: a child of the tile ([forgeConfigurationAuthId]) named
/// by the setting's id and the suffix of its control ([controlSuffix]:
/// `Switch`, `Select`, `Field`, ...).
String forgeSettingAuthId(
  String descriptionId,
  String settingId,
  String controlSuffix,
) =>
    '${forgeConfigurationAuthId(descriptionId)}.'
    '${forgeElementName(settingId, controlSuffix)}';

/// The type suffix of the control a [setting] is edited with, which names
/// its authorization element ([forgeSettingAuthId]): `Switch` for an on/off
/// setting, `Select` for a choice, `Button` for an action, `Field` for
/// everything else.
String forgeSettingControlSuffix(ForgeSetting<Object> setting) =>
    switch (setting) {
      ForgeBoolSetting() => 'Switch',
      ForgeChoiceSetting() || ForgeFontFamilySetting() => 'Select',
      ForgeActionSetting() => 'Button',
      _ => 'Field',
    };

/// Every authorization id of [description], relative to the package of the
/// module that contributes it: the description ([forgeConfigurationAuthId]),
/// its sections ([forgeSectionAuthId]) and their groups
/// ([forgeGroupAuthId]), and each of its settings ([forgeSettingAuthId]). What the module declares in
/// its `_auth.json`, and what its coverage test names as used
/// (`expectAuthCoverage(usedIds: ...)`), since the ids are data.
List<String> forgeConfigurationAuthIds(
  ForgeConfigurationDescription description,
) => [
  forgeConfigurationAuthId(description.id),
  for (final section in description.sections) ...[
    forgeSectionAuthId(description.id, section.id),
    for (final entry in section.entries)
      if (entry is ForgeSettingsGroup)
        forgeGroupAuthId(description.id, section.id, entry.id),
  ],
  for (final setting in description.settings)
    forgeSettingAuthId(
      description.id,
      setting.id,
      forgeSettingControlSuffix(setting),
    ),
];

// ---------------------------------------------------------------------------
// The grade of a subtree
// ---------------------------------------------------------------------------

/// Hands the authorization grade of an element to the widgets below it: a
/// view the user may only read builds its body below
/// `ForgeAuthGrade(grade: TomAuthState.read)`, and what it draws narrows its
/// own grade by it ([ForgeAuthGrade.narrow]) — a child is never wider than
/// its owner (the workspace guideline `ui_authorization.md` section 3).
class ForgeAuthGrade extends InheritedWidget {
  const ForgeAuthGrade({super.key, required this.grade, required super.child});

  /// The owner's grade.
  final TomAuthState grade;

  /// The grade of the nearest owner above [context]; full when none is.
  static TomAuthState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ForgeAuthGrade>()?.grade ??
      TomAuthState.full;

  /// [grade] narrowed by the owner above [context].
  static TomAuthState narrow(BuildContext context, TomAuthState grade) =>
      grade.narrow(of(context));

  /// The owner's grade as the `authorizer` of a `tom_flutter_ui` component
  /// built at [context]: the component grades itself by its own element
  /// (`<scope>.<tomId>`), and this narrows that grade by the owner above, so
  /// a field in a view the user may only read is not editable either.
  static TomAuthorizer authorizer(BuildContext context) {
    final owner = of(context);
    return TomAuthorizer(resolve: (_) => owner);
  }

  @override
  bool updateShouldNotify(ForgeAuthGrade oldWidget) => oldWidget.grade != grade;
}

// ---------------------------------------------------------------------------
// Views
// ---------------------------------------------------------------------------

final Expando<TomAuthState Function()> _viewGrades =
    Expando<TomAuthState Function()>('forgeViewAuth');

/// Says how [view] is graded: [scope]'s answer for [authId]. The kit does it
/// for every view a module contributes with a placement hint
/// (`forgeContributedViews`); an application that places a view of its own
/// calls it itself.
void forgeBindViewAuth(ForgeView view, ForgeTextScope scope, String authId) {
  _viewGrades[view] = () => scope.auth(authId);
}

/// The authorization grade of [view]: what its module's scope answers for
/// its authorization id ([forgeViewAuthId], or the hint's `authId`); full
/// for a view nothing was bound for. Read during build.
TomAuthState forgeViewAuth(ForgeView view) =>
    _viewGrades[view]?.call() ?? TomAuthState.full;

/// The body of [view] as the user may see it ([forgeGradedBody] of the
/// view's grade, [forgeViewAuth]). A host draws a contributed view through
/// this instead of calling `buildMain` itself.
Widget forgeViewBody(
  BuildContext context,
  ForgeView view, {
  Widget Function(BuildContext context)? build,
}) => forgeGradedBody(context, forgeViewAuth(view), build ?? view.buildMain);

/// A component's body as the user may see it at [grade] (narrowed by the
/// grade above it, [ForgeAuthGrade.narrow]): nothing for a grade he may not
/// see, an inactive placeholder with the not-permitted tooltip's text for one
/// that shows no content (disabled), and [build]'s widget below a
/// [ForgeAuthGrade] of the grade otherwise, so a read-only body's children
/// narrow by it. A view's ([forgeViewBody]) and an editor that grades itself
/// draw through it.
Widget forgeGradedBody(
  BuildContext context,
  TomAuthState grade,
  Widget Function(BuildContext context) build,
) {
  final narrowed = ForgeAuthGrade.narrow(context, grade);
  if (!narrowed.isVisible) return const SizedBox.shrink();
  if (!narrowed.showsContent) {
    return ForgeAuthGrade(
      grade: narrowed,
      child: Center(
        child: Opacity(
          opacity: 0.5,
          child: Text(
            forgeNotPermittedTooltip(),
            textAlign: TextAlign.center,
            textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
          ),
        ),
      ),
    );
  }
  return ForgeAuthGrade(
    grade: narrowed,
    child: Builder(builder: build),
  );
}

/// The body of [editor] as the user may see it: [forgeGradedBody] of
/// [grade] (the editor's own, when it grades itself), narrowed to `read`
/// while [ForgeEditor.authorizationReadOnly] is set and rebuilt when that
/// changes. A surface editor, which has no document of text for the host's
/// refusal of the standard editing actions to protect, draws through it;
/// what its body draws narrows its own grade by the [ForgeAuthGrade] above
/// it ([ForgeAuthGrade.narrow]).
Widget forgeEditorBody(
  ForgeEditor editor,
  Widget Function(BuildContext context) build, {
  TomAuthState grade = TomAuthState.full,
}) => ValueListenableBuilder<bool>(
  valueListenable: editor.authorizationReadOnly,
  builder: (context, readOnly, _) => forgeGradedBody(
    context,
    readOnly ? grade.narrow(TomAuthState.read) : grade,
    build,
  ),
);

// ---------------------------------------------------------------------------
// Editors
// ---------------------------------------------------------------------------

final Expando<TomAuthState> _choiceGrades = Expando<TomAuthState>(
  'forgeEditorChoiceAuth',
);

/// Records the authorization [grade] an editor [choice] was gathered with
/// (the editor picker does, and a host that gathers choices of its own).
void forgeBindChoiceAuth(Object choice, TomAuthState grade) {
  _choiceGrades[choice] = grade;
}

/// The authorization grade [choice] was gathered with; full for a choice
/// nothing graded.
TomAuthState forgeChoiceAuth(Object choice) =>
    _choiceGrades[choice] ?? TomAuthState.full;

/// The id of the message a host shows when the user may not open a
/// document in any editor: `editors.notPermittedMessage.text`, with the
/// parameter `{name}`, relative to the host's package (the panel shell's is
/// in `tom_forge_shell_en.json`).
const String forgeEditorNotPermittedMessageId =
    'editors.notPermittedMessage.text';

/// How [forgeEditorNotPermittedMessage] is worded; the host that opens
/// editors installs its text scope's reading of
/// [forgeEditorNotPermittedMessageId]. Null: the id is read under the root
/// scope.
String Function(String name)? forgeEditorNotPermittedMessageText;

/// The message for a document named [name] the user may not open.
String forgeEditorNotPermittedMessage(String name) =>
    forgeEditorNotPermittedMessageText?.call(name) ??
    ForgeTextScope.root.text(
      forgeEditorNotPermittedMessageId,
      params: {'name': name},
    );

/// Whether the user may only read [editor]: authorization graded it `read`
/// when it was opened ([ForgeEditor.authorizationReadOnly]), or the editor
/// is read-only by itself (`capabilities.isReadOnly`).
bool forgeEditorReadOnly(ForgeEditor editor) =>
    editor.authorizationReadOnly.value || editor.capabilities.isReadOnly;

/// The standard editing actions that leave a document as it is: a
/// read-only editor still runs them.
const Set<String> forgeReadingActionIds = {
  StandardEditingActions.copyActionId,
  StandardEditingActions.selectAllActionId,
};

/// Whether [editor] refuses the action [actionId] because the user may only
/// read it ([forgeEditorReadOnly]): every standard editing action but the
/// reading ones ([forgeReadingActionIds]) changes or saves the document, and
/// so do the editor's own editing actions
/// ([ForgeEditor.ownEditingActionIds]). The kit's `executeAction` asks this
/// before it hands an action on, so a read-only editor is not edited through
/// the menus, the tool bars or the shortcuts even where its own body does
/// not honour the grade yet.
bool forgeEditorRefuses(ForgeEditor editor, String actionId) =>
    ((StandardEditingActions.standardActionIds.contains(actionId) &&
            !forgeReadingActionIds.contains(actionId)) ||
        editor.ownEditingActionIds.contains(actionId)) &&
    forgeEditorReadOnly(editor);

/// The name of the item at [uri] as a message words it: its last path
/// segment, else the URI itself.
String forgeContentItemName(Uri uri) =>
    uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '$uri';
