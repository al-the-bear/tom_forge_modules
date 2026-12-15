/// A write to an item store outside the document, reversible on the
/// document's history (D2 §2.3 `moveItem`, §7).
///
/// A move between stores writes the document *and* another store. The
/// document's half is a mutation it records itself; the other half is this,
/// recorded through [WebworkMutationRecorder.recordStoreEdit] in the same
/// group, so one Undo reverses the whole move.
library;

import 'package:tom_basics/diagnostics.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

/// One reversible write to [store]: the item [id] went from [before] to
/// [after] (null: absent).
///
/// Like a `TomAnnotationEdit` it carries both sides, so applying it is one
/// call and answers the way back: [undo] puts [before] back and returns the
/// edit that restores [after].
class WebworkStoreEdit {
  /// The store written.
  final TomItemStore store;

  /// The item written.
  final String id;

  /// The item as it was, with its home; null when the store had none.
  final TomStoredItem? before;

  /// The item as written, with its home; null when the write removed it.
  final TomStoredItem? after;

  /// The step's label, in the user's words.
  final String label;

  const WebworkStoreEdit({
    required this.store,
    required this.id,
    required this.before,
    required this.after,
    required this.label,
  });

  /// Restores [before] in [store] and answers the edit that restores [after].
  Future<WebworkStoreEdit> undo() async {
    final previous = before;
    if (previous == null) {
      await store.delete(id);
    } else {
      await store.write(previous.item, container: previous.home.container);
    }
    return WebworkStoreEdit(
      store: store,
      id: id,
      before: after,
      after: before,
      label: label,
    );
  }
}

/// The D3 §7 finding for a store reversal the store **refused**: the item
/// keeps its value there, and the document's half of the same step was put
/// back.
TomDiagnosticNotice webworkStoreReversalNotice({
  required WebworkStoreEdit edit,
  required Object error,
}) => TomDiagnosticNotice(
  operation: 'store.reverse',
  level: TomDiagnosticLevel.error,
  fields: {
    'store': edit.store.storeId,
    'item': edit.id,
    'error': error.runtimeType.toString(),
  },
  message:
      '“${edit.label}” could not be reversed for item ${edit.id} in '
      '${edit.store.storeId}: $error. Nothing in the step was changed — the '
      'item keeps its value there and any change to the document in the same '
      'step was put back — and it is still in the history; reversing it '
      'again will retry.',
);
