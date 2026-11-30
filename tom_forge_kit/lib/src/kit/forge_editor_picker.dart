import 'package:flutter/foundation.dart';

import '../actions/forge_action_auth.dart';
import '../actions/forge_element_auth.dart';
import '../components/forge_editor.dart';
import '../components/forge_editor_choice.dart';
import '../components/forge_kit_editor_type.dart';
import '../files/forge_content_item.dart';
import '../module/forge_kit_module.dart';
import '../text/forge_text_scope.dart';

/// Where the default editors are kept: an editor choice id per file
/// extension (`.md` → `md`) and per content type (`text/markdown` → `md`).
///
/// [ForgeKitPreferences] is one (`forge.files.typeDefaults` and
/// `forge.files.contentTypeDefaults`, JSON maps); it notifies when a default
/// changes.
abstract interface class ForgeEditorDefaults implements Listenable {
  /// The default editor ids by file extension, lower case with the dot.
  Map<String, String> get fileTypeDefaultEditors;

  /// Sets the default editor id for a file extension.
  void setFileTypeDefaultEditor(String extension, String editorTypeId);

  /// Clears the default editor id for a file extension.
  void clearFileTypeDefaultEditor(String extension);

  /// The default editor ids by content type, lower case without parameters.
  Map<String, String> get contentTypeDefaultEditors;

  /// Sets the default editor id for a content type.
  void setContentTypeDefaultEditor(String contentType, String editorTypeId);

  /// Clears the default editor id for a content type.
  void clearContentTypeDefaultEditor(String contentType);
}

/// What a default is kept by.
enum ForgeEditorDefaultScope {
  /// By the item's content type (`text/markdown`).
  contentType,

  /// By the item's file extension (`.md`).
  extension,
}

/// The editors one content item can be opened in, as [ForgeEditorPicker]
/// answers them: the choices in the order offered, the default among them,
/// and whether the only choice is the application's fallback.
@immutable
class ForgeEditorChoices {
  const ForgeEditorChoices({
    required this.item,
    required this.choices,
    this.defaultChoice,
    this.defaultScope,
    this.storedDefaultId,
    this.isFallback = false,
    this.grades = const {},
    this.withheld = 0,
  });

  /// The authorization grade of each choice that is not full, by choice id
  /// (the workspace guideline `ui_authorization.md` section 3). An editor of
  /// grade none is not among [choices] at all.
  final Map<String, TomAuthState> grades;

  /// How many editors take the item but are not offered because the user
  /// may not see them (grade none).
  final int withheld;

  /// The grade of [choice]: full unless [grades] says otherwise.
  TomAuthState gradeOf(ForgeKitEditorChoice choice) =>
      grades[choice.id] ?? TomAuthState.full;

  /// Whether the user may open the item in [choice]: its grade is full, or
  /// read (the editor then opens read-only). A disabled choice is listed
  /// inactive.
  bool canOpen(ForgeKitEditorChoice choice) => gradeOf(choice).showsContent;

  /// The choices the user may open the item in.
  List<ForgeKitEditorChoice> get openable => [
    for (final choice in choices)
      if (canOpen(choice)) choice,
  ];

  /// Whether editors take the item but authorization lets the user open it
  /// in none of them: the host refuses the document with a message
  /// (`forgeEditorNotPermittedMessage`).
  bool get isRefused =>
      openable.isEmpty && (withheld > 0 || choices.isNotEmpty);

  /// The item the choices are for.
  final ForgeContentItem item;

  /// Every editor offered, each id once, in the order gathered.
  final List<ForgeKitEditorChoice> choices;

  /// The default among [choices], or null when no default is set or the one
  /// set is not offered.
  final ForgeKitEditorChoice? defaultChoice;

  /// What the default set for the item is kept by; null when none is set.
  final ForgeEditorDefaultScope? defaultScope;

  /// The editor id the default set for the item names (even when it is not
  /// among [choices]); null when none is set.
  final String? storedDefaultId;

  /// Whether no module and no editor type takes the item and [choices] is
  /// the application's fallback alone ([ForgeEditorPicker.fallback]).
  final bool isFallback;

  /// Whether nothing can open the item.
  bool get isEmpty => choices.isEmpty;

  /// Whether [choice] is the default (the checkmark of **Open With**).
  bool isDefault(ForgeKitEditorChoice choice) =>
      defaultChoice != null && defaultChoice!.id == choice.id;

  /// The editor the item opens in without asking: the default, else the
  /// only choice; null when there are several and none is the default.
  ForgeKitEditorChoice? get preferred {
    final defaultChoice = this.defaultChoice;
    if (defaultChoice != null && canOpen(defaultChoice)) return defaultChoice;
    final openable = this.openable;
    return openable.length == 1 ? openable.single : null;
  }
}

/// The editor picker: for a content item (a file, or content of a type),
/// the editors every module and every editor type offers, the default kept
/// per content type and per file extension, opening once in a choice and
/// setting the default — the model behind **Open With**, with no widget,
/// panel, tab or window in it. An application draws it as it decides (the
/// panel shell: an **Open With ▸** submenu with the default's checkmark).
///
/// **Gathering.** [choicesFor] asks every module
/// ([ForgeKitModule.editorChoicesForContent]: by URI and by content type),
/// then takes every editor type that opens the item
/// ([ForgeKitEditorType.opensByDefault], [ForgeKitEditorType.opensContentType])
/// as a choice ([choiceForType]), then the host's own ([moreChoices]); each
/// id once, the first kept. When nothing takes the item, the application's
/// [fallback] is the one choice (Webwork: the attachment view, *Open
/// externally* and *Save as*).
///
/// **Defaults.** Kept in [defaults]: by content type when the item has one
/// and a default is set for it, else by extension. [setDefault] and
/// [clearDefault] write by content type when the item has one, else by
/// extension (or the scope given). The extension keys are the file-type
/// defaults applications kept before (`forge.files.typeDefaults`).
class ForgeEditorPicker {
  ForgeEditorPicker({
    required Iterable<ForgeKitModule> Function() modules,
    required this.defaults,
    List<ForgeKitEditorType> Function()? editorTypes,
    ForgeKitEditorChoice Function(ForgeKitEditorType type)? choiceForType,
    this.fallback,
    ForgeTextScope Function(ForgeKitEditorType type)? typeScope,
    this.onRefused,
  }) : _modules = modules,
       _editorTypes = editorTypes,
       _choiceForType = choiceForType,
       _typeScope = typeScope;

  final ForgeTextScope Function(ForgeKitEditorType type)? _typeScope;

  /// Called with an item the user may not open in any editor that takes
  /// it; the host shows `forgeEditorNotPermittedMessage`. Null: nothing is
  /// shown.
  void Function(ForgeContentItem item)? onRefused;

  /// The scope an editor type is graded under: the scope of the module that
  /// offers it, as the host knows it; the root scope by default.
  @protected
  ForgeTextScope scopeOfType(ForgeKitEditorType type) =>
      _typeScope?.call(type) ?? ForgeTextScope.root;

  /// The scope one of the host's own choices ([moreChoices]) is graded
  /// under; null (the default) for a choice nothing grades.
  @protected
  ForgeTextScope? scopeOfHostChoice(ForgeKitEditorChoice choice) => null;

  final Set<Uri> _readOnly = {};

  /// Whether the item at [uri] was last opened in an editor the user may
  /// only read.
  bool opensReadOnly(Uri uri) => _readOnly.contains(uri);

  /// Tells [editor] whether the user may only read it
  /// ([ForgeEditor.authorizationReadOnly]): the host's editor state calls it
  /// when an editor is shown.
  void applyAuthorization(ForgeEditor editor) {
    editor.authorizationReadOnly.value = opensReadOnly(editor.uri);
  }

  final Iterable<ForgeKitModule> Function() _modules;
  final List<ForgeKitEditorType> Function()? _editorTypes;
  final ForgeKitEditorChoice Function(ForgeKitEditorType type)? _choiceForType;

  /// Where the defaults are kept.
  final ForgeEditorDefaults defaults;

  /// The editor offered when nothing else takes an item, as the application
  /// supplies it; null: such an item has no choice.
  ForgeKitEditorChoice? fallback;

  /// Notifies when a default changes.
  Listenable get defaultsChanged => defaults;

  /// The modules asked for choices.
  @protected
  Iterable<ForgeKitModule> get modules => _modules();

  /// The editor types offered as choices.
  @protected
  List<ForgeKitEditorType> get editorTypes => _editorTypes?.call() ?? const [];

  /// [type] as a choice; null when the host cannot open editors of a type
  /// (then types are not offered).
  @protected
  ForgeKitEditorChoice? choiceForType(ForgeKitEditorType type) =>
      _choiceForType?.call(type);

  /// A module's [choice] as the host offers it (the panel shell: as its own
  /// choice type); the choice itself by default.
  @protected
  ForgeKitEditorChoice adaptChoice(ForgeKitEditorChoice choice) => choice;

  /// Choices of the host's own beyond the modules' and the editor types'
  /// (the panel shell: the editors already open on the file); none by
  /// default.
  @protected
  Future<List<ForgeKitEditorChoice>> moreChoices(ForgeContentItem item) async =>
      const [];

  /// The editors [item] can be opened in, with the default marked.
  Future<ForgeEditorChoices> choicesFor(ForgeContentItem item) async {
    final byId = <String, ForgeKitEditorChoice>{};
    final grades = <String, TomAuthState>{};
    final withheldIds = <String>{};
    // An editor is graded under the scope of the module that offers it
    // (`editors.<name>Editor`): none is not offered, disabled is listed
    // inactive, read opens read-only.
    void add(ForgeKitEditorChoice choice, [ForgeTextScope? scope]) {
      if (byId.containsKey(choice.id) || withheldIds.contains(choice.id)) {
        return;
      }
      final grade =
          scope?.auth(forgeEditorAuthId(choice.id)) ?? TomAuthState.full;
      if (!grade.isVisible) {
        withheldIds.add(choice.id);
        return;
      }
      byId[choice.id] = choice;
      forgeBindChoiceAuth(choice, grade);
      if (grade != TomAuthState.full) grades[choice.id] = grade;
    }

    for (final module in modules.toList(growable: false)) {
      for (final choice in module.editorChoicesForContent(item)) {
        add(adaptChoice(choice), module.textScope);
      }
    }
    for (final type in editorTypes) {
      if (!type.opensByDefault(item.uri) &&
          !type.opensContentType(item.contentType)) {
        continue;
      }
      final choice = choiceForType(type);
      if (choice != null) add(choice, scopeOfType(type));
    }
    for (final choice in await moreChoices(item)) {
      add(choice, scopeOfHostChoice(choice));
    }

    var choices = byId.values.toList(growable: false);
    var isFallback = false;
    final fallbackChoice = fallback;
    // The fallback stands in when nothing takes the item, not when the user
    // may not see what does.
    if (choices.isEmpty && withheldIds.isEmpty && fallbackChoice != null) {
      choices = [fallbackChoice];
      isFallback = true;
    }
    final (storedId, scope) = defaultIdFor(item);
    final defaultChoice = storedId == null
        ? null
        : choices.where((c) => c.id == storedId).firstOrNull;
    return ForgeEditorChoices(
      item: item,
      choices: List.unmodifiable(choices),
      defaultChoice: defaultChoice,
      defaultScope: scope,
      storedDefaultId: storedId,
      isFallback: isFallback,
      grades: Map.unmodifiable(grades),
      withheld: withheldIds.length,
    );
  }

  /// The default editor id set for [item] and what it is kept by: by its
  /// content type when one is set for it, else by its extension; `(null,
  /// null)` when none is.
  (String?, ForgeEditorDefaultScope?) defaultIdFor(ForgeContentItem item) {
    final type = item.contentType;
    if (type != null) {
      final id = defaults.contentTypeDefaultEditors[type];
      if (id != null) return (id, ForgeEditorDefaultScope.contentType);
    }
    final extension = item.extension;
    if (extension.isNotEmpty) {
      final id = defaults.fileTypeDefaultEditors[extension];
      if (id != null) return (id, ForgeEditorDefaultScope.extension);
    }
    return (null, null);
  }

  /// What a default for [item] is kept by when none is named: its content
  /// type when it has one, else its extension; null when it has neither.
  ForgeEditorDefaultScope? scopeFor(ForgeContentItem item) {
    if (item.contentType != null) return ForgeEditorDefaultScope.contentType;
    if (item.extension.isNotEmpty) return ForgeEditorDefaultScope.extension;
    return null;
  }

  /// Opens [item] in [choice] once, leaving the default as it is. With
  /// [grade] (the choice's; by default the one it was gathered with) the user's
  /// authorization is applied: a choice he may not open is refused
  /// ([onRefused]), one he may only read opens read-only
  /// ([opensReadOnly]).
  void openOnce(
    ForgeContentItem item,
    ForgeKitEditorChoice choice, {
    TomAuthState? grade,
  }) => runOpen(
    item,
    grade ?? forgeChoiceAuth(choice),
    () => choice.open(item.uri),
  );

  /// Runs [open] for [item] as an editor of [grade] allows: refused
  /// ([onRefused]) for a grade that shows no content, marked read-only
  /// ([opensReadOnly]) for `read`, and as it is for `full`. Answers whether
  /// it ran. A host that opens editors its own way runs them through this.
  bool runOpen(
    ForgeContentItem item,
    TomAuthState grade,
    void Function() open,
  ) {
    if (!grade.showsContent) {
      onRefused?.call(item);
      return false;
    }
    markReadOnly(item.uri, !grade.isInteractive);
    open();
    return true;
  }

  /// Records whether the item at [uri] opens read-only.
  void markReadOnly(Uri uri, bool readOnly) {
    if (readOnly) {
      _readOnly.add(uri);
    } else {
      _readOnly.remove(uri);
    }
  }

  /// Opens [item] in its default editor, else its only choice, else the
  /// first one; answers the choice it opened in, or null when nothing can
  /// open it.
  Future<ForgeKitEditorChoice?> open(ForgeContentItem item) async {
    final answer = await choicesFor(item);
    final choice = answer.preferred ?? answer.openable.firstOrNull;
    if (choice != null) {
      openOnce(item, choice, grade: answer.gradeOf(choice));
    } else if (answer.isRefused) {
      onRefused?.call(item);
    }
    return choice;
  }

  /// Makes [choice] the default for [item], kept by [scope] (default:
  /// [scopeFor]); answers false when the item has no key of that scope.
  bool setDefault(
    ForgeContentItem item,
    ForgeKitEditorChoice choice, {
    ForgeEditorDefaultScope? scope,
  }) => setDefaultId(item, choice.id, scope: scope);

  /// [setDefault] by editor id.
  bool setDefaultId(
    ForgeContentItem item,
    String editorId, {
    ForgeEditorDefaultScope? scope,
  }) {
    switch (scope ?? scopeFor(item)) {
      case ForgeEditorDefaultScope.contentType:
        final type = item.contentType;
        if (type == null) return false;
        defaults.setContentTypeDefaultEditor(type, editorId);
        return true;
      case ForgeEditorDefaultScope.extension:
        final extension = item.extension;
        if (extension.isEmpty) return false;
        defaults.setFileTypeDefaultEditor(extension, editorId);
        return true;
      case null:
        return false;
    }
  }

  /// Clears the default for [item] kept by [scope] (default: [scopeFor]);
  /// answers false when the item has no key of that scope. A default kept
  /// by the other scope stays (clearing a content type's default leaves its
  /// extension's in force).
  bool clearDefault(ForgeContentItem item, {ForgeEditorDefaultScope? scope}) {
    switch (scope ?? scopeFor(item)) {
      case ForgeEditorDefaultScope.contentType:
        final type = item.contentType;
        if (type == null) return false;
        defaults.clearContentTypeDefaultEditor(type);
        return true;
      case ForgeEditorDefaultScope.extension:
        final extension = item.extension;
        if (extension.isEmpty) return false;
        defaults.clearFileTypeDefaultEditor(extension);
        return true;
      case null:
        return false;
    }
  }
}
