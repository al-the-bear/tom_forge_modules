/// Webwork core document model + plaintext YAML bundle serialization.
///
/// This entry point is the **plaintext, network-free, platform-neutral path**,
/// and it is kept that way by three seams rather than by three packages:
///
/// - it must never import the KDBX layer (`package:tom_kdbx_store`) — the KDBX
///   serializer lives behind `package:tom_webwork_core/tom_webwork_kdbx.dart`
///   (the Webwork strategy, section 2.1, constraint 4);
/// - it must never import `package:tom_github_api` or an HTTP stack — the
///   GitHub storage backend lives behind
///   `package:tom_webwork_core/tom_webwork_github.dart` (the overarching
///   specification, section 5, obligation S26: *core stays network-free*);
/// - it must never import `dart:io` — the local-filesystem backend lives
///   behind `package:tom_webwork_core/tom_webwork_io.dart`, because D3 §5
///   gives web a GitHub backend and *no* local filesystem.
///
/// Re-exporting any of them from here would make the seam decorative: every
/// consumer of the default entry point would link the dependency whether or not
/// it ever opens a remote, encrypted, or on-disk document — and in the
/// `dart:io` case, would lose the web platform outright.
///
/// The `dart:io` seam is the one that needs a real guard rather than a
/// convention, and the guard is the **import audit**, not the compiler:
/// dart2js *accepts* `dart:io`, linking web stubs that throw when called, so a
/// leak surfaces as a browser crash on an unexercised path rather than as a
/// failed build. `tool/package_seams.dart` walks this library's in-package
/// import closure on every CI run — the annotation module's included, since a
/// barrel walk only proves that nothing exported *today* reaches the banned
/// side — and bans
/// `package:tom_forge_core/tom_forge_core.dart` by URI, because the closure
/// walk stops at package boundaries and that barrel's file-system libraries
/// import `dart:io` behind it. `wonecodeprpb3_web_safe_core_test.dart`
/// additionally compiles this library with dart2js, which catches the errors
/// dart2js *does* raise (`dart:ffi`, `dart:mirrors`, unsupported constructs).
library;

export 'package:tom_annotations/tom_annotations.dart';
export 'src/ai/generated_text.dart';
export 'src/ai/trail_medium.dart';
export 'src/categories/category_resolver.dart';
export 'src/diagnostics/script_run_diagnostics.dart';
export 'src/formula/sheet_engines.dart';
export 'src/formula/sheet_references.dart';
export 'src/ical/ical_import.dart';
export 'src/ical/icalendar.dart';
export 'src/model/atomic_scope.dart';
export 'src/model/annotation_scope.dart';
export 'src/model/asset.dart';
export 'src/model/appointment.dart';
export 'src/model/board.dart';
export 'src/model/contacts.dart'
    show
        WebworkContactsImport,
        webworkContactRef,
        webworkContactsOf,
        webworkPlanContactsImport,
        webworkPutContact,
        webworkRemoveContact,
        webworkResolveContactRef;
export 'src/model/board_projection.dart';
export 'src/model/change_event.dart';
export 'src/model/mutation.dart';
export 'src/model/new_section_content.dart';
export 'src/model/dataset.dart';
export 'src/model/device_item_index.dart';
export 'src/model/document.dart';
export 'src/model/single_section.dart';
export 'src/model/office_passwords.dart';
export 'src/model/item_operations.dart';
export 'src/model/store_edit.dart';
export 'src/model/errors.dart';
export 'src/model/user_message.dart';
export 'src/model/event_index.dart';
export 'src/model/format_migration.dart';
export 'src/model/format_version.dart';
export 'src/model/password.dart';
export 'src/model/password_exclusion.dart';
export 'src/model/password_fields.dart';
export 'src/model/preferences.dart';
export 'src/model/locator.dart';
export 'src/model/ref.dart';
export 'src/model/rebased_heading.dart';
export 'src/model/ref_resolver.dart';
export 'src/model/rich_text.dart';
export 'src/model/rich_text_sets.dart';
export 'src/model/web_embed.dart';
export 'src/model/script.dart';
export 'src/model/section.dart';
export 'src/model/section_index_target.dart';
export 'src/model/sheet.dart';
export 'src/model/sheet_shift.dart';
export 'src/model/slug.dart';
export 'src/model/file_section.dart';
export 'src/model/item_index.dart';
export 'src/model/item_stores.dart';
export 'src/model/smart_list.dart';
export 'src/model/todo_list.dart';
export 'src/model/todo_transfer.dart';
export 'src/model/toc_generator_kind.dart';
export 'src/model/tree_path.dart';
export 'src/model/undo.dart';
export 'src/ops/resolve_conflict.dart';
export 'src/ops/section_refs.dart';
export 'src/query/backlink_index.dart';
export 'src/query/index_sections.dart';
export 'src/scripting/script_host_contract.dart';
export 'src/scripting/script_permissions.dart';
export 'src/scripting/script_run_record.dart';
export 'src/search/section_text.dart';
export 'src/serialize/plain_text_emitter.dart';
export 'src/serialize/section_projection.dart';
export 'src/serialize/serialized_block.dart';
export 'src/notifications/notification.dart';
export 'src/notifications/notification_center.dart';
export 'src/problems/document_problems.dart';
export 'src/problems/problems.dart';
export 'src/settings/agent_tool_settings.dart';
export 'src/settings/area_documents.dart';
export 'src/settings/ai_settings.dart';
export 'src/settings/device_settings.dart';
export 'src/settings/notification_settings.dart';
export 'src/settings/publishing_settings.dart';
export 'src/settings/roaming_preferences.dart';
export 'src/settings/scripting_settings.dart';
export 'src/settings/settings_names.dart';
export 'src/storage/document_codec.dart';
export 'src/storage/document_format.dart';
export 'src/storage/document_store.dart';
export 'src/storage/local_copies.dart';
export 'src/storage/commit_prefix.dart';
export 'src/storage/session_token.dart';
export 'src/storage/storage_failure.dart';
export 'src/store/bundle_repackage.dart';
export 'src/store/bundle_store.dart';
export 'src/store/merge.dart';
export 'src/sync/sync_settings.dart';
export 'src/sync/sync_unit.dart';
export 'src/yaml/document_snapshot.dart';
export 'src/yaml/section_codec.dart';
