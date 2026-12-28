// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_webwork_core_en.json, no entry is unused, every element
// has its type suffix and keys, parameters match, and no user-visible literal
// is left in lib/ but the ones below, each with why it is not translated.
// Run through the testkit's process (test/support/webwork_coverage_process.dart).
@Timeout(Duration(minutes: 4))
library;

import 'package:test/test.dart';

import 'support/webwork_coverage_process.dart';

const _commit =
    'a revision message the storage records with a write, as a commit '
    'message is: read in its history, not shown in the UI';
const _toString = "a type's toString, a developer's form";
const _format =
    'a name the D1 container format fixes (a KDBX field or entry title)';
const _conflict =
    'the D1 §9.6 save warning, worded alike in both serializations and '
    'stored as a record of the container';
const _strip =
    'the password-strip warning the bundle manifest stores and '
    'webworkStrippedHeadline reads back: a record of the container';
const _developer = 'an English developer message for the log, never shown';
const _html = 'HTML the sanitizer and the emitters write';

void main() {
  test('texts and code agree', () async {
    await expectCoreCoverage(
      'texts',
      allowed: const [
        (file: 'lib/src/kdbx/kdbx_collaboration_store.dart', text: 'Update annotations in {}', reason: _commit),
        (file: 'lib/src/kdbx/kdbx_collaboration_store.dart', text: 'Snapshot the collaboration file before retiring it', reason: _commit),
        (file: 'lib/src/kdbx/kdbx_collaboration_store.dart', text: 'Convert collaboration file to the encrypted form', reason: _commit),
        (file: 'lib/src/kdbx/kdbx_collaboration_store.dart', text: 'Carry collaboration history across the conversion', reason: _commit),
        (file: 'lib/src/kdbx/kdbx_collaboration_store.dart', text: 'Convert collaboration file to the plaintext form', reason: _commit),
        (file: 'lib/src/storage/commit_prefix.dart', text: 'Webwork', reason: _commit),
        (file: 'lib/src/storage/document_store.dart', text: 'webwork: save {} (v{})', reason: _commit),
        (file: 'lib/src/storage/document_store.dart', text: 'webwork: save as {} (v{})', reason: _commit),
        (file: 'lib/src/kdbx/kdbx_store.dart', text: 'Notes', reason: _format),
        (file: 'lib/src/kdbx/kdbx_store.dart', text: 'Webwork Assets', reason: _format),
        (file: 'lib/src/kdbx/kdbx_store.dart', text: 'Webwork Preferences', reason: _format),
        (file: 'lib/src/kdbx/kdbx_store.dart', text: 'Webwork Office Passwords', reason: _format),
        (file: 'lib/src/kdbx/kdbx_store.dart', text: 'KDBX entry {}', reason: _developer),
        (file: 'lib/src/kdbx/kdbx_store.dart', text: 'Unresolved conflict on section {} is no longer recorded: its ', reason: _conflict),
        (file: 'lib/src/kdbx/kdbx_store.dart', text: 'superseded state was missing from the container it was read from.', reason: _conflict),
        (file: 'lib/src/store/bundle_store.dart', text: 'Unresolved conflict on section {} is no longer recorded: its ', reason: _conflict),
        (file: 'lib/src/store/bundle_store.dart', text: 'superseded state was missing from the container it was read from.', reason: _conflict),
        (file: 'lib/src/model/document.dart', text: 'Password section {} ("{}") was stripped: ', reason: _strip),
        (file: 'lib/src/model/document.dart', text: 'password sections are KDBX-only and cannot be stored in a ', reason: _strip),
        (file: 'lib/src/model/document.dart', text: 'plaintext YAML bundle.', reason: _strip),
        (file: 'lib/src/model/document.dart', text: '{} remembered office file ', reason: _strip),
        (file: 'lib/src/model/document.dart', text: 'not kept: office passwords are KDBX-only and cannot be stored in a ', reason: _strip),
        (file: 'lib/src/model/document.dart', text: 'inline in {}', reason: _developer),
        (file: 'lib/src/model/board.dart', text: 'board match', reason: "the match grammar's name in tom_query's developer messages"),
        (file: 'lib/src/model/dataset.dart', text: 'the record has no id', reason: "a refused record's reason, kept for the log; the user reads the count (dataset.rowsWithoutIdMessage)"),
        (file: 'lib/src/model/dataset.dart', text: 'the record id "{}" is not a UUID', reason: "a refused record's reason, kept for the log; the user reads the count (dataset.rowsWithoutIdMessage)"),
        (file: 'lib/src/model/errors.dart', text: 'is in Webwork format {}, which is newer than format {} ', reason: _developer),
        (file: 'lib/src/model/errors.dart', text: 'that this version of Webwork reads.', reason: _developer),
        (file: 'lib/src/model/errors.dart', text: 'Sections {} and {} would both be saved as ', reason: _developer),
        (file: 'lib/src/model/errors.dart', text: 'tab character in block-scalar indentation; ', reason: "D33 §2.5's wording of a parser cause, the detail of format.unreadableMessage"),
        (file: 'lib/src/model/errors.dart', text: 'Webwork writes spaces only (D33 §2.4)', reason: "D33 §2.5's wording of a parser cause, the detail of format.unreadableMessage"),
        (file: 'lib/src/model/item_operations.dart', text: 'journal membership', reason: _developer),
        (file: 'lib/src/model/item_operations.dart', text: 'mindmap home or membership', reason: _developer),
        (file: 'lib/src/model/item_operations.dart', text: 'mail extension', reason: _developer),
        (file: 'lib/src/model/item_operations.dart', text: 'other fields', reason: _developer),
        (file: 'lib/src/scripting/script_host_contract.dart', text: '{} of an embedded section', reason: _toString),
        (file: 'lib/src/scripting/script_host_contract.dart', text: 'No script host is linked into this build.', reason: "the D32 run record's failure reason, a log record"),
        (file: 'lib/src/scripting/script_permissions.dart', text: 'timeout: {}ms)', reason: _toString),
        (file: 'lib/src/model/errors.dart', text: 'WebworkBlockScalarTabException: line {}: {}', reason: _toString),
        (file: 'lib/src/model/change_event.dart', text: 'WebworkChangeEvent({}, origin: {}', reason: _toString),
        (file: 'lib/src/model/office_passwords.dart', text: 'WebworkOfficePasswords({} sections)', reason: _toString),
        (file: 'lib/src/model/dataset.dart', text: 'WebworkRecordRef({} in {})', reason: _toString),
        (file: 'lib/src/model/item_index.dart', text: 'WebworkTodoEdit({} on {} {})', reason: _toString),
        (file: 'lib/src/model/mutation.dart', text: 'WebworkSectionEdit({} on {})', reason: _toString),
        (file: 'lib/src/model/mutation.dart', text: 'WebworkChildrenEdit({} on {})', reason: _toString),
        (file: 'lib/src/model/mutation.dart', text: 'WebworkConflictEdit({} on {}, ', reason: _toString),
        (file: 'lib/src/model/password_fields.dart', text: 'WebworkForeignField({}, protected: {})', reason: _toString),
        (file: 'lib/src/model/rebased_heading.dart', text: 'bold paragraph (clamped to {})', reason: _toString),
        (file: 'lib/src/settings/ai_settings.dart', text: 'WebworkAiWorkspaceCandidate({} on {})', reason: _toString),
        (file: 'lib/src/sync/sync_settings.dart', text: 'pollInterval: {}s', reason: _toString),
        (file: 'lib/src/model/web_embed.dart', text: 'allow-scripts allow-same-origin allow-popups allow-presentation', reason: _html),
        (file: 'lib/src/model/web_embed.dart', text: ' rel="noopener noreferrer"', reason: _html),
        (file: 'lib/src/model/web_embed.dart', text: 'Tab', reason: 'an HTML entity name'),
        (file: 'lib/src/serialize/serialized_block.dart', text: '<iframe src="{}"></iframe>', reason: _html),
      ],
    );
  });
}
