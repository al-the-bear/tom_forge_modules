import 'package:tom_annotations_ui/tom_annotations_ui.dart';

import 'package:tom_area_layout/tom_area_layout.dart' show TomAreaPanel;

import '../collaboration/block_selection.dart';
import '../notifications/activity_panel.dart'
    show
        webworkActivityHarmonium,
        webworkActivityTabId,
        WebworkActivitySections;
import '../notifications/notification_sources.dart';
import '../notifications/system_notifications.dart';
import '../problems/problem_sources.dart';
import '../ai/ai_tab.dart' show WebworkAiTabLink;
import '../configuration/webwork_configuration.dart' show WebworkConfiguration;
import '../scripting/scripts_panel.dart' show webworkScriptsTabId;
import '../problems/problem_diagnostics.dart';
import '../problems/problems_tab.dart' show webworkProblemsView;
import '../output/output_channels.dart'
    show WebworkOutputChannels, webworkOutputView;

import 'package:tom_forge_core/tom_forge_core.dart'
    show DefaultDiagnosticManager;
import 'package:tom_forge_output_view/tom_forge_output_view.dart'
    show ForgeOutputView;
import 'package:tom_forge_problems_view/tom_forge_problems_view.dart'
    show ForgeProblemsFilter, ForgeProblemsView;

import '../notifications/notifications_panel.dart' show WebworkReminderActions;

import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart' show TomTodoAgentOffers;
import 'package:tom_core_agentic/agent_tools.dart';
import 'package:tom_core_sync/tom_core_sync.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization;
import 'package:tom_basics/diagnostics.dart';
import 'package:tom_basics/utilities.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/tom_core_storage.dart'
    show TomObjectCeiling, tomDefaultObjectCeilingBytes;
import 'package:tom_ai_trail_ui/tom_ai_trail_ui.dart';
import 'package:tom_credentials_ui/tom_credentials_ui.dart';
import 'package:tom_host_ui/tom_host_ui.dart';
import 'package:tom_ui_support/tom_ui_support.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../actions/action_focus.dart';
import '../actions/context_menu_seam.dart';
import '../ai/ai_controller.dart';
import '../content/attachment.dart';

import 'package:tom_file_system/tom_file_system.dart' show TomFileSystem;

import '../files/kit_files.dart';
import '../files/office_passwords.dart';
import '../content/content_view_registry.dart';
import '../content/history_commands.dart';
import '../content/render_scope.dart';
import '../content/rich_text_commands.dart';
import '../content/section_editor_hosting.dart';
import '../ai/ai_actions.dart';
import '../actions/action_table.dart';
import '../navigation/breadcrumb.dart';
import '../scripting/script_actions.dart';
import '../structure/structure_flow.dart';
import 'created_section_notice.dart';
import 'section_editor_grade.dart' show webworkSectionEditorGrade;
import '../controller/workspace_controller.dart';
import '../files/workspace_seam.dart';
import '../keys/key_controller.dart';
import '../lifecycle/autosave.dart';
import '../lifecycle/unsaved_dialogs.dart'
    show webworkUnreadableCopyMessage, webworkUnsavedNote;
import '../lifecycle/lifecycle_controller.dart';
import '../lifecycle/referenced_documents.dart';
import '../navigation/explorer_controller.dart';
import '../navigation/tree.dart';
import '../scripting/script_source_editor.dart';
import '../scripting/script_controller.dart';
import '../sync/sync_controller.dart';
import 'cache_controller.dart';
import 'device_settings_controller.dart';
import 'document_state.dart';
import 'areas.dart';
import 'layout_persistence.dart';
import 'preferences_controller.dart';
import 'panels/settings_storage_banner.dart';
import 'shell_actions.dart';
import '../actions/sheet_shift_flow.dart';
import '../structure/section_picker.dart';

import 'package:tom_webwork_export/tom_webwork_export.dart';

import '../texts/resolve_text.dart';
import '../tabs/kit_api.dart';
import '../tabs/tab_editor.dart' show WebworkTabHistory;
import '../tabs/tabs.dart';
import '../area_documents/area_documents.dart'
    show WebworkAreaDocumentsController;
import '../areas/gathering.dart'
    show WebworkAreaGathering, WebworkTodoFileStores;
import '../areas/calendar/calendar_area.dart' show WebworkCalendarAreaState;
import '../areas/contacts/contacts_area.dart' show WebworkContactsAreaState;
import '../areas/journal/journal_area.dart' show WebworkJournalState;
import '../areas/section_areas.dart' show WebworkSectionAreaState;
import '../areas/reminders/reminders_area.dart'
    show WebworkDueRemindersBadge, WebworkRemindersState;
import '../areas/todos/todos_area.dart' show WebworkTodosState;
import '../notifications/reminder_clock.dart' show WebworkReminderClock;
import '../items/item_views.dart' show WebworkAreaItemViews;
import '../lifecycle/recent_documents.dart';

import 'package:tom_forge_kit/tom_forge_kit.dart'
    show DefaultKitApi, ForgeContentItem, ForgeKitApi, forgeFileSystemFor;

import 'status_line.dart' show webworkDocumentDisplayName;

/// The composition root the shell widgets read from: the workspace state, the
/// document lifecycle, the key flow, the content-view registry, and the derived
/// navigation services (tree builder, search index) kept in step with the set
/// of open documents.
///
/// It listens to the [WebworkWorkspaceController] and mirrors document
/// open/close into the [WebworkSearch] index so the Search panel and Explorer
/// always reflect exactly the open set.
class WebworkAppState extends ChangeNotifier
    implements WebworkSectionEditorHost {
  final WebworkWorkspaceController workspace;
  final WebworkLifecycleController lifecycle;
  final WebworkKeyController keys;
  @override
  final WebworkContentViewRegistry registry;
  final WebworkSearch search;
  final WebworkTreeBuilder treeBuilder;

  /// D3 §2.4 — documents loaded because a reference reached for them, held
  /// **hidden**: they resolve, and they add no tab, tree, sync unit or search
  /// entry. See [WebworkReferencedDocuments] for why.
  late final WebworkReferencedDocuments referenced = WebworkReferencedDocuments(
    open: lifecycle.open,
  );

  /// The one resolver every reader of a `$ref` uses: the open set first — it
  /// carries unsaved edits — and the hidden referenced documents under it.
  late final WebworkDocumentResolver resolver = WebworkLayeredDocuments(
    workspace.resolver,
    referenced,
  );

  /// The D7 §2.3 engine registry over the open documents: one engine per
  /// spreadsheet section, fed by each document's D2 §8.2 stream, so an edit in
  /// one sheet recalculates the dependents in every open sheet that reads it.
  /// Spreadsheet bodies take their engines from it through the render scope.
  late final WebworkSheetEngines sheetEngines = WebworkSheetEngines(
    resolver: resolver,
  );

  /// The D3 §1.2 identity's author id — who what this user writes is
  /// attributed to — or [TomIdentity.unknownAuthorId] when no identity
  /// is set or no annotation controller is bound.
  @override
  String get authorId => annotations?.author ?? TomIdentity.unknownAuthorId;

  /// Who holds each document read-only: the locators a host has set, each
  /// with the holders that set it ([setReadOnly]).
  final Map<String, Set<Object>> _readOnlyHolders = {};

  /// Whether the user may only read the document at [locator]: its body takes
  /// no edit, its frame offers no change, and every action that changes it
  /// ([WebworkAction.changesDocument]) is unavailable (the workspace guideline
  /// `ui_authorization.md` section 3, the `read` grade). Navigating,
  /// searching, selecting and copying go on.
  @override
  bool isReadOnly(String? locator) =>
      locator != null && (_readOnlyHolders[locator]?.isNotEmpty ?? false);

  /// Sets or clears [holder]'s hold on the document at [locator] being
  /// read-only. A host passes the grade it was given: Forge's editor its
  /// `authorizationReadOnly`, one hold per editor, so a document stays
  /// read-only while any editor showing it is graded `read`; the standalone
  /// shell its own grade the same way. Listeners are told when the answer of
  /// [isReadOnly] changes.
  void setReadOnly(String locator, bool readOnly, {Object holder = _shell}) {
    if (_setHold(locator, readOnly, holder)) notifyListeners();
  }

  /// [setReadOnly] without telling the listeners: whether [isReadOnly]
  /// changed for [locator].
  bool _setHold(String locator, bool readOnly, Object holder) {
    final before = isReadOnly(locator);
    final holders = _readOnlyHolders.putIfAbsent(locator, () => {});
    readOnly ? holders.add(holder) : holders.remove(holder);
    if (holders.isEmpty) _readOnlyHolders.remove(locator);
    return isReadOnly(locator) != before;
  }

  static const Object _shell = Object();

  /// The grade of [tab]'s section editor (`editors.<type>Editor`), or null
  /// while its section is not loaded.
  TomAuthState? tabGrade(WebworkTab tab) {
    final section =
        workspace.documents[tab.documentLocator]?.sections[tab.sectionId];
    return section == null ? null : webworkSectionEditorGrade(section.type);
  }

  /// Holds [tab]'s document read-only while its editor is graded below
  /// `full`, and lets go when it is not (the shell's own grade, one hold per
  /// tab, as Forge's editor holds by `authorizationReadOnly`). A tab shows
  /// it when it is built; the app re-checks every open tab when the open set
  /// or the grades change, and drops the hold of a tab that closed.
  void syncTabGrade(WebworkTab tab) {
    if (_syncTabHold(tab)) notifyListeners();
  }

  bool _syncTabHold(WebworkTab tab) {
    final grade = tabGrade(tab);
    if (grade == null) return false;
    return _setHold(tab.documentLocator, grade != TomAuthState.full, tab);
  }

  /// Re-checks every open section tab's grade and drops the holds of tabs
  /// that closed or moved to another locator (Save as): whether any
  /// document's [isReadOnly] changed.
  bool _syncTabHolds() {
    final open = {...tabs.sectionTabs, ...tabs.hostedTabs};
    var changed = false;
    for (final entry in _readOnlyHolders.entries.toList()) {
      final stale = [
        for (final holder in entry.value)
          if (holder is WebworkTab &&
              (!open.contains(holder) || holder.documentLocator != entry.key))
            holder,
      ];
      for (final holder in stale) {
        changed = _setHold(entry.key, false, holder) || changed;
      }
    }
    for (final tab in open) {
      changed = _syncTabHold(tab) || changed;
    }
    return changed;
  }

  void _onGradesChanged() {
    if (_syncTabHolds()) notifyListeners();
  }

  /// What "now" is and whose days the calendar surfaces read (D9 §3 rules 2
  /// and 5): the calendar body opens on [CalendarClock.today], and the
  /// calendar, the appointment editor and the annotation panel's appointment
  /// rows show instants in [CalendarClock.frame]. [CalendarClock.system] — the
  /// device's clock and zone — unless a host or a test supplies another.
  @override
  final CalendarClock clock;

  /// The plain-text clipboard bodies copy to and paste from (a spreadsheet's
  /// cells); the system's unless a root gives another.
  @override
  final WebworkTextClipboard clipboard;

  /// Whether the shell prefetches the documents an opened document refers to
  /// directly (D3 §2.4). On by default; a host that must not read anything the
  /// user did not ask for turns it off.
  @visibleForTesting
  final bool prefetchReferences;

  /// The D28 §8 sync surface.
  ///
  /// Always present, and empty rather than absent for a local-only workspace —
  /// the shell asks it whether to render an indicator instead of every call
  /// site null-checking a controller.
  final WebworkSyncController sync;

  /// The D13 AI surface: the §8 gate every AI affordance reads, and the one
  /// place a model answer is asked for.
  ///
  /// Non-null for the same reason [sync] is, and unavailable by default: "no AI
  /// is wired" is a state the surface can describe truthfully — the action
  /// disables — whereas a nullable controller would push a null check into
  /// every call site on the way to the same answer.
  final WebworkAiController ai;

  /// The D13 §12.5 trail panel: the live trails of the AI sessions, and the
  /// panel's open state, height and tabs.
  ///
  /// Non-null for [ai]'s reason, and without trails by default — which is the
  /// D4 §2.2 "a root with no AI transport has no panel": the panel, its
  /// splitter and its status-line chip are all absent then.
  final TomAiTrailController aiTrail;

  /// The D32/D33 §5 scripting surface: the D32 §1.2 gate every run affordance
  /// reads, the one place a script is asked to run, and the device-local run
  /// state the D33 §5.4 panel shows.
  ///
  /// Non-null and unavailable by default, for the reason [ai] is. The
  /// difference from [ai] is what a false gate *means*: D32 §1.2 makes it "no
  /// host is linked", which is the S25 capability seam and cannot change while
  /// the app runs, so the affordance is hidden rather than disabled.
  @override
  final WebworkScriptController scripts;

  /// The D3 §1.2 roaming `preferences` group.
  ///
  /// Non-null for the reason [sync] is, and holding the built-in defaults
  /// until a root adopts something: "this build read no preferences" is a state
  /// the group describes truthfully, since its defaults *are* what a workspace
  /// with no settings container does.
  ///
  /// It is the one D3 §1.2 group with no controller of its own to live on. The
  /// theme is applied by the composition root to the `MaterialApp` above this
  /// tree; the default categories are read here, as [categoryDefaults]. See
  /// [WebworkPreferencesController].
  final WebworkPreferencesController preferences;

  /// D3 §6: the one way a protected value — a password, a token, a key —
  /// reaches the clipboard. It clears the value after the `preferences`
  /// group's `clipboardClearSeconds` (30 s by default), and only while the
  /// clipboard still holds it.
  ///
  /// Over the port the root binds: the desktop roots bind one that marks the
  /// value concealed where the platform can; the default compares text over
  /// Flutter's `Clipboard`. The password field's copy (D10) consumes it; no
  /// surface copies a protected value any other way.
  @override
  late final TomProtectedClipboard protectedClipboard = TomProtectedClipboard(
    port: _clipboardPort,
    clearAfter: () => preferences.preferences.clipboardClearAfter,
  );
  final TomClipboardPort _clipboardPort;

  /// The D2 §3.3 **root context** every open document resolves against: the
  /// `preferences` group's default categories, as the set they mean.
  ///
  /// A section with no explicit categories inherits these, in the Search panel,
  /// on a board and in the Boards area alike. They are a way of *viewing* the
  /// open set, so they are applied where the shell resolves categories and
  /// nowhere else — a headless caller (an export, a D35 tool) resolves against
  /// the empty set, so its answer does not depend on whose settings it ran
  /// under.
  @override
  Set<String> get categoryDefaults =>
      preferences.preferences.canonicalCategories.toSet();

  /// The defaults the documents' search subscriptions were opened with.
  ///
  /// `WebworkSearch.follow` holds its defaults for the life of the
  /// subscription, so a change to the setting is not seen by an index that is
  /// merely asked again: every open document has to be re-followed, which is
  /// what [_onPreferencesChanged] does when this and [categoryDefaults] differ.
  Set<String> _followedDefaults = const {};

  /// The D3 §3 on-disk cache's settings, or null for a build that keeps no
  /// cache on disk — in which case the settings panel has no section for it.
  final WebworkCacheController? cache;

  /// The D3 §7.1 device-local log, or null when this build keeps none.
  ///
  /// A fact the shell reports rather than a capability it uses, which is why it
  /// is here and not on [actions]: nothing in the shell writes to it, and the
  /// one surface that reads it — the Settings area's Diagnostics section — is
  /// absent when it is null.
  final WebworkDiagnosticsLog? diagnosticsLog;

  /// D34 §4.5's backend choice, or null when this build offers only the
  /// native backend — in which case the Settings area has no section for it.
  final WebworkFormulaBackendChoice? formulaBackend;

  /// Whether the D3 §1.2 settings edited in the Settings area can be kept this
  /// session — set by the composition root once it has tried to open the
  /// container. Null when the build says nothing, in which case the Settings
  /// area shows no storage banner.
  final WebworkSettingsStorageStatus? settingsStorage;

  /// The D3 §1.2 `tokens` group: what the token prompt keeps a token in, and
  /// what the Settings area's Tokens section lists, replaces and revokes.
  /// Null when the build binds no keeper — a storage command then reports the
  /// missing token instead of asking for it, and the section is absent.
  /// A root that binds [signIn] and no keeper gets the sign-in as its keeper.
  final TomTokenKeeper? tokens;

  /// The status line's sign-in item (D4 §2.3): the host a session is signed
  /// into, on a root whose credential lives for the session — the browser
  /// root. Null on a root that binds none, and the item is absent: the
  /// desktop roots keep tokens in the settings container and surface them in
  /// the Settings area's Tokens section instead.
  final TomSignIn? signIn;

  /// The D3 §1.1 device scope as the Settings area's "This device" tab shows
  /// it: where the file is, or that the build keeps none, and the device
  /// theme. Non-null for the reason [preferences] is — "this build keeps no
  /// device file" is a state it describes truthfully.
  final WebworkDeviceSettingsController device;

  /// Where the shell's own findings are recorded (D3 §7).
  ///
  /// The root's sink, for what the shell itself meets: a document that could
  /// not be opened is shown by the shell, so the shell is what has the event
  /// to log. Discards by default, so a root that binds nothing behaves the
  /// same and records nothing.
  final TomDiagnostics diagnostics;

  /// The D11 collaboration registry, or null when the composition root wired no
  /// annotation backend.
  ///
  /// Nullable where [sync] is not, and the difference is real rather than
  /// stylistic: an empty sync controller is a truthful description of a
  /// local-only workspace, whereas an annotation controller with no store
  /// factory could only ever fail every folder it was asked for. A build that
  /// has not wired collaboration says so by having none.
  final TomAnnotationController? annotations;

  /// The two editors the D11 §8 annotation panel borrows from the content-type
  /// packages (S26).
  ///
  /// Non-nullable where [annotations] is nullable, and the asymmetry is the
  /// same one [sync] already has: an empty registry is a truthful description
  /// of a build that wired no editors, and the panel degrades per slot. A null
  /// registry would only force every call site to null-check its way to the
  /// same answer.
  @override
  final TomAnnotationEditorRegistry annotationEditors;

  /// Findings the composition root wants a person to see once.
  ///
  /// The shell already drains three notice queues, and each belongs to a
  /// controller the shell itself owns. This is the fourth kind: something a
  /// **composition root** discovered, about a subsystem the shell may not name
  /// (S26). The D3 §1.4 settings bootstrap is the first — a wiped keychain
  /// leaves the settings container unopenable, and the shell has no business
  /// knowing what a settings container is.
  ///
  /// A [TomDiagnosticNotice] rather than a string, because a finding like
  /// this has to be **both shown and logged**: the root logs the event and
  /// hands over the same object carrying the sentence, so the two cannot drift.
  /// The shell consumes on display, which is what makes "once per launch" hold
  /// across rebuilds — a warning re-raised on every frame is one a user learns
  /// to dismiss unread.
  List<TomDiagnosticNotice> get notices => List.unmodifiable(_notices);
  final List<TomDiagnosticNotice> _notices = [];

  void reportNotice(TomDiagnosticNotice notice) {
    _notices.add(notice);
    notifyListeners();
  }

  /// Documents whose missing sections have been reported in this session.
  final Set<String> _strippedReported = {};

  /// Says, once, that the container [document] was read from had to leave
  /// sections out.
  ///
  /// **Once per document per session.** A document reopened ten times in a
  /// session says it once; a document opened in a new session, or on another
  /// machine, says it again. The set is never emptied on close for that
  /// reason, and it is not persisted: whether somebody has read the sentence
  /// is not a fact a device can know.
  ///
  /// **A notice, not a dialog.** The save side asks before it strips, because
  /// the user has just acted and can still choose. Here they opened a file.
  /// Nothing can be chosen, so nothing should have to be dismissed.
  ///
  /// Reported where a document enters the workspace and not by a caller of
  /// `open`, so every way in — the open dialog, a restored session, a
  /// reference that pulled a document in — says it.
  void _reportStripped(String locator, WebworkDocument document) {
    if (document.storedWarnings.isEmpty) return;
    if (!_strippedReported.add(locator)) return;
    final named = [
      for (final warning in document.storedWarnings)
        if (webworkStrippedHeadline(warning) case final headline?)
          '"$headline"',
    ];
    final count = document.storedWarnings.length;
    final which = named.isEmpty
        ? ''
        : named.length <= 3
        ? ': ${named.join(', ')}'
        : ': ${named.take(3).join(', ')} and ${named.length - 3} more';
    _notices.add(
      TomDiagnosticNotice(
        operation: 'document.opened.incomplete',
        level: TomDiagnosticLevel.info,
        fields: {'locator': locator, 'sections': count},
        message:
            '"$locator" was saved without '
            '${count == 1 ? 'a password section' : '$count password sections'}'
            '$which. A plaintext document cannot hold them, so they are not '
            'in it. The encrypted document they were saved from still is.',
      ),
    );
    // No `notifyListeners`: this runs inside the pass a workspace change
    // started, and that pass ends in one.
  }

  /// Says that parts of the container [document] was read from could not be
  /// read (D33 §2.5), naming each part, its line and the cause.
  ///
  /// **On every open**, unlike [_reportStripped]: a stripped section is gone
  /// and the sentence is a fact about the past, whereas a broken part is still
  /// in the container, its section is still missing from what is shown, and
  /// the file is still waiting to be mended. A notice that said it once would
  /// leave the next open looking whole.
  ///
  /// Shown and logged from one notice (D3 §7). The log carries the locator,
  /// the section ids and the lines — not the part names, which in a bundle
  /// are built from the headline — and never the cause's text.
  void _reportPartLoadErrors(String locator, WebworkDocument document) {
    final errors = document.partLoadErrors;
    if (errors.isEmpty) return;
    final count = errors.length;
    final notice = TomDiagnosticNotice(
      operation: 'document.part.unreadable',
      fields: {
        'locator': locator,
        'parts': [
          for (final error in errors)
            {'section': error.sectionId, 'line': error.line},
        ],
      },
      message:
          '${count == 1 ? 'A part' : '$count parts'} of "$locator" could '
          'not be read, so ${count == 1 ? 'its section is' : 'their sections '
                    'are'} not shown: '
          '${errors.map((e) => e.detail).join('; ')}. '
          '${count == 1 ? 'It is' : 'They are'} left as ${count == 1 ? 'it '
                    'is' : 'they are'} when the document is saved here; fix the '
          '${count == 1 ? 'part' : 'parts'} and reopen the document.',
    );
    diagnostics.log(notice.event);
    _notices.add(notice);
    // No `notifyListeners`: as [_reportStripped], this runs inside the pass a
    // workspace change started, and that pass ends in one.
  }

  /// Returns the pending notices and empties the queue.
  List<TomDiagnosticNotice> takeNotices() {
    if (_notices.isEmpty) return const [];
    final taken = List<TomDiagnosticNotice>.unmodifiable(_notices);
    _notices.clear();
    return taken;
  }

  /// The document-lifecycle command handlers (icon bar / overlay cluster). The
  /// standalone app sets these; when `null` the corresponding buttons disable.
  WebworkShellActions? actions;

  /// The Workspace browser (D36), when a composition root registered one;
  /// null keeps the Workspace area out of the activity bar and the drawer, and
  /// drops any remembered file tab (D36 §12).
  ///
  /// The host's [WebworkWorkspaceHost.changes] are this state's changes too:
  /// a file tab going dirty redraws the tab row, the icon bar's Save and Undo
  /// and the quit guard exactly as a document does.
  WebworkWorkspaceHost? get workspaceHost => _workspaceHost;
  WebworkWorkspaceHost? _workspaceHost;
  set workspaceHost(WebworkWorkspaceHost? host) {
    _workspaceHost?.changes.removeListener(notifyListeners);
    _workspaceHost = host;
    host?.changes.addListener(notifyListeners);
    notifyListeners();
  }

  /// D36 §5.3: the file editors, by file kind.
  final WebworkFileEditorRegistry fileEditors = WebworkFileEditorRegistry();

  /// D36 §11: the views a pane can show over a folder — the quest view first.
  final WebworkPaneViewRegistry paneViews = WebworkPaneViewRegistry();

  /// The host that draws this state's context menus (D12 §3.3), or null when
  /// the Explorer and the bodies draw their own — the standalone app. Forge's
  /// adapter sets it, so the tree-node, cell and card menus of a hosted
  /// document are the shell's, with the table's entries.
  WebworkContextMenuHost? contextMenuHost;

  /// D33 §3's analyzer-backed script editor, supplied by a composition root
  /// that can mount one here; null keeps every `script` section on the §3.7
  /// plain editor. A root decision rather than a shell dependency, because the
  /// editor is a Forge package whose adoption D33 §3.6 conditions on the
  /// build — its licence path, its platforms, in-memory analysis.
  @override
  WebworkScriptSourceEditor? scriptSourceEditor;

  /// The rich-text body the formatting group commands (D6 §4), when one is
  /// registered.
  @override
  final WebworkRichTextFocus richText = WebworkRichTextFocus();

  /// The Explorer's folds, selection and sub-panels (D4 §6.1), kept here so
  /// they outlive the panel, which is rebuilt whenever the area switches.
  final WebworkExplorerController explorer = WebworkExplorerController();

  /// D4 §2.2/§3.2: writes the pane arrangement and the phone overlay
  /// cluster's corner and arrangement to device settings once the
  /// composition root binds its `write` and a restore has armed it.
  late final WebworkLayoutPersistence layoutPersistence =
      WebworkLayoutPersistence(workspace, tabs: tabs);

  /// D4 §2: the area layout Webwork's frame runs on — its areas
  /// ([webworkAreaLayout]), each area's panels and sizes, the right panel,
  /// the action bar's order. Every root restores it
  /// (`TomAreaLayoutController.restore`), with the device's state store
  /// where it keeps one; the phone layout reads it too.
  late final TomAreaLayoutController areaLayout = webworkAreaLayout(this);

  /// D2 §2.6, D4 §2.1: the area view contract — each area that shows items
  /// registers its row and editor for an item here (Documents in
  /// [webworkAreaLayout]); **Show in its area** and the layout's move-to-area
  /// button ask it where an item is at home.
  final WebworkAreaItemViews itemViews = WebworkAreaItemViews();

  /// D4 §2.1: the documents opened most recently on this device, newest
  /// first — every document the workspace opens is recorded; the Documents
  /// area's empty state lists them. A root with a device file adopts and
  /// persists them.
  final WebworkRecentDocuments recentDocuments = WebworkRecentDocuments();

  /// D4 §2.1: each shortcut area's predefined document — the personal
  /// journal, the contacts document, the idea inbox. A root adopts the
  /// synced `areaDocuments` group into it and binds its persist.
  final WebworkAreaDocumentsController areaDocuments =
      WebworkAreaDocumentsController();

  /// D4 §2.1: what the item areas gather — each area's mode (the device key
  /// `areaGathering`, adopted and persisted by a root), the device index and
  /// its background reading, the registered locations' todo files.
  late final WebworkAreaGathering gathering = _makeGathering();

  /// D36 §7.2: the todo files open in an editor, each as the store its
  /// editor writes through — registered by the Workspace's file tabs, read
  /// and written by the item areas.
  final WebworkTodoFileStores todoFileStores = WebworkTodoFileStores();

  /// D8 §11.6: the Todos area's view, list, filters and selection.
  final WebworkTodosState todos = WebworkTodosState();

  /// D8 §11.3: the Reminders area's smart list or list, its Search words
  /// and the built-in smart lists' filters (the Todos area's smart lists
  /// share them).
  final WebworkRemindersState reminders = WebworkRemindersState();

  /// D8 §11.4: the Journal area's chosen journal.
  final WebworkJournalState journal = WebworkJournalState();

  /// D4 §2.1: the Calendar area's day, hidden calendars and search words.
  final WebworkCalendarAreaState calendarArea = WebworkCalendarAreaState();

  /// D41 §7: the Contacts area's section and what it shows.
  final WebworkContactsAreaState contactsArea = WebworkContactsAreaState();

  /// D4 §2.1: the Boards, Passwords and Scripting areas' choice and search.
  final WebworkSectionAreaState boardsArea = WebworkSectionAreaState();
  final WebworkSectionAreaState passwordsArea = WebworkSectionAreaState();
  final WebworkSectionAreaState scriptingArea = WebworkSectionAreaState();

  /// D4 §2.1: the Reminders area's badge, the open items in Today.
  late final WebworkDueRemindersBadge dueRemindersBadge = _makeBadge();
  bool _badgeMade = false;

  WebworkDueRemindersBadge _makeBadge() {
    _badgeMade = true;
    return WebworkDueRemindersBadge(this);
  }

  bool _gatheringMade = false;

  WebworkAreaGathering _makeGathering() {
    _gatheringMade = true;
    return WebworkAreaGathering(this);
  }

  Set<String> _seenOpen = const {};

  /// D4 §2.2: the Documents area's tabs — kit editors in [areaLayout]'s
  /// panes, following [workspace]'s open documents.
  late final WebworkTabs tabs = WebworkTabs(
    layout: areaLayout,
    workspace: workspace,
    areaId: WebworkAreaIds.documents,
  );

  /// The kit the standalone frame runs on (D4 §2, D12 §3.3): the layout's
  /// editors are drawn with it (`ForgeEditorSurface`), the icon bar, the
  /// keys and command search read its actions (`webworkKitActions`).
  /// Built by the composition root around [areaLayout], its state store
  /// and its file system (`webworkKitApi`), else here on first use with
  /// none; disposed with this state.
  ForgeKitApi get kitApi => _kitApi ??= webworkKitApi(this);
  set kitApi(ForgeKitApi api) {
    final previous = _kitApi;
    if (previous is DefaultKitApi && !identical(previous, api)) {
      previous.dispose();
    }
    _kitApi = api;
  }

  ForgeKitApi? _kitApi;

  /// Where a command run from the kit (a key, command search, the icon
  /// bar) raises its dialogs: a context below this state's scope and a
  /// navigator, set by the shell while it is shown. Null: such a command
  /// does nothing.
  BuildContext? Function()? flowContext;

  /// The category the Categories area filters by (D4 §2.1), or null.
  ///
  /// One value for the Explorer and the Search area alike, because the area
  /// exists to answer one question — "show me what is in `docs`" — and two
  /// filters would let the Explorer and the results disagree about it. A
  /// category with descendants filters to them too (D2 §3.2: `docs` covers
  /// `docs/api`). It lapses where it is read when no open section carries it
  /// any more, as the Search area's own dropdown always did.
  String? get categoryFilter => _categoryFilter;
  String? _categoryFilter;

  void setCategoryFilter(String? category) {
    if (_categoryFilter == category) return;
    _categoryFilter = category;
    notifyListeners();
  }

  /// The filter as it applies to the open documents now: null when nothing
  /// open carries it, so a lapsed filter never hides every row.
  String? get effectiveCategoryFilter {
    final category = _categoryFilter;
    if (category == null) return null;
    for (final entry in search.entries) {
      if (entry.categoriesEffective.any((c) => tomCoversPath(category, c))) {
        return category;
      }
    }
    return null;
  }

  /// Says that the host's registered locations changed — a D3 §6 forget —
  /// so the Explorer's LOCATIONS rows, which read them on every build, are
  /// drawn again at once rather than at the next unrelated change.
  void locationsChanged() {
    notifyListeners();
    if (_gatheringMade) gathering.locationsChanged();
  }

  /// The open document that holds [sectionId], preferring [locator]: what a
  /// row of [locator]'s tree opens. A row may stand for a section held by
  /// another open document, through a cross-document reference.
  String? holderOf(String locator, String sectionId) {
    if (workspace.documents[locator]?.sections.containsKey(sectionId) ??
        false) {
      return locator;
    }
    for (final entry in workspace.documents.entries) {
      if (entry.value.sections.containsKey(sectionId)) return entry.key;
    }
    return null;
  }

  /// The block a content-type editor last reported as selected (D2 §4.1), or
  /// null for a section-level anchor. See [setBlockSelection].
  WebworkBlockSelection? get blockSelection => _blockSelection;
  WebworkBlockSelection? _blockSelection;

  final Set<String> _indexed = {};

  /// The document layer: one [WebworkDocumentState] per open document —
  /// its history, its search subscription, its indexes and the shell's
  /// reactions to it, bound together when its model is bound.
  final Map<String, WebworkDocumentState> _documentStates = {};

  WebworkAppState({
    required this.workspace,
    required this.lifecycle,
    required this.keys,
    this.actions,
    this.annotations,
    this.diagnosticsLog,
    this.formulaBackend,
    this.settingsStorage,
    TomTokenKeeper? tokens,
    this.signIn,
    this.diagnostics = const TomNullDiagnostics(),
    this.cache,
    this.prefetchReferences = true,
    this.clock = CalendarClock.system,
    this.clipboard = const WebworkSystemTextClipboard(),
    WebworkPreferencesController? preferences,
    WebworkDeviceSettingsController? device,
    WebworkContentViewRegistry? registry,
    TomAnnotationEditorRegistry? annotationEditors,
    WebworkSearch? search,
    WebworkTreeBuilder? treeBuilder,
    WebworkSyncController? sync,
    WebworkAiController? ai,
    TomAiTrailController? aiTrail,
    WebworkScriptController? scripts,
    AgentAuditLog? audit,
    this._clipboardPort = const TomFlutterClipboardPort(),
  }) : audit = audit ?? AgentMemoryAuditLog(),
       tokens = tokens ?? signIn,
       registry = registry ?? WebworkContentViewRegistry(),
       annotationEditors = annotationEditors ?? TomAnnotationEditorRegistry(),
       search = search ?? WebworkSearch(),
       treeBuilder = treeBuilder ?? const WebworkTreeBuilder(),
       sync = sync ?? WebworkSyncController.unsynced(),
       ai = ai ?? WebworkAiController(),
       aiTrail = aiTrail ?? TomAiTrailController(),
       scripts = scripts ?? WebworkScriptController(),
       preferences = preferences ?? WebworkPreferencesController(),
       device = device ?? WebworkDeviceSettingsController() {
    _followedDefaults = categoryDefaults;
    workspace.addListener(_onWorkspaceChanged);
    // The tabs follow the workspace from its first change on: they take the
    // documents opened to be shown, and drop the closed ones' tabs.
    tabs
      ..addListener(_onTabsChanged)
      ..describeView = ((tab) => paneViews[tab.viewId]?.title(tab) ?? tab.path)
      ..fileDirty = ((tab) => workspaceHost?.isDirty(tab) ?? false)
      ..historyOf = _historyOf
      ..unsavedNoteOf = unsavedNoteOf;
    TomAuthorization.addListener(_onGradesChanged);
    this.preferences.addListener(_onPreferencesChanged);
    this.sync.addListener(_onSyncChanged);
    annotations?.addListener(_onSyncChanged);
    this.ai.addListener(_onSyncChanged);
    this.scripts.addListener(_onSyncChanged);
    referenced.addListener(notifyListeners);
    this.scripts.resolver = resolver;
    this.scripts.audit = this.audit;
    // D32 §2.1 / §2.2: what a script run's DOM is lent — the open-document
    // list, and the lifecycle's save.
    this.scripts.openDocuments = () => workspace.documents.keys.toList();
    this.scripts.saveDocument = _saveForScript;
    this.ai.addListener(_onAgentToolSettings);
    _onAgentToolSettings();
    // The trail view's notices join the shell's one notice queue, so a copy
    // confirmation replaces the previous one of its kind rather than stacking.
    this.aiTrail.showNotice ??= (context, {required kind, required message}) =>
        tomShowNotice(
          ScaffoldMessenger.maybeOf(context),
          kind: kind,
          message: message,
        );
    richText.addListener(notifyListeners);
    // D28 §8: what applying a local copy on open could not settle is flagged
    // as a sync merge's conflicts are.
    lifecycle
      ..onLocalCopyConflicts = this.sync.recordConflicts
      ..onLocalCopyUnreadable = _reportUnreadableCopy;
    autosave?.failing.addListener(_onAutosaveFailing);
    _syncIndex();
    // D4 §2.10: the badge follows the unread count; an urgent entry opens
    // the panel once if it is closed.
    _notificationFeed = notifications.changes.listen(_onNotification);
    notificationSources.start();
    _problemFeed = problems.changes.listen(
      (_) => problemCount.value = problems.errorsAndWarnings,
    );
    problemSources.start();
    // D4 §2.11: the trail's panel is the bottom panel's AI tab.
    _aiTabLink = WebworkAiTabLink(trail: this.aiTrail, layout: areaLayout);
  }

  WebworkAiTabLink? _aiTabLink;

  // ── Notifications (D4 §2.10) ────────────────────────────────────────────

  /// The `notifications` settings group (D3 §1.2) as the root read it.
  final ValueNotifier<WebworkNotificationSettings> notificationSettings =
      ValueNotifier(WebworkNotificationSettings.defaults);

  /// Keeps the `notifications` group where the root keeps the user settings,
  /// answering whether it landed; null on a root that keeps none.
  Future<bool> Function(WebworkNotificationSettings settings)?
  persistNotificationSettings;

  /// The settings as configuration descriptions with their values (D4 §2.1,
  /// C17): what the Configuration and Account areas show as tiles.
  /// Shows the Configuration area's left panel (D4 §2.1), the middle panel
  /// keeping what it showed.
  void showConfiguration() =>
      areaLayout.showPinned(TomPinnedAreaKind.configuration);

  WebworkConfiguration get configuration =>
      _configuration ??= WebworkConfiguration(this);
  WebworkConfiguration? _configuration;

  /// The session's notification entries; the root binds its history store
  /// (`historyStore`) and reads the history back.
  late final WebworkNotificationCenter notifications =
      WebworkNotificationCenter(
        settings: () => notificationSettings.value,
        clock: () => clock.now(),
      );

  /// The unread count, the Activity tab's badge.
  final ValueNotifier<int> unreadNotifications = ValueNotifier(0);

  /// The Problems model (D4 §2.11): the findings of the loaded set, which
  /// the bottom panel's Problems tab lists.
  final WebworkProblems problems = WebworkProblems();

  /// What keeps [problems] current.
  late final WebworkProblemSources problemSources = WebworkProblemSources(this);

  final Map<String, ValueNotifier<ForgeProblemsFilter>> _problemFilters = {};

  /// Area [areaId]'s Problems filter: each area keeps its own (D4 §2.11).
  ValueNotifier<ForgeProblemsFilter> problemFilterOf(String areaId) =>
      _problemFilters.putIfAbsent(
        areaId,
        () => ValueNotifier(const ForgeProblemsFilter()),
      );

  /// What the Problems tab lists: [problems] as Forge diagnostics.
  // Why no debounce: the mirror writes each owner's findings in one set,
  // once per burst of [problems]' changes, so the list follows at once and
  // no refresh timer outlives the session.
  DefaultDiagnosticManager get problemDiagnosticManager =>
      _problemDiagnosticManager ??= DefaultDiagnosticManager(
        refreshDebounce: Duration.zero,
      );
  DefaultDiagnosticManager? _problemDiagnosticManager;

  /// The mirror of [problems] into [problemDiagnosticManager], each finding
  /// named in its words and grouped under its source's name.
  WebworkProblemDiagnostics get problemDiagnostics =>
      _problemDiagnostics ??= WebworkProblemDiagnostics(
        problemDiagnosticManager.createCollection('webwork'),
        problems,
        describe: (problem) => (
          message: webworkResolveText(problem.message),
          source: webworkProblemSourceLabel(problem.source),
        ),
      );
  WebworkProblemDiagnostics? _problemDiagnostics;

  final Map<String, ForgeProblemsView> _problemsViews = {};

  /// Area [areaId]'s Problems view: Forge's, over [problemDiagnostics], with
  /// the area's filter.
  ForgeProblemsView problemsViewOf(String areaId) => _problemsViews.putIfAbsent(
    areaId,
    () => webworkProblemsView(this, areaId),
  );

  /// Output's channels (D4 §2.11): the session's events and the script runs.
  WebworkOutputChannels get outputChannels =>
      _outputChannels ??= WebworkOutputChannels(this);
  WebworkOutputChannels? _outputChannels;

  /// The Output tab's view, over [outputChannels].
  ForgeOutputView get outputView => _outputView ??= webworkOutputView(this);
  ForgeOutputView? _outputView;

  /// The badge of the Problems tab: errors and warnings.
  final ValueNotifier<int> problemCount = ValueNotifier(0);
  StreamSubscription<void>? _problemFeed;

  /// What raises the app state's own conditions and events.
  late final WebworkNotificationSources notificationSources =
      WebworkNotificationSources(this);

  /// What a reminder's tile does: the [_reminderClock] once started; null
  /// until then.
  WebworkReminderActions? reminderActions;

  /// D8 §11.2: the reminder clock over the loaded stores, once a root has
  /// started it ([startReminderClock]).
  WebworkReminderClock? _reminderClock;

  /// Starts the reminder clock and makes it the reminder actions: what
  /// rings is recorded and raised from now on.
  WebworkReminderClock startReminderClock() {
    final clock = _reminderClock ??= WebworkReminderClock(this);
    reminderActions = clock;
    clock.start();
    return clock;
  }

  /// The system notifications (D4 §2.10, "Outside the window"), once the
  /// composition root bound a platform's notifier; null in a build without
  /// one, where the panel is all there is.
  WebworkSystemNotifications? get systemNotifications => _systemNotifications;
  WebworkSystemNotifications? _systemNotifications;

  /// Binds the platform's [notifier] (a composition root calls it once) and
  /// starts ringing the panel's reminders and appointments through it.
  Future<void> bindSystemNotifier(WebworkSystemNotifier notifier) {
    assert(_systemNotifications == null, 'bound once');
    final system = _systemNotifications = WebworkSystemNotifications(
      this,
      notifier,
    );
    notifyListeners();
    return system.start();
  }

  StreamSubscription<WebworkNotificationChange>? _notificationFeed;
  final Set<String> _revealedUrgent = {};

  void _onNotification(WebworkNotificationChange change) {
    unreadNotifications.value = notifications.unreadCount;
    final entry = change.entry;
    if (change.kind != WebworkNotificationChangeKind.raised) return;
    if (entry.severity != WebworkNotificationSeverity.urgent) return;
    if (!_revealedUrgent.add(entry.dedupeKey)) return;
    if (!areaLayout.isRightShown ||
        areaLayout.overlayPanel != TomAreaPanel.right) {
      revealActivity(notifications: true);
    }
  }

  /// Brings the right panel's Activity tab to front and opens its
  /// [annotations] or [notifications] section (D4 §2.10).
  void revealActivity({bool annotations = false, bool notifications = false}) {
    areaLayout.revealRightTab(webworkActivityTabId);
    var layout = areaLayout.harmonium(
      TomAreaPanel.right,
      webworkActivityHarmonium,
    );
    for (final (wanted, id) in [
      (annotations, WebworkActivitySections.annotations),
      (notifications, WebworkActivitySections.notifications),
    ]) {
      if (wanted && !layout.open.contains(id)) layout = layout.toggled(id);
    }
    areaLayout.setHarmonium(
      TomAreaPanel.right,
      webworkActivityHarmonium,
      layout,
    );
  }

  /// The active section of the area on show (D4 §2.10's Annotations
  /// section), or null when it has none.
  WebworkSectionTarget? get activeSectionTarget {
    if (areaLayout.pinnedShown != null) return null;
    if (areaLayout.activeArea.id != WebworkAreaIds.documents) return null;
    final tab = tabs.activeTab;
    if (tab == null) return null;
    final document = workspace.documents[tab.documentLocator];
    if (document == null || !document.sections.containsKey(tab.sectionId)) {
      return null;
    }
    return tab.target;
  }

  /// The autosave of the local copies of documents with unsaved changes
  /// (D4 §4.3), or null when the root keeps none
  /// (`WebworkLifecycleController.localCopies`). Nothing here saves to a
  /// document's storage: only Save and Save all do.
  late final WebworkAutosave? autosave = switch (lifecycle.localCopies) {
    null => null,
    final copies => WebworkAutosave(
      copies: copies,
      handleOf: workspace.handleFor,
      interval: () => device.autosaveInterval,
      diagnostics: diagnostics,
    ),
  };

  /// What a document's unsaved work is, for its tab and the status line (D4
  /// §4.3): "unsaved — kept on this device" where the autosave keeps it,
  /// "unsaved — not kept on this device" while its writes fail, null where
  /// the app keeps no local copies.
  String? unsavedNoteOf(String locator) {
    final keeping = autosave;
    if (keeping == null) return null;
    return webworkUnsavedNote(kept: !keeping.failing.value.contains(locator));
  }

  void _onAutosaveFailing() {
    tabs.refresh();
    notifyListeners();
  }

  /// Says that [locator]'s local copy could not be read: the stored document
  /// opened without it, and the copy is kept aside until Start fresh (D4
  /// §4.3). Logged with the error's type only (D3 §7.1).
  void _reportUnreadableCopy(String locator, Object error) {
    final notice = TomDiagnosticNotice(
      operation: 'webwork.localCopy.unreadable',
      level: TomDiagnosticLevel.warn,
      fields: {'locator': locator, 'error': error.runtimeType.toString()},
      message: webworkUnreadableCopyMessage(
        webworkDocumentDisplayName(locator),
      ),
    );
    diagnostics.log(notice.event);
    reportNotice(notice);
  }

  /// The D35 §6 audit trail of every agent tool call made in this process.
  ///
  /// Built by the composition root over a device-local stream; the default is
  /// the in-memory log, which a root must not ship with — each root's own
  /// suite asserts it binds the persisted one.
  final AgentAuditLog audit;

  /// Keeps the trail's retention on the `agentTools` setting (D35 §10),
  /// however that setting arrived — hydrated at startup or edited in the panel.
  void _onAgentToolSettings() =>
      audit.applyRetention(ai.agentToolSettings.auditRetention);

  /// The D2 §7 undo history for [locator], or null when it is not open.
  ///
  /// The history is bound to a *model*, and a model lives as long as its
  /// handle. A merge — a lost save race or a D28 sync pull — is applied to the
  /// open document as one entry of this history (D2 §7), so the history
  /// survives it and Undo reverses it in one step. Only re-opening the locator
  /// replaces the model, and [_syncIndex] then binds a fresh history to it.
  WebworkUndoStack? undoFor(String locator) =>
      _documentStates[locator]?.history;

  /// Histories on their way to a new locator, by that locator — see
  /// [relocateDocument].
  final Map<String, WebworkUndoStack> _carried = {};

  /// Moves the open document at [from] to [to] — D4 §4.4's Save as, whose
  /// converted copy "becomes the open document".
  ///
  /// [to] holds the same model, so the document **keeps its history**: the
  /// stack bound to that model moves with it rather than being replaced by an
  /// empty one, and Undo after a Save as reaches what was typed before it.
  /// Its tabs move too ([WebworkWorkspaceController.relocateDocument]). The
  /// services keyed on the locator — search, sync, the D11 store, the indexes
  /// — are released for [from] and bound for [to] by the ordinary mirror
  /// pass, which is what an open and a close already do.
  ///
  /// The source's D1 §9.3 strip notice is not repeated for the new locator:
  /// the person who converted it has just been asked about exactly that.
  void relocateDocument(String from, WebworkOpenDocument to) {
    final state = _documentStates.remove(from);
    if (state != null) {
      state.release();
      _carried[to.locator] = state.history;
    }
    _strippedReported.add(to.locator);
    workspace.relocateDocument(from, to);
  }

  /// Undoes the newest entry of [locator]'s history and reports the result to
  /// the shell.
  ///
  /// The re-dirty is the D2 §8.1 half of D2 §7 — undoing past a save makes the
  /// document unsaved again. The document already knows (every mutation, undo
  /// included, sets `dirty`); this mirrors it into the shell's own set, which
  /// is still maintained by hand.
  Future<void> undo(String locator) => _reverse(locator, (s) => s.undo());

  /// Re-applies the newest undone entry of [locator]'s history.
  Future<void> redo(String locator) => _reverse(locator, (s) => s.redo());

  /// [locator]'s history as a tab's body reaches it from its own undo and
  /// redo keys (D6 §4, `WebworkContentViewContext.history`), or null when the
  /// locator is not open.
  ///
  /// The sink answers through [undo] and [redo] — the calls the icon bar, the
  /// shell's `CallbackShortcuts` and Forge's `forge.edit.undo` make — so a key
  /// pressed inside a body is a third way to ask for the one history, not a
  /// second history. It reads the stack through [undoFor] on every call rather
  /// than holding it, for the reason [_bindModel] gives: re-opening the locator
  /// binds a new stack, and a held one would outlive its model.
  @override
  WebworkHistoryCommandSink? historyFor(String locator) =>
      _documentStates.containsKey(locator)
      ? _DocumentHistorySink(this, locator)
      : null;

  /// The save a script's `document.save()` reaches (D32 §2.2): the
  /// lifecycle's, the D3 path the Save button takes — commit, advance the
  /// handle, mark the document saved, hand concurrent-save conflicts to the
  /// same place a Save's go.
  ///
  /// No dialogs: a script runs without a screen to put one on. A plaintext
  /// save still strips password sections, as every plaintext save does, and
  /// says so in the result's warnings. A storage refusal propagates, and the
  /// host reports it as the run's `saveFailure`.
  Future<WebworkSaveResult?> _saveForScript(String locator) async {
    final open = workspace.handleFor(locator);
    if (open == null) return null;
    final result = await lifecycle.save(
      open,
      extraHistory: sync.pendingHistoryFor(locator),
    );
    sync.historyDelivered(locator);
    autosave?.saved(locator);
    workspace.documentSaved(locator);
    if (result.conflicts.isNotEmpty) {
      sync.recordConflicts(locator, result.conflicts);
    }
    return result;
  }

  Future<void> _reverse(
    String locator,
    Future<void> Function(WebworkUndoStack stack) act,
  ) async {
    final stack = undoFor(locator);
    if (stack == null) return;
    await act(stack);
    // A step back to the saved state makes the document clean without a
    // change event (`WebworkDocument.markAtStoredState`); the dirty
    // indicators read the flag on the next notification.
    if (!_disposed) notifyListeners();
  }

  /// The rendering scope for [document] — registry, resolver and rooting
  /// document in one value (the Webwork strategy, section 3.7).
  ///
  /// The **one** place a `$ref` resolver is built. Both composition roots used
  /// to define an identical `resolverFor` closure of their own, which is one
  /// copy per root of a rule — "resolve against this document, then against
  /// every other open one" — that neither root is the right owner of. The
  /// shell holds the workspace, so the shell answers it.
  ///
  /// A reference resolves **relative to the document that holds it** (format
  /// spec D1 §4.1), through the workspace's open set; a section drawn from
  /// another document re-roots the scope in that one
  /// ([WebworkRenderScope.rootedIn]).
  @override
  WebworkRenderScope renderScopeFor(WebworkDocument document) =>
      WebworkRenderScope.over(
        document,
        registry: registry,
        documents: resolver,
        references: referenced,
        onOpenSection: _openSectionInTab,
        categoryDefaults: categoryDefaults,
        restructureSheet: (section, shift) =>
            runWebworkSheetShift(this, section, shift),
        sheetEngines: sheetEngines,
        pickSheetReference: _pickSheetReference,
        host: this,
      );

  /// D7 §2.3: the section picker over the open documents, restricted to the
  /// sheets a formula in [host] may read, answering the reference relative to
  /// [host]'s document.
  Future<WebworkRef?> _pickSheetReference(
    BuildContext context,
    WebworkSection host,
  ) async {
    final document = host.document;
    final locator = document == null ? null : workspace.locatorOf(document);
    if (locator == null) return null;
    final picked = await showWebworkSectionPicker(
      context,
      app: this,
      fromLocator: locator,
      host: host,
      sheetsOnly: true,
    );
    return picked?.ref;
  }

  /// Opens [section] as a tab in the active pane (D5 §6), in whichever open
  /// document holds it.
  ///
  /// Found by identity and not by id. A collapsed embed may have been reached
  /// through a cross-document reference, so the section's document is not
  /// necessarily the one the rendering is rooted in, and an id alone does not
  /// say which: two open documents can each hold a section with one id, a
  /// copy and its original. A section no open document holds opens nothing.
  void _openSectionInTab(WebworkSection section) {
    for (final entry in workspace.documents.entries) {
      if (identical(entry.value.sections[section.id], section)) {
        tabs.openSection(locator: entry.key, sectionId: section.id);
        return;
      }
    }
  }

  /// The converged D8 §3.3 todo index for [locator], or null when it is not
  /// open. What the Boards panel aggregates over.
  @override
  WebworkItemIndex? itemIndexFor(String locator) =>
      _documentStates[locator]?.items;

  /// The converged D9 §5 workspace event index for [locator], or null when it
  /// is not open.
  WebworkEventIndex? eventIndexFor(String locator) =>
      _documentStates[locator]?.events;

  /// The annotation store serving [locator]'s folder, if one is open.
  ///
  /// The one place the shell resolves a document to its store, so the content
  /// views, the panels and the status line all read the same answer.
  @override
  TomAnnotationStore? annotationsFor(String locator) =>
      annotations?.storeFor(locator);

  /// The section ids every **open** document in [scope]'s folder holds.
  ///
  /// What bounds retiring a GitHub Issues source (D11 §5): that store holds
  /// every annotated section of its repository, and the open documents are
  /// the only evidence of which of those are this folder's. Here and not on
  /// the annotation controller, because the controller holds stores, not
  /// documents. Hidden documents — resolved for a reference, never opened —
  /// do not count: nobody opened them as part of this folder.
  Set<String> sectionIdsOpenIn(TomAnnotationScope scope) => {
    for (final entry in workspace.openDocuments.entries)
      if (webworkAnnotationScopeFor(entry.key) == scope)
        ...entry.value.document.sections.keys,
  };

  /// Reports the block a content-type editor has selected, or clears the
  /// selection with null.
  ///
  /// The shell keeps exactly **one** selection rather than one per open
  /// document, because there is exactly one focused editor: a selection in a
  /// background tab is not a selection the user is annotating against. Callers
  /// therefore do not have to clear a stale entry when a tab loses focus —
  /// the next report overwrites it, and [WebworkBlockSelection.appliesTo]
  /// makes a selection from elsewhere invisible to a panel it does not belong
  /// to.
  @override
  void setBlockSelection(WebworkBlockSelection? selection) {
    // A body's withdrawal is deferred past the frame it was disposed in, and
    // the state may have gone with it.
    if (_disposed || _blockSelection == selection) return;
    _blockSelection = selection;
    notifyListeners();
  }

  // ── D12 §3.3 action focus ──

  /// The Explorer row the user last pointed at, or null once the pointer has
  /// gone back into an editor. Read through `WebworkActionFocus.of`.
  WebworkTreeFocus? get treeFocus => _treeFocus;
  WebworkTreeFocus? _treeFocus;

  /// Reports the Explorer row the user tapped or opened a menu on, or clears
  /// it with null — what the editor pane does on a pointer down.
  void setTreeFocus(WebworkTreeFocus? focus) {
    if (_disposed || _treeFocus == focus) return;
    _treeFocus = focus;
    notifyListeners();
  }

  final Map<(String, String), WebworkBodyFocus> _bodyFocus = {};

  /// What the body of [sectionId] in [locator] last reported about where the
  /// user is in it, or null.
  WebworkBodyFocus? bodyFocusFor(String locator, String sectionId) =>
      _bodyFocus[(locator, sectionId)];

  /// A tab's body reports where the user is in it, or withdraws its report
  /// with null when it goes away.
  ///
  /// Kept per section rather than as one value, unlike [blockSelection]: a
  /// split shows two bodies at once, and the action focus is the *active*
  /// tab's — a report from the other pane must not stand in for it.
  @override
  void reportBodyFocus(WebworkSectionTarget target, WebworkBodyFocus? focus) {
    // A body's withdrawal is deferred past the frame it was disposed in, and
    // the state may have gone with it.
    if (_disposed) return;
    final key = (target.documentLocator, target.sectionId);
    if (focus == null) {
      if (_bodyFocus.remove(key) == null) return;
    } else {
      _bodyFocus[key] = focus;
    }
    notifyListeners();
  }

  // ── WebworkSectionEditorHost ──

  @override
  WebworkDocument? documentAt(String locator) => workspace.documentAt(locator);

  @override
  String? locatorOf(WebworkDocument document) => workspace.locatorOf(document);

  @override
  void clearTreeFocus() => setTreeFocus(null);

  @override
  WebworkBodyContextMenu? contextMenuFor(
    BuildContext context,
    WebworkSectionTarget target,
  ) {
    final drawer = contextMenuHost;
    if (drawer == null) return null;
    // The pointer is in the editor, so the Explorer row no longer stands for
    // the focus; the body's report is the focus the menu opens at.
    return (focus, at, own) {
      setTreeFocus(null);
      reportBodyFocus(target, focus);
      return drawer(
        WebworkContextMenuRequest(
          context: context,
          focus: WebworkActionFocus.at(this, target),
          at: at,
          own: own,
        ),
      );
    };
  }

  @override
  void openSection(WebworkSectionTarget target) => tabs.openSection(
    locator: target.documentLocator,
    sectionId: target.sectionId,
  );

  final Map<String, String> _blockReveals = {};

  /// Asks [sectionId]'s body in [locator] to show [blockId] once it is
  /// drawn (a cell, for a sheet): what a Problems jump does after opening
  /// the section.
  void requestBlockReveal(String locator, String sectionId, String blockId) {
    _blockReveals['$locator#$sectionId'] = blockId;
    notifyListeners();
  }

  @override
  String? takeBlockReveal(WebworkSectionTarget target) =>
      _blockReveals.remove('${target.documentLocator}#${target.sectionId}');

  @override
  void reportScriptProblems(
    WebworkSectionTarget target,
    List<WebworkScriptProblem> diagnostics,
  ) => problemSources.reportScriptDiagnostics(
    target.documentLocator,
    target.sectionId,
    diagnostics,
  );

  @override
  List<WebworkTreeNode> pathTo(WebworkDocument document, String sectionId) =>
      treeBuilder.pathTo(document, sectionId, resolver: resolver);

  @override
  Widget breadcrumbSiblings(
    BuildContext context,
    WebworkSectionTarget target,
    List<WebworkTreeNode> trail,
  ) => WebworkBreadcrumbSiblings(target: target, trail: trail);

  @override
  List<Widget> frameActions(
    BuildContext context,
    WebworkSectionTarget target,
  ) => [
    // The D13 §5 points: hidden where AI can never apply (§4 password
    // sections), disabled where it merely cannot right now (§8).
    WebworkAiActionButton(target: target),
    // D33 §5.1: absent unless this build links a script host and the section
    // is a `script` section.
    WebworkScriptActionButton(target: target),
  ];

  @override
  List<WebworkHostFrameCommand> sharedFrameCommands(
    BuildContext context,
    WebworkSectionTarget target,
  ) {
    final focus = WebworkActionFocus.at(this, target);
    return [
      // Everything but the Structure group, which the icon bar carries.
      for (final action in webworkActionsAt(focus))
        if (action.group != WebworkActionGroup.structure)
          WebworkHostFrameCommand(
            WebworkFrameCommand(
              id: action.id,
              label: webworkSheetActionLabel(action, focus.cell),
              group: action.group.name,
              run: () => action.invoke(context, this, focus),
            ),
            unavailable: action.unavailable(this, focus),
          ),
    ];
  }

  @override
  Future<void> embedSection(
    BuildContext context,
    WebworkSectionTarget target, {
    String? afterBlockId,
  }) async {
    final section = workspace.sectionAt(target);
    if (section == null) return;
    await runWebworkEmbedSection(
      context,
      locator: target.documentLocator,
      section: section,
      afterBlockId: afterBlockId,
    );
  }

  @override
  void runScript(WebworkSectionTarget target) {
    final section = workspace.sectionAt(target);
    if (section == null) return;
    runWebworkScriptSection(
      this,
      locator: target.documentLocator,
      section: section,
    );
  }

  @override
  void showScriptResult(WebworkSectionTarget target) {
    scripts.selectLatestOf(target.documentLocator, target.sectionId);
    if (areaLayout.bottomTabs.any((t) => t.id == webworkScriptsTabId)) {
      areaLayout.selectBottomTab(webworkScriptsTabId);
    }
  }

  @override
  void notice(BuildContext context, String message, {required String kind}) =>
      tomShowNotice(
        ScaffoldMessenger.maybeOf(context),
        kind: kind,
        message: message,
      );

  /// The root's drop target for files dragged in from the operating system
  /// (D2 §2.5); null where the application has none.
  @override
  WebworkFileDropSource? fileDrop;

  /// The roles and guideline choices of the workspace a document's locator
  /// sits in (D8 §4): set by a root that can look (a desktop root, over the
  /// local file system); null offers nothing.
  Future<TomTodoAgentOffers?> Function(String locator)? todoAgentOffers;

  @override
  Future<TomTodoAgentOffers?> todoAgentOffersFor(
    WebworkDocument document,
  ) async {
    final locator = workspace.locatorOf(document);
    final look = todoAgentOffers;
    if (locator == null || look == null) return null;
    return look(locator);
  }

  @override
  TomObjectCeiling objectCeilingFor(WebworkDocument document) {
    final locator = workspace.locatorOf(document);
    return locator == null
        ? const TomObjectCeiling(configured: tomDefaultObjectCeilingBytes)
        : lifecycle.store.objectCeilingFor(locator);
  }

  @override
  WebworkAttachmentActions? get attachmentActions => switch (actions) {
    final WebworkAttachmentActions a => a,
    _ => null,
  };

  @override
  WebworkFilePickActions? get filePick => switch (actions) {
    final WebworkFilePickActions a => a,
    _ => null,
  };

  /// The open documents' file sections as files, for the kit's editors
  /// (07_woneb11): an office file or a PDF opens there and saves back into
  /// its section.
  late final WebworkSectionFileSystem sectionFiles = WebworkSectionFileSystem(
    this,
  );

  /// The passwords of the open KDBX documents' protected office files, for
  /// the office editor's password host (07_woneb17, 07_woneb22): one store
  /// per session, which asks for a document's protected files together once.
  late final WebworkOfficePasswordStore officePasswords =
      WebworkOfficePasswordStore(this);

  @override
  Future<List<WebworkFileEditor>> fileEditorsFor(WebworkSectionTarget target) =>
      kitEditorsFor(
        sectionFiles.uriOfSection(target.documentLocator, target.sectionId),
      );

  /// Mounts [fileSystem] (a Workspace root's tree) in the kit's file system,
  /// so its files open in the kit's editors (an office file in LibreOffice on
  /// its own path); nothing where the kit's file system is not Webwork's
  /// joined one.
  void mountFiles(TomFileSystem fileSystem) {
    final joined = _kitApi?.fileSystem;
    if (joined is WebworkJoinedFileSystem) joined.mount(fileSystem);
  }

  /// The file systems whose files this session opens in the kit's editors:
  /// [sectionFiles] and every file system mounted with [mountFiles]. A host
  /// whose editors run on a kit of their own ([fileEditorsKit]) contributes
  /// them to it (Webforge: a `ForgeFileSystemsExtra` of its module).
  List<TomFileSystem> get editableFileSystems => [
    sectionFiles,
    if (_kitApi?.fileSystem case final WebworkJoinedFileSystem joined)
      ...joined.mounted,
  ];

  /// The kit whose editors open the files of [editableFileSystems], when it
  /// is not the session's own ([kitApi]): in Webforge, Forge's shell, so a
  /// file section opens in Forge's office and PDF editors (07_woneb15; one
  /// office editor type in Webforge). Null: the session's kit.
  ForgeKitApi? fileEditorsKit;

  /// Called after one of [fileEditorsKit]'s editors was asked to open the
  /// file at its URI, so the host shows the editor where the user works
  /// (Webforge: in a Documents pane, [WebworkTabs.showKitEditor], while the
  /// Webwork application is in front).
  void Function(Uri uri)? fileEditorOpened;

  /// The editors the kit's modules offer for the file at [uri], the default
  /// first; empty when no editor takes it or no file system the kit reaches
  /// holds it. The kit is [fileEditorsKit] when a host set one, else the
  /// session's own.
  Future<List<WebworkFileEditor>> kitEditorsFor(Uri uri) async {
    final shared = fileEditorsKit;
    final kit = shared ?? _kitApi;
    if (kit == null) return const [];
    if (forgeFileSystemFor(kit, uri).pathOf(uri) == null) return const [];
    final answer = await kit.editorPicker.choicesFor(ForgeContentItem(uri));
    if (answer.isFallback) return const [];
    // The user's stored default, else the first choice: the module
    // registered first is the default for its kinds (Forge: LibreOfficeKit,
    // PDFium).
    final preferred =
        answer.defaultChoice?.id ?? answer.choices.firstOrNull?.id;
    final ordered = [
      for (final c in answer.choices)
        if (c.id == preferred) c,
      for (final c in answer.choices)
        if (c.id != preferred) c,
    ];
    return [
      for (final c in ordered)
        WebworkFileEditor(
          id: c.id,
          label: c.label,
          isDefault: c.id == preferred,
          open: () {
            c.open(uri);
            if (shared != null) fileEditorOpened?.call(uri);
          },
        ),
    ];
  }

  @override
  void sectionCreated(
    BuildContext context,
    WebworkSection section, {
    required String message,
  }) => showWebworkCreatedSectionNotice(
    context,
    this,
    section: section,
    message: message,
  );

  void _onWorkspaceChanged() {
    final open = workspace.openDocuments.keys.toSet();
    for (final locator in open.difference(_seenOpen)) {
      recentDocuments.record(locator);
    }
    _seenOpen = open;
    _syncIndex();
    _syncTabHolds();
    notifyListeners();
  }

  /// What a tab's undo and redo act on (D2 §7, D36 §6.4): a section's
  /// document's history, a file's through its Workspace host. Also for a
  /// tab an area hosts (`WebworkHostedSection`).
  WebworkTabHistory? historyOfTab(WebworkPaneTab tab) => _historyOf(tab);

  WebworkTabHistory? _historyOf(WebworkPaneTab tab) => switch (tab) {
    WebworkTab() => WebworkTabHistory(
      canUndo: () => undoFor(tab.documentLocator)?.canUndo ?? false,
      canRedo: () => undoFor(tab.documentLocator)?.canRedo ?? false,
      undo: () => unawaited(undo(tab.documentLocator)),
      redo: () => unawaited(redo(tab.documentLocator)),
    ),
    WebworkFileTab() => WebworkTabHistory(
      canUndo: () => workspaceHost?.canUndo(tab) ?? false,
      canRedo: () => workspaceHost?.canRedo(tab) ?? false,
      undo: () {
        final context = flowContext?.call();
        if (context != null) unawaited(workspaceHost?.undo(context, tab));
      },
      redo: () {
        final context = flowContext?.call();
        if (context != null) unawaited(workspaceHost?.redo(context, tab));
      },
    ),
    _ => null,
  };

  /// A tab opened, closed, moved or came to the front: the holds of the
  /// tabs' grades follow, and the shell's surfaces read the new front tab.
  void _onTabsChanged() {
    if (_disposed) return;
    _syncTabHolds();
    notifyListeners();
  }

  /// Runs the same mirror pass a workspace change runs.
  ///
  /// A sync cycle changes what is open in only one way — a sync unit tracked
  /// or released — and a merge it performs reaches every model-bound service
  /// on the document's own change stream (D2 §7, §8.2), so the pass has
  /// nothing to rebind for it. The pass is idempotent, so running it for the
  /// sync, annotation, AI and script controllers alike costs nothing and keeps
  /// one place that decides what is bound.
  void _onSyncChanged() {
    _syncIndex();
    notifyListeners();
  }

  /// Mirrors the open set into the derived services: the search index, the sync
  /// loop and the D11 collaboration registry.
  ///
  /// All three are driven from the same place because all three answer the same
  /// question — *which documents are open right now* — and letting them drift
  /// is how a closed document keeps costing sync requests, or how a folder's
  /// store outlives the last document that needed it.
  void _syncIndex() {
    final open = workspace.documents;
    final opened = <String>[];
    for (final entry in open.entries) {
      if (_indexed.add(entry.key)) {
        final handle = workspace.handleFor(entry.key);
        if (handle != null) sync.track(handle);
        unawaited(annotations?.retain(entry.key) ?? Future.value());
        opened.add(entry.key);
      }
      _bindModel(entry.key, entry.value);
    }
    if (opened.isNotEmpty) _afterOpen(opened);
    // Departed set first, teardown second, rather than a `removeWhere` that
    // tears down as it goes. Releasing a document notifies — `untrack` drops
    // its status and says so — and a listener that runs this pass again would
    // then be mutating `_indexed` while the `removeWhere` was still walking it.
    // Taking the names before touching anything makes the pass re-entrant
    // instead of merely usually-safe.
    final departed = [
      for (final locator in _indexed)
        if (!open.containsKey(locator)) locator,
    ];
    _indexed.removeAll(departed);
    for (final locator in departed) {
      search.removeDocument(locator);
      _documentStates.remove(locator)?.dispose();
      // Its local copy stays: the unsaved work comes back on the next open.
      autosave?.forget(locator);
      sheetEngines.unfollow(locator);
      unawaited(sync.untrack(locator));
      unawaited(annotations?.release(locator) ?? Future.value());
      // D33 §5.4: a run's verdict is device state and is "discarded when the
      // tab closes". Kept here with the rest of the per-document teardown
      // rather than on the tab, because a section may be open in two panes and
      // one of them closing does not end the run.
      scripts.forgetDocument(locator);
    }

    // Last, because the pass above is what decides which indexes exist. It
    // runs on every mirror pass rather than only on an annotation event: the
    // pass already fires for the D11 controller's own notifications, and
    // re-reading buckets already in memory costs nothing, so there is no
    // second "remember to call this" site to get wrong.
    _refreshIndexAnnotations();
  }

  /// D3 §2.4 after an open: an explicitly opened document replaces any hidden
  /// copy of it, and the documents each one refers to directly are prefetched
  /// in the background.
  ///
  /// In a microtask, not inline: this runs inside the pass a workspace change
  /// started, and the prefetch's own notification belongs after it.
  void _afterOpen(List<String> opened) {
    referenced.releaseOpened(opened);
    if (!prefetchReferences) return;
    scheduleMicrotask(() {
      if (_disposed) return;
      for (final locator in opened) {
        final document = workspace.documents[locator];
        if (document == null) continue;
        unawaited(
          referenced.prefetch(
            locator,
            document,
            isOpen: (other) => workspace.handleFor(other) != null,
          ),
        );
      }
    });
  }

  /// Binds the services that are keyed on *model identity* — the undo history,
  /// the search index and the shell's reactions — to [locator]'s current
  /// [document].
  ///
  /// A merge never replaces the model: it is applied to the open document as
  /// one group whose events every subscription here already hears, and the
  /// history keeps everything before it (D2 §7). The identity check remains
  /// for the one case that does replace it — the workspace re-opening a
  /// locator that is already open, which hands over a new handle.
  void _bindModel(String locator, WebworkDocument document) {
    _reportStripped(locator, document);
    final existing = _documentStates[locator];
    if (existing != null && identical(existing.document, document)) return;
    existing?.dispose();
    final carried = _carried.remove(locator);
    if (carried != null && !identical(carried.document, document)) {
      carried.dispose();
    }
    final relocated = carried != null && identical(carried.document, document);
    // A model newly bound — an open, or a document opened over itself — and
    // not one a Save as moved here: the W14 dialog already said the part was
    // not carried.
    if (!relocated) _reportPartLoadErrors(locator, document);
    final state = WebworkDocumentState(
      locator: locator,
      document: document,
      history: relocated
          ? carried
          : WebworkUndoStack(
              document,
              // Forge's history holds the label's words, in the user's
              // language.
              labelText: webworkResolveLabel,
              // An undo that could not be delivered is reported, never thrown:
              // the manager drops an entry whose undo throws, so letting a
              // failed *send* escape would cost the *act* its place in the
              // history. Routed to the same surface the panel's own write
              // failures use — the folder the document is in *now*, which a
              // Save as may have changed since the stack was made.
              onFailure: (notice) {
                final store = annotations?.storeFor(
                  workspace.locatorOf(document) ?? locator,
                );
                if (store == null) return;
                annotations!.reportDeliveryFailure(store.scope, notice);
              },
            ),
    );
    _documentStates[locator] = state;
    // `follow`, not `addDocument`: the D2 §5 index is a **function of the
    // §8.2 stream**, so an edit converges it without any surface remembering
    // to ask. `follow` owns the initial index as well as the subscription,
    // because the two are inseparable — a listener opened after the index
    // would miss every event in between, and one opened before it would have
    // its work overwritten by the index that followed.
    _follow(locator, document);
    sheetEngines.follow(locator, document);
    state
      ..items = _buildItemIndex(locator, document)
      ..events = _buildEventIndex(locator, document);
    _bindShellReactions(locator, document);
    // D4 §4.3: every change but a load keeps the local copy current — a
    // remote change merged into an unsaved document becomes part of the
    // unsaved work.
    if (autosave case final autosave?) {
      state.autosaveFeed = document.changes.listen((event) {
        if (event.origin != WebworkChangeOrigin.load) autosave.changed(locator);
      });
    }
  }

  /// (Re-)opens [locator]'s search subscription against [_followedDefaults].
  void _follow(String locator, WebworkDocument document) {
    final state = _documentStates[locator];
    if (state == null) return;
    unawaited(state.searchFeed?.cancel());
    state.searchFeed = search.follow(
      locator,
      document,
      documentDefaults: _followedDefaults,
    );
  }

  /// A `preferences` change: re-resolve every open document when the default
  /// categories moved, and repaint either way.
  ///
  /// Only the search index holds its defaults; a board and the Boards area
  /// project in `build`, reading [categoryDefaults] each time, so the repaint
  /// is all they need. The index is the one a straightforward implementation
  /// leaves behind, because asking it again returns the old resolution.
  void _onPreferencesChanged() {
    final next = categoryDefaults;
    if (!_sameSet(next, _followedDefaults)) {
      _followedDefaults = next;
      for (final state in _documentStates.values.toList()) {
        _follow(state.locator, state.document);
      }
    }
    notifyListeners();
  }

  static bool _sameSet(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  /// Builds the D9 §5 workspace event index for [locator].
  WebworkEventIndex _buildEventIndex(
    String locator,
    WebworkDocument document,
  ) => WebworkEventIndex.build(
    sections: document.sections.values.toList(),
    annotations: annotationsFor(locator),
  );

  /// Builds the item index (D2 §6a) for [locator] over the document and the
  /// folder's store.
  WebworkItemIndex _buildItemIndex(String locator, WebworkDocument document) =>
      WebworkItemIndex.build(
        sections: document.sections.values.toList(),
        annotations: annotationsFor(locator),
        author: annotations?.author,
      );

  /// Brings every held todo index's **anchored** half up to date.
  ///
  /// Two different situations, and the second is why this is not simply a
  /// refresh. A folder's store arrives *after* its documents open — the
  /// D11 §4.2 form choice is a storage read, and the GitHub backend loads over
  /// the network — so an index built at open time may have been built against
  /// no store at all, or against one a D11 §5 migration has since replaced. A
  /// refresh cannot fix that, because the store is what it reads *from*; only a
  /// rebuild can.
  void _refreshIndexAnnotations() {
    for (final state in _documentStates.values.toList()) {
      final locator = state.locator;
      final store = annotationsFor(locator);
      final todos = state.items;
      if (todos == null) continue;
      final events = state.events;
      final matches =
          identical(todos.annotationStore, store) &&
          (events == null || identical(events.annotationStore, store));
      if (matches) {
        todos.refreshAnnotations();
        events?.refreshAnnotations();
        continue;
      }
      state
        ..items = _buildItemIndex(locator, state.document)
        ..events = _buildEventIndex(locator, state.document);
    }
  }

  /// Puts [document]'s D1 §8.4 conflict records into the shell's conflict
  /// queue, and keeps them there as the document gains and loses them.
  ///
  /// D1 §8.4 makes an unresolved conflict survive a save: the record names the
  /// section and where the losing version was retained, and both stores
  /// rehydrate it on load. Until this existed the records were durable and
  /// *invisible* — a user who hit a conflict, closed the document and reopened
  /// it saw the auto-chosen winner with nothing to say the merge was never
  /// reviewed, which from their seat is the bug that D1 §8.4 set out to close.
  ///
  /// The relay goes through `recordConflicts`, the one documented way into the
  /// queue, rather than a second entry beside it — and it is **additive** for
  /// everything the view can retire. A rich merge conflict leaves the queue
  /// through the D5 §5 view alone, the one exit D28 §8 allows; mirroring that
  /// set here would give the queue a second way to empty and put the two out of
  /// step the first time they disagreed.
  ///
  /// A D1 §8.4 **record** is the one thing that can leave the document without
  /// the view: undoing a resolution re-records it and **redo** retires it again
  /// (D2 §7), and a D32 script or D35 agent can resolve one
  /// through the DOM. So a record the document no longer holds is retired here,
  /// by identity and only for its own section. That is not a second exit that
  /// can disagree with the first — the document's record set is the authority
  /// the relay admits from, so the queue must never hold a record it lacks.
  ///
  /// The subscription is per model rather than per locator because the model is
  /// what emits. A D1 §8.3 merge records and resolves conflicts on the open
  /// document itself, so it reaches the queue through this subscription; only
  /// a re-open, which replaces the model, needs a new one.
  void _bindShellReactions(String locator, WebworkDocument document) {
    final state = _documentStates[locator];
    if (state == null) return;
    unawaited(state.reactions?.cancel());
    state.reactions = document.changes.listen((event) {
      if (event.kind == WebworkChangeKind.conflictsChanged) {
        _relayConflicts(locator, document);
      }
      // The todo index rides this subscription rather than opening its own:
      // one stream, one listener, and no way for the two to disagree about
      // which events a document produced.
      state.items?.applyEvent(event, document);
      state.events?.applyEvent(event, document);
      // Every event, not only the conflict ones. The shell repaints because a
      // document changed, and D2 §8.2 is the only channel that says so — the
      // alternative was six call sites remembering to ask, which is the same
      // second route the index just stopped needing and fails the same silent
      // way when a seventh surface forgets. The tabs' titles and dirty marks
      // follow the same event.
      tabs.refresh();
      notifyListeners();
    });
    _relayConflicts(locator, document);
  }

  void _relayConflicts(String locator, WebworkDocument document) {
    _retireDroppedRecords(locator, document);
    if (!document.hasConflicts) return;
    sync.recordConflicts(locator, document.conflicts);
  }

  /// Retires every flagged D1 §8.4 record whose section the document no longer
  /// lists as unsettled. Records only: a rich conflict is the view's to retire.
  void _retireDroppedRecords(String locator, WebworkDocument document) {
    final flagged = sync.statusFor(locator)?.conflicts;
    if (flagged == null) return;
    for (final record
        in flagged.whereType<TomConflictRecord<WebworkSection>>().toList()) {
      if (document.conflictFor(record.key) == null) {
        sync.resolvedRecord(locator, record);
      }
    }
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _aiTabLink?.dispose();
    _configuration?.dispose();
    problemSources.dispose();
    unawaited(_problemFeed?.cancel());
    problems.dispose();
    problemCount.dispose();
    for (final filter in _problemFilters.values) {
      filter.dispose();
    }
    _problemDiagnostics?.dispose();
    _problemDiagnosticManager?.dispose();
    _outputChannels?.dispose();
    _systemNotifications?.dispose();
    notificationSources.dispose();
    unawaited(_notificationFeed?.cancel());
    notifications.dispose();
    _workspaceHost?.changes.removeListener(notifyListeners);
    layoutPersistence.dispose();
    tabs
      ..removeListener(_onTabsChanged)
      ..dispose();
    final kit = _kitApi;
    if (kit is DefaultKitApi) kit.dispose();
    areaLayout.dispose();
    itemViews.dispose();
    recentDocuments.dispose();
    areaDocuments.dispose();
    if (_badgeMade) dueRemindersBadge.dispose();
    if (_gatheringMade) gathering.dispose();
    _reminderClock?.dispose();
    todoFileStores.dispose();
    todos.dispose();
    reminders.dispose();
    journal.dispose();
    calendarArea.dispose();
    contactsArea.dispose();
    boardsArea.dispose();
    passwordsArea.dispose();
    scriptingArea.dispose();
    // A protected value must not outlive the window that copied it.
    unawaited(protectedClipboard.clearNow());
    referenced.removeListener(notifyListeners);
    referenced.dispose();
    workspace.removeListener(_onWorkspaceChanged);
    TomAuthorization.removeListener(_onGradesChanged);
    preferences.removeListener(_onPreferencesChanged);
    sync.removeListener(_onSyncChanged);
    annotations?.removeListener(_onSyncChanged);
    ai.removeListener(_onSyncChanged);
    ai.removeListener(_onAgentToolSettings);
    scripts.removeListener(_onSyncChanged);
    aiTrail.dispose();
    richText.removeListener(notifyListeners);
    richText.dispose();
    explorer.dispose();
    // The controller's own state only; the **host** belongs to whoever built
    // it (D32 §1.2, and the resident worker isolate it holds).
    scripts.dispose();
    autosave?.failing.removeListener(_onAutosaveFailing);
    autosave?.dispose();
    for (final state in _documentStates.values) {
      state.dispose();
    }
    _documentStates.clear();
    for (final stack in _carried.values) {
      stack.dispose();
    }
    _carried.clear();
    sheetEngines.dispose();
    super.dispose();
  }

  /// The nearest [WebworkAppState], or null when there is none.
  ///
  /// For a surface that is useful *without* the shell and gains something with
  /// it — the D33 §3.7 script editor renders and edits standalone, and offers
  /// its D33 §5.1 keyboard shortcut only where there is a controller to run
  /// against. A body that asserted would be a body the D5 §5 merge view and a
  /// content package's own widget test could not draw at all.
  static WebworkAppState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_WebworkAppScope>()?.state;

  /// Looks up the nearest [WebworkAppState] from the widget tree.
  static WebworkAppState of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_WebworkAppScope>();
    assert(scope != null, 'No WebworkAppScope found in the widget tree.');
    return scope!.state;
  }
}

/// Provides a [WebworkAppState] to the subtree and rebuilds dependents when it
/// (or the workspace it forwards) notifies.
class WebworkAppScope extends StatelessWidget {
  final WebworkAppState state;
  final Widget child;

  const WebworkAppScope({super.key, required this.state, required this.child});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) => _WebworkAppScope(
      state: state,
      // The frames and bodies below reach the application only through this.
      child: WebworkSectionEditorScope(host: state, child: child),
    ),
  );
}

class _WebworkAppScope extends InheritedWidget {
  final WebworkAppState state;

  const _WebworkAppScope({required this.state, required super.child});

  // The [ListenableBuilder] above only rebuilds this widget when [state]
  // actually notified, so a rebuild always means the state changed — even
  // though the (mutable, in-place) [WebworkAppState] instance is identical.
  // Always re-notify dependents.
  @override
  bool updateShouldNotify(_WebworkAppScope oldWidget) => true;
}

/// [WebworkAppState.historyFor]'s answer: one document's D2 §7 stack behind
/// the seam a body's undo and redo keys use.
class _DocumentHistorySink implements WebworkHistoryCommandSink {
  const _DocumentHistorySink(this._app, this._locator);

  final WebworkAppState _app;
  final String _locator;

  @override
  bool get canUndo => _app.undoFor(_locator)?.canUndo ?? false;

  @override
  bool get canRedo => _app.undoFor(_locator)?.canRedo ?? false;

  @override
  Future<void> undo() => _app.undo(_locator);

  @override
  Future<void> redo() => _app.redo(_locator);
}
