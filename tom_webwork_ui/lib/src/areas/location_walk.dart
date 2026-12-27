/// One walk through a registered location: the Webwork documents in every
/// container form, the todo files and the `.vcf` files it holds, a few
/// folder levels deep. What the repository scan (D4 §2.1, the predefined
/// documents) and the item areas' gathering (D4 §2.1, what an area gathers)
/// both read.
library;

import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_storage_ui/tom_storage_ui.dart' show tomGitJoin;

/// What a location holds, as locators.
class WebworkLocationContents {
  const WebworkLocationContents({
    this.documents = const [],
    this.todoFiles = const [],
    this.vcards = const [],
  });

  /// `*.webwork/`, `*.webwork.zip`, `*.webwork.kdbx`.
  final List<String> documents;

  /// `*.todo.yaml`.
  final List<String> todoFiles;

  /// `*.vcf`.
  final List<String> vcards;
}

/// How deep a walk looks below the place: its own entries and two levels of
/// folders.
const webworkLocationWalkDepth = 3;

/// [name] inside the folder [folder] names.
String webworkLocatorWithin(String folder, String name) {
  if (folder.startsWith(TomGitLocator.scheme)) return tomGitJoin(folder, name);
  return folder.endsWith('/') || folder.endsWith(':')
      ? '$folder$name'
      : '$folder/$name';
}

/// Whether [name] is a Webwork document's in one of its container forms.
bool webworkIsDocumentName(String name) {
  final bare = (name.endsWith('/') ? name.substring(0, name.length - 1) : name)
      .toLowerCase();
  return bare.endsWith('.webwork') ||
      bare.endsWith('.webwork.zip') ||
      bare.endsWith('.webwork.kdbx');
}

/// Walks [folder] through [storage]. A Webwork bundle, a dot folder and
/// `.history/` are not looked into; a folder that cannot be listed is
/// passed. Yields to the event loop after each listing, so a long walk never
/// holds a frame.
Future<WebworkLocationContents> webworkWalkLocation(
  TomStorage storage,
  String folder,
) async {
  final documents = <String>[];
  final todoFiles = <String>[];
  final vcards = <String>[];
  Future<void> walk(String place, int depth) async {
    final List<TomStorageEntry> entries;
    try {
      entries = await storage.list(place);
    } on Object {
      return;
    }
    await Future<void>.delayed(Duration.zero);
    for (final entry in entries) {
      final locator = webworkLocatorWithin(place, entry.name);
      final lower = entry.name.toLowerCase();
      if (webworkIsDocumentName(entry.name)) {
        documents.add(
          locator.endsWith('/')
              ? locator.substring(0, locator.length - 1)
              : locator,
        );
      } else if (entry.isFile && lower.endsWith('.todo.yaml')) {
        todoFiles.add(locator);
      } else if (entry.isFile && lower.endsWith('.vcf')) {
        vcards.add(locator);
      } else if (entry.isDirectory &&
          depth + 1 < webworkLocationWalkDepth &&
          !entry.name.startsWith('.')) {
        await walk(locator, depth + 1);
      }
    }
  }

  await walk(folder, 0);
  return WebworkLocationContents(
    documents: documents,
    todoFiles: todoFiles,
    vcards: vcards,
  );
}
