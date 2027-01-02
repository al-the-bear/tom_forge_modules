/// woneprpd78 — the D3 §1.2 `collaboration` group has one reader.
///
/// The D11 §5 backend pin was read from the controller's settings and the
/// D11 §4.2 form pin by the root's factory, from an object of its own. A root
/// that bound one and not the other resolved backends from a pin it had and
/// forms from a pin it did not, and nothing failed: a form preference that does
/// not reach the chooser writes a second collaboration file beside the first.
///
/// The controller now hands the factory both.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const folderA = '/ws/a';
const folderB = '/ws/b';

typedef Asked = ({
  String folder,
  TomAnnotationBackend backend,
  TomCollaborationForm? form,
});

void main() {
  late List<Asked> asked;

  TomAnnotationController controllerWith(
    TomCollaborationSettings settings,
  ) {
    final controller = TomAnnotationController(
      scopeFor: webworkAnnotationScopeFor,
      settings: settings,
      createStore: (scope, backend, form) {
        asked.add((folder: scope.folder, backend: backend, form: form));
        return TomAnnotationStoreResult(
          TomSidecarAnnotationStore(
            scope: scope,
            medium: TomMemoryBundleMedium(),
          ),
        );
      },
    );
    addTearDown(controller.dispose);
    return controller;
  }

  setUp(() => asked = []);

  test(
      'WONEPRPD78-1: the factory is handed the form the settings ask for in '
      'that folder, and none where they ask for none [0930]', () async {
    final controller = controllerWith(TomCollaborationSettings(
      forms: {folderA: TomCollaborationForm.kdbx},
    ));

    await controller.retain('$folderA/handbook.webwork');
    await controller.retain('$folderB/manual.webwork');

    expect(asked, [
      (
        folder: folderA,
        backend: TomAnnotationBackend.sidecar,
        form: TomCollaborationForm.kdbx,
      ),
      (
        folder: folderB,
        backend: TomAnnotationBackend.sidecar,
        form: null,
      ),
    ]);
  });

  test(
      'WONEPRPD78-2: settings adopted after construction are the ones the '
      'next open is built from, in both halves [0930]', () async {
    // The shape of a root: the controller is built before the settings
    // container has been read, and adopts the group when it has.
    final controller = controllerWith(TomCollaborationSettings());
    controller.adoptSettings(TomCollaborationSettings(
      forms: {folderA: TomCollaborationForm.yaml},
      backends: {folderA: TomAnnotationBackend.sidecar},
    ));

    await controller.retain('$folderA/handbook.webwork');

    expect(asked.single.form, TomCollaborationForm.yaml);
    expect(asked.single.backend, TomAnnotationBackend.sidecar);
  });

  test(
      'WONEPRPD78-3: a form applied from the settings panel reaches a '
      'folder opened afterwards [0930]', () async {
    final controller = controllerWith(TomCollaborationSettings());
    await controller.applySettings(
      controller.settings.withForm(folderB, TomCollaborationForm.kdbx),
    );

    await controller.retain('$folderB/manual.webwork');

    expect(asked.single.form, TomCollaborationForm.kdbx);
  });
}
