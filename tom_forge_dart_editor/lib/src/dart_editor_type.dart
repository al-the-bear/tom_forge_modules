import 'package:tom_dart_editor/tom_dart_editor.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

import 'forge_dart_editor.dart';
import 'dart_editor_configuration.dart';

/// The Dart editor type: `.dart` files in [ForgeDartEditor], reading its
/// analysis summaries where [ForgeDartSummariesByHost] says for the
/// request's host.
///
/// Each call makes a new type in the current scope, where its texts are
/// read, it is graded (`editors.dartEditor`) and its editors run: an
/// application calls it in the scope it mounts this package under (by
/// default the package name, `tom_forge_dart_editor`) and takes it with the
/// other editor types it opens files with (the panel shell:
/// `ForgeShellComponents(editorTypes: [...])`).
ForgeKitEditorType forgeDartEditorType() {
  final textScope = ForgeTextScope();
  return ForgeKitEditorType(
    id: 'dart',
    label: const ForgeText.id('editors.dartEditor.title'),
    description: const ForgeText.id('editors.dartEditor.description'),
    extensions: const ['dart'],
    actionDescriptors: forgeDartEditorScoped(
      textScope,
      () => DartEditorActions.descriptors,
    ),
    configuration: ForgeDartEditorConfiguration.description,
    textScope: textScope,
    create: (request) => ForgeDartEditor(
      controller: DartCodeController(
        initialCode: request.content,
        uri: request.uri,
      ),
      module: request.module,
      api: request.api,
      summaries: ForgeDartSummariesByHost.of(request.host),
      textScope: textScope,
    ),
  );
}

/// Where the Dart editors an application opens read their analysis
/// summaries, by the host value its editor requests carry
/// ([ForgeKitEditorRequest.host]; the panel shell's is its layout
/// controller): the running app's own assets ([ForgeDartSummaryAssets.root])
/// unless the app is built on a package that carries them.
abstract final class ForgeDartSummariesByHost {
  static final Expando<ForgeDartSummaryAssets> _summaries = Expando(
    'dartSummaryAssets',
  );

  /// The summaries the Dart editors of [host] read; [ForgeDartSummaryAssets.root]
  /// when none were set or there is no host.
  static ForgeDartSummaryAssets of(Object? host) =>
      (host == null ? null : _summaries[host]) ?? ForgeDartSummaryAssets.root;

  /// Sets the summaries the Dart editors of [host] read.
  static void set(Object host, ForgeDartSummaryAssets assets) =>
      _summaries[host] = assets;
}
