/// What a section frame and the bodies inside it ask of the application
/// around them.
///
/// The frame (`WebworkSectionEditor`) and every registered body depend on this
/// interface and on nothing of the shell's own state, so they render in any
/// host: Webwork's shell (`WebworkAppState` implements it), a Forge editor
/// that hosts one section, or a test. A section is named by a
/// [WebworkSectionTarget] — a document locator and a section id — and not by a
/// tab: the D4 pane/tab model is the shell's, and a host without one still
/// shows a section.
///
/// Bodies reach the host through their render scope (`scope.host`), which
/// travels into embedded sections; the frame finds it with [of].
library;

import 'attachment.dart';
import 'package:tom_annotations_ui/tom_annotations_ui.dart';
import '../collaboration/block_selection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tom_basics/utilities.dart' show TomProtectedClipboard;
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_storage/tom_core_storage.dart' show TomObjectCeiling;
import 'package:tom_todo_ui/tom_todo_ui.dart' show TomTodoAgentOffers;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../actions/action_focus.dart';
import '../actions/context_menu_seam.dart';
import '../navigation/tree.dart';
import '../scripting/script_controller.dart';
import '../scripting/script_source_editor.dart';
import 'content_view_registry.dart';
import 'history_commands.dart';
import 'render_scope.dart';
import 'rich_text_commands.dart';

/// One section of one open document.
@immutable
class WebworkSectionTarget {
  const WebworkSectionTarget(this.documentLocator, this.sectionId);

  final String documentLocator;
  final String sectionId;

  @override
  bool operator ==(Object other) =>
      other is WebworkSectionTarget &&
      other.documentLocator == documentLocator &&
      other.sectionId == sectionId;

  @override
  int get hashCode => Object.hash(documentLocator, sectionId);
}

/// A shared command the application offers in a section frame's overflow
/// menu: a [WebworkFrameCommand], and why it does not apply when it does not.
class WebworkHostFrameCommand {
  const WebworkHostFrameCommand(this.command, {this.unavailable});

  final WebworkFrameCommand command;

  /// Why it does not apply here now, or null when it does.
  final String? unavailable;
}

/// The plain-text clipboard a body copies to and pastes from.
abstract interface class WebworkTextClipboard {
  Future<void> setText(String text);
  Future<String?> getText();
}

/// The system clipboard.
class WebworkSystemTextClipboard implements WebworkTextClipboard {
  const WebworkSystemTextClipboard();

  @override
  Future<void> setText(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  @override
  Future<String?> getText() async =>
      (await Clipboard.getData(Clipboard.kTextPlain))?.text;
}

/// The application around a section frame and its body.
abstract interface class WebworkSectionEditorHost implements Listenable {
  /// The host above [context], or null where there is none.
  static WebworkSectionEditorHost? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_WebworkSectionEditorScope>()
      ?.host;

  /// The host above [context].
  static WebworkSectionEditorHost of(BuildContext context) {
    final host = maybeOf(context);
    assert(host != null, 'No WebworkSectionEditorScope above this widget.');
    return host!;
  }

  // ── Documents ──

  /// The open document at [locator], or null.
  WebworkDocument? documentAt(String locator);

  /// The locator [document] is open under, or null.
  String? locatorOf(WebworkDocument document);

  /// What rendering a section of [document] needs (registry, resolver, the
  /// shell's services and this host).
  WebworkRenderScope renderScopeFor(WebworkDocument document);

  /// The one type-dispatch table.
  WebworkContentViewRegistry get registry;

  /// The annotation panel's todo and appointment editors.
  TomAnnotationEditorRegistry get annotationEditors;

  // ── History, annotations, identity ──

  /// Whether the user may only read the document at [locator] (the `read`
  /// grade): the frame and its body then take no edit.
  bool isReadOnly(String? locator);

  /// The document's D2 §7 history, never a concrete stack.
  WebworkHistoryCommandSink? historyFor(String locator);

  /// The folder's annotation store, or null.
  TomAnnotationStore? annotationsFor(String locator);

  /// Who writes (D3 §1.2 identity).
  String get authorId;

  // ── Focus and selection ──

  /// The rich-text body the formatting group commands (D6 §4).
  WebworkRichTextFocus get richText;

  /// Where the user is in a body (D12 §3.3).
  void reportBodyFocus(WebworkSectionTarget target, WebworkBodyFocus? focus);

  /// The pointer went back into an editor: the tree's claim on the action
  /// focus ends.
  void clearTreeFocus();

  /// A block the user selected, the D2 §4.1 annotation anchor.
  void setBlockSelection(WebworkBlockSelection? selection);

  /// How a body asks for its context menu at [target], or null when the
  /// application draws none (the body then draws its own).
  WebworkBodyContextMenu? contextMenuFor(
    BuildContext context,
    WebworkSectionTarget target,
  );

  // ── Navigation, categories, the tree ──

  /// Shows [target] (as a tab, in Webwork's shell).
  void openSection(WebworkSectionTarget target);

  /// Opens the bottom panel's Scripts tab on the newest run of the script
  /// section [target] (D4 §2.11: the section's *Show result*).
  void showScriptResult(WebworkSectionTarget target);

  /// The block a jump asked [target]'s body to show — a cell for a sheet
  /// (D4 §2.11's jump to a formula's cell) — taken once; null when none.
  String? takeBlockReveal(WebworkSectionTarget target);

  /// The analyzer's diagnostics of the script section [target], as its
  /// editor reports each finished analysis: the Problems list's (D4 §2.11).
  void reportScriptProblems(
    WebworkSectionTarget target,
    List<WebworkScriptProblem> diagnostics,
  );

  /// The D2 §3.3 root-context categories.
  Set<String> get categoryDefaults;

  /// The slot path from the document root to [sectionId].
  List<WebworkTreeNode> pathTo(WebworkDocument document, String sectionId);

  // ── The frame's application-drawn parts ──

  /// The last breadcrumb rung's sibling menu (D4 §6.2).
  Widget breadcrumbSiblings(
    BuildContext context,
    WebworkSectionTarget target,
    List<WebworkTreeNode> trail,
  );

  /// The frame bar's application actions — the D13 §5 AI menu, the D33 §5.1
  /// Run button — for [target].
  List<Widget> frameActions(BuildContext context, WebworkSectionTarget target);

  /// The shared commands of the frame's overflow menu at [target], read when
  /// the menu opens.
  List<WebworkHostFrameCommand> sharedFrameCommands(
    BuildContext context,
    WebworkSectionTarget target,
  );

  /// Embeds a section into [target]'s section after [afterBlockId] (D6 §3.2).
  Future<void> embedSection(
    BuildContext context,
    WebworkSectionTarget target, {
    String? afterBlockId,
  });

  // ── Ports for bodies ──

  /// The plain-text clipboard.
  WebworkTextClipboard get clipboard;

  /// The clipboard a secret goes through, cleared after its timeout.
  TomProtectedClipboard get protectedClipboard;

  /// Tells the user [message]; a newer notice of the same [kind] replaces an
  /// older one.
  void notice(BuildContext context, String message, {required String kind});

  /// What the host does with an attachment (D2 §2.5): open it with the
  /// platform's handler, save it where the user chooses; null where it can
  /// do neither, and the attachment view then offers no action.
  WebworkAttachmentActions? get attachmentActions;

  /// What reads a file the user picks (a `.vcf` import, D41 §4); null where
  /// the application has no file dialog, and an import then takes pasted
  /// text.
  WebworkFilePickActions? get filePick;

  /// The editors the application offers for the file section [target] (an
  /// office file, a PDF; D2 §2.5), the default first; empty where none
  /// takes it, and the attachment view offers only *Open externally* and
  /// *Save as*.
  Future<List<WebworkFileEditor>> fileEditorsFor(WebworkSectionTarget target);

  /// What receives files dragged in from the operating system (D2 §2.5);
  /// null where the application has no drop target, and a tab then takes no
  /// drop.
  WebworkFileDropSource? get fileDrop;

  /// The roles and guideline choices a todo of [document] may be given (D8
  /// §4, 05a_woneb9): those of the workspace the document sits in, or null
  /// where it sits in none or the application cannot look (both are then
  /// typed).
  Future<TomTodoAgentOffers?> todoAgentOffersFor(WebworkDocument document);

  /// The per-object ceiling in force for [document]'s own storage backend
  /// (D21 §4.3): what a file stored in the asset store (format spec §7.13)
  /// may weigh.
  TomObjectCeiling objectCeilingFor(WebworkDocument document);

  /// Says that [section] was created or written into by an action, with a way
  /// to open it (D4 §6.1).
  void sectionCreated(
    BuildContext context,
    WebworkSection section, {
    required String message,
  });

  /// Today and the reader's frame (D9 §3.2).
  CalendarClock get clock;

  /// The converged todo index of the document at [locator] (D8 §3.3).
  WebworkItemIndex? itemIndexFor(String locator);

  /// Script runs (D32/D33): their state, output and reveals.
  WebworkScriptController get scripts;

  /// Runs the script section [target] as one history entry (D33 §5.6).
  void runScript(WebworkSectionTarget target);

  /// The analyzer-backed script editor a root supplies, or null.
  WebworkScriptSourceEditor? get scriptSourceEditor;
}

/// Provides [host] to the frames and bodies below.
class WebworkSectionEditorScope extends StatelessWidget {
  const WebworkSectionEditorScope({
    super.key,
    required this.host,
    required this.child,
  });

  final WebworkSectionEditorHost host;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: host,
    builder: (context, _) =>
        _WebworkSectionEditorScope(host: host, child: child),
  );
}

class _WebworkSectionEditorScope extends InheritedWidget {
  const _WebworkSectionEditorScope({required this.host, required super.child});

  final WebworkSectionEditorHost host;

  // The host notified whenever this rebuilt.
  @override
  bool updateShouldNotify(_WebworkSectionEditorScope oldWidget) => true;
}
