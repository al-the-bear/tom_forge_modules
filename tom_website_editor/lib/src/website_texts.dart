import 'package:flutter/widgets.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_website_editor_core/tom_website_editor_core.dart';

/// The scope, below the website editor's own, its core's texts
/// (`tom_website_editor_core_en.json`) are mounted at: an application mounts
/// `tom_website_editor_core` at `<website editor scope>.$websiteCoreScope`,
/// so every copy of the editor carries the core's words with it.
const String websiteCoreScope = 'tom_website_editor_core';

/// [text], a message of the core (a validation issue, a failed placeholder),
/// as a [ForgeText] the website editor's text scope resolves: its id read
/// below [websiteCoreScope].
ForgeText websiteCoreForgeText(WebsiteCoreText text) {
  final id = '$websiteCoreScope.${text.id}';
  return ForgeText.id(id, params: text.params);
}

/// The grade of a plain widget (no `tom_flutter_ui` component) that is the
/// element [authId] under [textScope], narrowed by the grade of the view
/// above [context]: the widget is not built for `none` and does not act for
/// `disabled` and `read`.
TomAuthState websiteElementGrade(
  BuildContext context,
  ForgeTextScope textScope,
  String authId,
) => ForgeAuthGrade.narrow(context, textScope.auth(authId));

/// A view's [body] as the user may use it: the host draws the view below
/// its grade (`forgeViewBody`), and a view the user may only read takes no
/// input — its `tom_flutter_ui` components are graded by their own elements,
/// not by the view's.
Widget websiteViewBody(BuildContext context, Widget body) => IgnorePointer(
  ignoring: !ForgeAuthGrade.narrow(context, TomAuthState.full).isInteractive,
  child: body,
);
