import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';

/// DocSpecs left-panel "Navigator" tab.
///
/// Lists the document roots (Solution Blueprint first, a separator, then the
/// rest alphabetically) and drives the *active root* on the shared
/// [SpecDocumentController]. Selecting a root re-renders the document editor as
/// that projection over the **same** underlying document — switching never
/// copies or forks data (step 20 / `tom_specs_editor_specification.md` §14).
class RootNavigator extends ForgeView {
  RootNavigator({required this.controller})
    : _title = ValueNotifier<String>('Navigator'),
      _titleExtension = ValueNotifier<String?>(null);

  /// The shared controller whose active root this navigator drives.
  final SpecDocumentController controller;

  final ValueNotifier<String> _title;
  final ValueNotifier<String?> _titleExtension;

  @override
  IconData get icon => Icons.account_tree_outlined;

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  Widget buildMain(BuildContext context) =>
      RootNavigatorList(controller: controller);

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}
