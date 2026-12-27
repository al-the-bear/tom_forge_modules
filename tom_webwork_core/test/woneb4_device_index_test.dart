/// 07_woneb4 — the item index follows a further store without emitting
/// after it is disposed: a store read that finishes later is dropped.
library;

import 'dart:async';

import 'package:test/test.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

/// A store whose reads after the first [readAll] wait for [gate].
class _SlowStore implements TomItemStore {
  final _changes = StreamController<TomItemChange>.broadcast(sync: true);
  Completer<void>? gate;

  @override
  String get storeId => 'slow';

  @override
  bool get readOnly => true;

  @override
  TomFieldSet get heldFields => TomFieldSet.base;

  @override
  Future<TomStoredItem?> read(String id) async {
    await gate?.future;
    return TomStoredItem(
      TomItem.fromMap({
        'id': id,
        'title': id,
        'status': 'not-started',
        'item_types': ['todo'],
      }),
      const TomItemHome(store: 'slow'),
    );
  }

  @override
  Stream<TomItem> readAll() => const Stream.empty();

  @override
  Future<TomStoredItem> write(TomItem item, {String? container}) =>
      throw UnsupportedError('read-only');

  @override
  Future<bool> delete(String id) => throw UnsupportedError('read-only');

  @override
  Stream<TomItemChange> watch() => _changes.stream;

  void change(String id) =>
      _changes.add(TomItemChange(TomItemChangeKind.added, id, store: storeId));
}

void main() {
  test(
    'W4-1: a store read finishing after dispose is dropped [1227]',
    () async {
      final store = _SlowStore();
      final index = await WebworkItemIndex.load(
        stores: [WebworkIndexedStore(store, WebworkIndexSource.todoFile)],
      );
      store
        ..gate = Completer<void>()
        ..change('late');
      await index.dispose();
      store.gate!.complete();
      // Nothing is added to the closed stream: no error reaches the zone.
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(index.entries, isEmpty);
    },
  );
}
