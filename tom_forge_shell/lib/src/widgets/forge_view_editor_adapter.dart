import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

/// Wraps a [ForgeView] as a surface so it can appear as a tab in the middle
/// (editor) panel: it holds no document. The panel shell makes one when a
/// view or a panel tab is dropped on the editor area.
///
/// The view is drawn as in a panel ([forgeViewBody]), so its own grade
/// applies; while [authorizationReadOnly] is set it is drawn below `read`
/// ([forgeEditorBody]) and narrows its elements by it.
class ForgeViewEditorAdapter extends ForgeSurfaceEditor {
  ForgeViewEditorAdapter(this.view)
    : _syntheticUri = Uri.parse(
        'forge-view://${view.title.value.replaceAll(' ', '-').toLowerCase()}',
      );

  /// The view shown in the editor tab.
  final ForgeView view;
  final Uri _syntheticUri;

  @override
  ValueListenable<String> get title => view.title;
  @override
  ValueListenable<String?> get titleExtension => view.titleExtension;
  @override
  IconData get icon => view.icon;
  @override
  ForgeComponentSizeHints get sizeHints => view.sizeHints;
  @override
  Widget buildMain(BuildContext context) =>
      forgeEditorBody(this, (context) => forgeViewBody(context, view));
  @override
  Widget buildCopy(BuildContext context) => forgeEditorBody(
    this,
    (context) => forgeViewBody(context, view, build: view.buildCopy),
  );
  @override
  List<ForgeAction> get actions => view.actions;
  @override
  List<ForgeAction> get headerActions => view.headerActions;
  @override
  Uri get uri => _syntheticUri;
}
