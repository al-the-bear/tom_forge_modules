import 'package:meta/meta.dart';
import '../serialize/plain_text_emitter.dart';
import '../serialize/section_projection.dart';
import '../serialize/serialized_block.dart';
import 'document.dart';
import 'mutation.dart';
import 'section.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'user_message.dart';

/// The items of a `list` section (D8 §2.1, format spec §7.3): an **ordered**
/// item list.
///
/// List order is user-meaningful — it is the display order — so the codec
/// preserves it verbatim and never sorts.
class WebworkTodoList {
  final List<TomItem> items;

  WebworkTodoList({List<TomItem>? items}) : items = items ?? [];

  /// The item with [id], or null.
  TomItem? byId(String id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// Items in the **done group** (D8 §2.2): `completed` and `cancelled`.
  Iterable<TomItem> get done => items.where((i) => i.isDone);

  /// Items outside the done group, in stored order.
  Iterable<TomItem> get open => items.where((i) => !i.isDone);
}

/// [items] — records in the workspace todo schema's flat form, or
/// `TomItem`s — as inline children of a list (format spec §7.3).
List<WebworkChild> webworkInlineItems(Iterable<Object?> items) => [
  for (final item in items)
    WebworkChild.inline(switch (item) {
      final TomItem item => item,
      final Map<Object?, Object?> map => TomItem.fromMap(map),
      _ => throw FormatException('A list item is not a record: $item'),
    }),
];

/// Codec between [WebworkTodoList] and a `list` section (format spec §7.3).
///
/// A list is a container whose items are its `children`: light items inline,
/// in the user's order, between the reference slots of the items that grew
/// into sections of their own. [WebworkTodoList] holds the inline items; the
/// slots stay where they are when a list is stored back.
class WebworkTodoCodec {
  const WebworkTodoCodec();

  /// The inline items of [children], in their order.
  @visibleForTesting
  WebworkTodoList listFromChildren(List<WebworkChild> children) =>
      WebworkTodoList(
        items: [
          for (final child in children)
            if (child.isInline) child.item!,
        ],
      );

  WebworkTodoList listFromSection(WebworkSection section) {
    if (section.type != WebworkBodyKind.list) {
      throw StateError(
        'Section ${section.id} is ${section.type.name}, not a list',
      );
    }
    return listFromChildren(section.children);
  }

  /// [list]'s items as children, with the reference slots of [existing] kept
  /// where they stood: each slot after the inline item it followed, and a
  /// slot whose item is gone after the nearest earlier one that remains.
  List<WebworkChild> childrenFromList(
    WebworkTodoList list, {
    List<WebworkChild> existing = const [],
  }) {
    final after = <String?, List<WebworkChild>>{};
    final kept = {for (final item in list.items) item.id};
    String? anchor;
    for (final child in existing) {
      if (child.isInline) {
        if (kept.contains(child.ref.sectionId)) anchor = child.ref.sectionId;
        continue;
      }
      (after[anchor] ??= []).add(child);
    }
    return [
      ...?after[null],
      for (final item in list.items) ...[
        WebworkChild.inline(item),
        ...?after[item.id],
      ],
    ];
  }

  /// Replaces [section]'s items with [list]'s, through the D2 §2.3 mutation
  /// API. Returns the inverse, or null when the items were already these.
  WebworkMutation? storeListInSection(
    WebworkSection section,
    WebworkTodoList list, {
    ForgeText label = const WebworkCoreText('undo.editTodoListText.label'),
  }) {
    if (section.type != WebworkBodyKind.list) {
      throw StateError(
        'Section ${section.id} is ${section.type.name}, not a list',
      );
    }
    return webworkWriteChildren(
      section,
      childrenFromList(list, existing: section.children),
      label: label,
    );
  }

  /// The D8 §3.1 / D5 §7 projection: one checkbox list item per todo, whose
  /// text is `title (priority, due YYYY-MM-DD, estimate)` with parenthesized
  /// facets only when set, and whose box is checked for the done group.
  ///
  /// This is the **single** place a todo's rendering is decided. The §7
  /// serialize visitor delegates here rather than formatting a todo itself —
  /// the copy in a visitor would be the one nobody's type tests cover, so
  /// print output would drift from copy-paste output unnoticed.
  List<WebworkSerializedBlock> project(WebworkTodoList list) => [
    for (final item in list.items) projectItem(item),
  ];

  /// [project] over a `todo` section's stored body — the
  /// [WebworkSectionProjection] the §7 registry binds.
  List<WebworkSerializedBlock> projectBody(WebworkProjectionContext context) =>
      project(listFromSection(context.section));

  WebworkListItemBlock projectItem(TomItem item) {
    final facets = <String>[
      if (item.priority != null) item.priority!.wire,
      if (item.due != null) 'due ${TomItem.encodeDate(item.due!)}',
      if (item.estimate != null) item.estimate!,
    ];
    return WebworkListItemBlock(
      facets.isEmpty
          ? item.headline
          : '${item.headline} (${facets.join(', ')})',
      checked: item.isDone,
    );
  }

  /// The plain-text flavor of [project] — `- [ ] title (…)`, `- [x] …` for the
  /// done group.
  ///
  /// Derived, not written twice: the bullet and the box are Markdown syntax and
  /// belong to [WebworkPlainTextEmitter], which is also what turns the same
  /// projection into an HTML checkbox.
  List<String> plainTextLines(WebworkTodoList list) =>
      const WebworkPlainTextEmitter().emit(project(list));
}
