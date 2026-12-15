/// The annotation panel on a section (D11 §8.1): `tom_annotations_ui`'s
/// [TomAnnotationPanel] over Webwork's anchors — a section's id, a block of
/// the section as the position.
library;

import 'package:flutter/material.dart';
import 'package:tom_annotations_ui/tom_annotations_ui.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../content/section_editor_hosting.dart';
import '../shell/app_state.dart';
import '../keys/key_prompt.dart';
import 'block_selection.dart';

/// The annotations on section [sectionId] of the document at
/// [documentLocator].
class WebworkSectionAnnotationPanel extends StatelessWidget {
  final String documentLocator;
  final String sectionId;

  /// Shows the annotations without offering to change them.
  final bool readOnly;

  const WebworkSectionAnnotationPanel({
    super.key,
    required this.documentLocator,
    required this.sectionId,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    final host = WebworkAnnotationPanelHost(
      app: WebworkAppState.of(context),
      documentLocator: documentLocator,
    );
    return TomScope.defaultScope.runInScope(
      () => TomScope.withScope(
        'tom_annotations_ui',
        () => TomAnnotationPanel(
          key: ValueKey('$documentLocator#$sectionId'),
          anchor: sectionId,
          host: host,
          readOnly: readOnly,
        ),
      ),
    );
  }
}

/// The panel's host over the app: the folder's store, the identity's
/// author, the app's clock and editors, the document's history.
class WebworkAnnotationPanelHost implements TomAnnotationPanelHost {
  WebworkAnnotationPanelHost({
    required this.app,
    required this.documentLocator,
  });

  final WebworkAppState app;
  final String documentLocator;

  @override
  TomAnnotationStore? get store => app.annotationsFor(documentLocator);

  @override
  late final TomAnchorResolver anchors = WebworkSectionAnchors(
    app: app,
    documentLocator: documentLocator,
  );

  @override
  String get author => app.annotations!.author;

  @override
  CalendarClock get clock => app.clock;

  @override
  TomAnnotationEditorRegistry get editors => app.annotationEditors;

  @override
  void record(TomAnnotationEdit edit) =>
      app.undoFor(documentLocator)?.recordAnnotation(edit);

  @override
  void deliveryFailed(
    TomAnnotationScope scope, {
    required String anchor,
    required String label,
    required Object error,
  }) => app.annotations?.reportDeliveryFailure(
    scope,
    webworkAnnotationDeliveryNotice(
      scope: scope.folder,
      sectionId: anchor,
      label: label,
      error: error,
    ),
  );

  @override
  void refresh() => app.annotations?.refresh();
}

/// Webwork's anchors: an anchor is a section of the document, a position a
/// block of it. A password section takes section-level annotations only and
/// offers no text — its fields are never projected.
class WebworkSectionAnchors implements TomAnchorResolver {
  WebworkSectionAnchors({required this.app, required this.documentLocator});

  final WebworkAppState app;
  final String documentLocator;

  WebworkSection? _section(String anchor) =>
      app.workspace.documents[documentLocator]?.sections[anchor];

  @override
  String labelOf(String anchor) => _section(anchor)?.headline ?? '';

  @override
  bool resolves(String anchor) => _section(anchor) != null;

  @override
  bool resolvesPosition(String anchor, String position) {
    final section = _section(anchor);
    return section != null && webworkSectionHasBlock(section, position);
  }

  @override
  String textAt(String anchor, String? position) {
    final section = _section(anchor);
    if (section == null || anchorLevelOnly(anchor)) return '';
    return position == null
        ? section.headline
        : webworkSectionPlainText(section, blockId: position);
  }

  @override
  String? selectedPosition(String anchor) {
    final selection = app.blockSelection;
    if (selection == null) return null;
    return selection.appliesTo(documentLocator, anchor)
        ? selection.blockId
        : null;
  }

  @override
  bool anchorLevelOnly(String anchor) =>
      _section(anchor)?.type == WebworkSectionType.password;

  @override
  void jumpTo(String anchor, String? position) {
    app.openSection(WebworkSectionTarget(documentLocator, anchor));
    if (position != null) {
      app.setBlockSelection(
        WebworkBlockSelection(
          documentLocator: documentLocator,
          sectionId: anchor,
          blockId: position,
        ),
      );
    }
  }

  @override
  Object? subjectOf(String anchor) => _section(anchor);
}

/// The scope `tom_annotations_ui` is mounted at in Webwork's roots: where its
/// components are constructed and its texts read.
TomScope webworkAnnotationUiScope() => TomScope.defaultScope.runInScope(
  () => TomScope.withScope('tom_annotations_ui', () => TomScope.current),
);

/// The texts of `tom_annotations_ui`, for the sentences Webwork's own
/// surfaces borrow from it.
TomTexts webworkAnnotationUiTexts() => TomTexts(webworkAnnotationUiScope());

/// The D11 §5 panel for [scope] in a dialog, in the module's scope, with the
/// anchors the folder's open documents hold and the P8 key prompt.
Future<void> showWebworkBackendMigration(
  BuildContext context,
  WebworkAppState app,
  TomAnnotationController controller,
  TomAnnotationScope scope,
) => webworkAnnotationUiScope().runInScope(
  () => showTomBackendMigration(
    context,
    controller,
    scope,
    heldAnchors: () => app.sectionIdsOpenIn(scope),
    keyFlow: withWebworkKeyFlow,
  ),
);
