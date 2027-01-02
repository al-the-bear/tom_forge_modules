/// The status line (D4 §2.3, W4): `tom_forge_shared_ui`'s status bar filled
/// with Webwork's fields and background indicators as status items
/// ([webworkStatusItems]), in the colours [webworkStatusBarTheme] gives it.
library;

import 'package:tom_annotations_ui/tom_annotations_ui.dart';
import 'package:tom_ai_trail_ui/tom_ai_trail_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_basics/utilities.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../collaboration/section_annotation_panel.dart';
import '../ai/ai_indicator.dart';
import '../content/attachment.dart' show webworkUiScope;
import '../controller/workspace_controller.dart';
import '../sync/sync_controller.dart';
import '../sync/sync_status_binding.dart';
import 'app_state.dart';
import 'clipboard_clear_chip.dart';
import 'section_editor.dart';
import '../texts/package_scope.dart';

/// The status line's items for [app], left to right (D4 §2.3):
///
/// 1. **Storage state** — the D28 §8 sync indicators: the active document,
///    its storage location when that adds something, the workspace.
/// 2. **Document** — the active document's name and format mode
///    (`dir` / `zip` / `kdbx`).
/// 3. **Key state** — a lock: closed for an encrypted document, open for a
///    plaintext one; its popover says where the key comes from.
/// 4. **Section** — the active section's headline, `type` and short id.
/// 5. **Merge state** — carried by the storage indicator (see below).
/// 6. **Dirty state** — the modified indicator and the last-save time.
/// 7. **View mode** — the active tab's mode, a menu that switches it.
///
/// Every field opens a detail popover when chosen; the view-mode field's is
/// the menu that changes it. After them the background indicators —
/// undelivered annotations (D11 §7.3), AI (D13 §8), the AI trail chip
/// (D13 §12.5), the clipboard countdown (D10 §5) — each rendering nothing
/// while there is nothing to report. The sign-in (D3 §5) is the Account
/// area's.
///
/// The storage-state and merge-state fields of D4 §2.3 are **one** indicator:
/// they report the same fact from the same status, and it becomes choosable
/// when the state is `conflicted`, which is what the merge field was for.
///
/// **No text field is load-bearing on its natural width.** A locator, a
/// headline, a sync label ("Offline — 128 pending changes") are all
/// variable, and the combination is what overflows, never the widest single
/// field; so every text field is a flexible item ([ForgeStatusItem.flex])
/// that ellipsizes, and only the icons keep their width.
List<ForgeStatusItem> webworkStatusItems(WebworkAppState app) =>
    _statusItems(app, indicators: true);

/// The status line's **fields** for [app] (D4 §2.3), without the three
/// background indicators — the workspace's sync rollup, the undelivered
/// annotations and why AI is unavailable: what a host that draws its own
/// status bar shows as the Webwork application's items while Webwork is
/// shown, keeping the indicators as items of its own in every application
/// (D37 D-D37-3). The document's own storage and merge state, the AI trail
/// chip and the clipboard countdown are fields.
List<ForgeStatusItem> webworkStatusFieldItems(WebworkAppState app) =>
    _statusItems(app, indicators: false);

List<ForgeStatusItem> _statusItems(
  WebworkAppState app, {
  required bool indicators,
}) {
  final ws = app.workspace;
  final tab = app.tabs.activeTab;
  final open = tab == null ? null : ws.handleFor(tab.documentLocator);
  final location = tab == null
      ? null
      : _locationWorthShowing(app, tab.documentLocator);
  final widgets = <(int?, Widget)>[
    // 1 + 5. The active document's own state, then its location, then the
    // workspace rollup — a conflicted document that is not the active one
    // still has to be visible from here.
    if (tab != null) (3, WebworkSyncIndicator(locator: tab.documentLocator)),
    // D3 §4: the active document's storage location, when it says something
    // the other two do not.
    if (location != null) (3, WebworkSyncIndicator(location: location)),
    // The rollup only when it can say more than the document's own
    // indicator: with one document open the two are the same words twice.
    if (indicators && (tab == null || ws.documents.length > 1))
      (3, const WebworkSyncIndicator()),
    if (tab == null || open == null)
      (4, const _NoSectionField())
    else ...[
      (3, _DocumentField(open: open)),
      (null, _KeyField(open: open)),
      (4, _SectionField(sectionId: tab.sectionId)),
      (2, _DirtyField(open: open)),
      (2, _ViewModeField(tab: tab)),
    ],
    // D11 §7.3: annotation writes held in the offline journal. Beside the
    // sync indicator rather than inside it: a folder whose annotations are
    // undelivered may hold a document that is perfectly in sync.
    if (indicators)
      if (app.annotations case final annotations?)
        (
          1,
          webworkAnnotationUiScope().runInScope(
            () => TomAnnotationIndicator(controller: annotations),
          ),
        ),
    // D13 §8: why AI is unavailable, the reason itself as the label.
    if (indicators) (3, WebworkAiIndicator(controller: app.ai)),
    // D13 §12.5: the AI trail; absent on a root with no AI transport.
    (
      null,
      webworkInPackageScope(
        'tom_ai_trail_ui',
        () => TomAiTrailChip(controller: app.aiTrail),
      ),
    ),
    // D10 §5 / D3 §6: the pending auto-clear of a copied protected value.
    (1, WebworkClipboardClearChip(clipboard: app.protectedClipboard)),
    // The session's sign-in is the Account area's (D4 §2.1).
  ];
  return [
    for (final (index, (flex, widget)) in widgets.indexed)
      ForgeStatusItem(
        text: const ForgeFixedListenable<String>(''),
        // The bar orders by priority; the list's order is the line's.
        priority: widgets.length - index,
        flex: flex,
        builder: (context, _) => widget,
      ),
  ];
}

/// The status line's fields ([webworkStatusFieldItems]) as one strip, for a
/// host that draws its own status bar and shows them as the Webwork
/// application's item (Tom Forge, D37 D-D37-3). Rebuilt as [app] changes;
/// each text field shrinks by its flex, as on Webwork's own status line.
///
/// Drawn on Webwork's status-bar colours ([webworkStatusBarTheme]) rather
/// than the host bar's: the coloured indicators (sync, the clipboard
/// countdown) are drawn for that surface, and stay readable on it.
class WebworkStatusFields extends StatelessWidget {
  const WebworkStatusFields({super.key, required this.app});

  /// The session the fields read.
  final WebworkAppState app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final theme = Theme.of(context);
      final bar = webworkStatusBarTheme(theme);
      final items = webworkStatusFieldItems(app);
      final foreground = bar.statusBarForeground ?? theme.colorScheme.onSurface;
      return ColoredBox(
        color: bar.statusBarBackground,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: foreground),
          child: IconTheme.merge(
            data: IconThemeData(color: foreground),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: [
                  for (final (index, item) in items.indexed) ...[
                    if (index > 0) const SizedBox(width: 10),
                    if (item.flex case final flex?)
                      Flexible(
                        flex: flex,
                        child: item.builder!(context, foreground),
                      )
                    else
                      item.builder!(context, foreground),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// The shell theme Webwork's frame draws the status line in: the theme's own
/// (or Forge's for its brightness, with the colour scheme's focus ring) with
/// the bar on the surface colours Webwork's coloured indicators (sync,
/// annotations, AI, the clipboard countdown) are drawn for.
ForgeShellTheme webworkStatusBarTheme(ThemeData theme) {
  final base =
      theme.extension<ForgeShellTheme>() ??
      (theme.brightness == Brightness.dark
              ? ForgeShellTheme.dark()
              : ForgeShellTheme.light())
          .copyWith(focusRing: theme.colorScheme.primary);
  return base.copyWith(
    statusBarBackground: theme.colorScheme.surfaceContainerHighest,
    statusBarForeground: theme.colorScheme.onSurface,
  );
}

/// [theme] with [webworkStatusBarTheme] as its shell theme.
ThemeData webworkFrameTheme(ThemeData theme) => theme.copyWith(
  extensions: [
    for (final extension in theme.extensions.values)
      if (extension is! ForgeShellTheme) extension,
    webworkStatusBarTheme(theme),
  ],
);

/// The storage location of [locator] when its indicator adds information:
/// it holds more than one tracked document (else it says what the document
/// indicator says) and the workspace spans another location too (else it
/// says what the workspace indicator says).
String? _locationWorthShowing(WebworkAppState app, String locator) {
  final locations = app.sync.locations;
  if (locations.length < 2) return null;
  final location = webworkSyncLocationOf(locator);
  for (final candidate in locations) {
    if (candidate.location == location) {
      return candidate.locators.length > 1 ? location : null;
    }
  }
  return null;
}

/// The D4 §2.3 format-mode label of [format]: the words W4 and D1 use for the
/// three containers.
String webworkFormatModeLabel(WebworkDocumentFormat format) => switch (format) {
  WebworkDocumentFormat.folderBundle => 'dir',
  WebworkDocumentFormat.zipBundle => 'zip',
  WebworkDocumentFormat.kdbx => 'kdbx',
};

/// The name a document goes by on the status line: the last segment of its
/// locator, without the container suffix.
String webworkDocumentDisplayName(String locator) {
  final trimmed = locator.endsWith('/')
      ? locator.substring(0, locator.length - 1)
      : locator;
  final cut = trimmed.lastIndexOf(RegExp(r'[/\\:#]'));
  final last = cut < 0 ? trimmed : trimmed.substring(cut + 1);
  final suffix = WebworkDocumentFormat.fromLocator(last).extension;
  return last.toLowerCase().endsWith(suffix) && last.length > suffix.length
      ? last.substring(0, last.length - suffix.length)
      : last;
}

/// `…--3f9a12bc`: the short id D4 §2.3 shows, in the shape a part file carries
/// it ([tomShortId]).
String webworkStatusShortId(String sectionId) => '…--${tomShortId(sectionId)}';

/// `HH:MM` in local time.
String webworkStatusClock(DateTime time) {
  final local = time.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}

/// The scope the status line's texts and grades are read under.
ForgeTextScope _texts() => ForgeTextScope(webworkUiScope());

/// What the line says with no active section.
class _NoSectionField extends StatelessWidget {
  const _NoSectionField();

  @override
  Widget build(BuildContext context) {
    final textScope = _texts();
    return _Text(textScope.text('status.noActiveSectionText.label'));
  }
}

class _DocumentField extends StatelessWidget {
  final WebworkOpenDocument open;

  const _DocumentField({required this.open});

  @override
  Widget build(BuildContext context) {
    final textScope = _texts();
    final mode = webworkFormatModeLabel(open.format);
    final name = webworkDocumentDisplayName(open.locator);
    return _PopoverField(
      id: 'webwork-status-document',
      grade: textScope.auth('status.documentButton'),
      tooltip: textScope.text('status.documentButton.label'),
      details: [
        _DetailRow(textScope.text('status.documentButton.label'), name),
        _DetailRow(
          textScope.text('status.document.locatorText.label'),
          open.locator,
        ),
        _DetailRow(
          textScope.text('status.document.formatText.label'),
          switch (open.format) {
            WebworkDocumentFormat.folderBundle => textScope.text(
              'status.document.folderBundleMessage.text',
            ),
            WebworkDocumentFormat.zipBundle => textScope.text(
              'status.document.zipBundleMessage.text',
            ),
            WebworkDocumentFormat.kdbx => textScope.text(
              'status.document.kdbxMessage.text',
            ),
          },
        ),
      ],
      child: _Text(
        textScope.text(
          'status.document.nameText.label',
          params: {'name': name, 'mode': mode},
        ),
      ),
    );
  }
}

class _KeyField extends StatelessWidget {
  final WebworkOpenDocument open;

  const _KeyField({required this.open});

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final textScope = _texts();
    final encrypted = open.format.isEncrypted;
    final override = app.keys.provider.hasOverrideFor(open.locator);
    final state = textScope.text('status.key.stateText.label');
    final source = textScope.text('status.key.sourceText.label');
    return _PopoverField(
      id: 'webwork-status-key',
      grade: textScope.auth('status.keyButton'),
      tooltip: encrypted
          ? textScope.text('status.key.lockedMessage.text')
          : textScope.text('status.key.unlockedMessage.text'),
      details: encrypted
          ? [
              _DetailRow(
                state,
                textScope.text('status.key.encryptedStateMessage.text'),
              ),
              _DetailRow(
                source,
                override
                    ? textScope.text('status.key.perFileKeyMessage.text')
                    : textScope.text('status.key.defaultKeyMessage.text'),
              ),
            ]
          : [
              _DetailRow(
                state,
                textScope.text('status.key.plaintextStateMessage.text'),
              ),
              _DetailRow(
                source,
                textScope.text('status.key.noKeyMessage.text'),
              ),
            ],
      child: Icon(
        encrypted ? Icons.lock_outline : Icons.lock_open_outlined,
        key: Key(
          encrypted ? 'webwork-status-locked' : 'webwork-status-unlocked',
        ),
        size: 14,
        semanticLabel: textScope.text('status.keyButton.label'),
      ),
    );
  }
}

class _SectionField extends StatelessWidget {
  final String sectionId;

  const _SectionField({required this.sectionId});

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final tab = app.tabs.activeTab;
    final section = tab == null ? null : app.workspace.sectionFor(tab);
    final textScope = _texts();
    if (section == null) {
      return _Text(textScope.text('status.sectionUnavailableText.label'));
    }
    final label = textScope.text('status.sectionButton.label');
    return _PopoverField(
      id: 'webwork-status-section',
      grade: textScope.auth('status.sectionButton'),
      tooltip: label,
      details: [
        _DetailRow(label, section.headline),
        _DetailRow(
          textScope.text('status.section.typeText.label'),
          section.type.name,
        ),
        _DetailRow(textScope.text('status.section.idText.label'), section.id),
      ],
      child: _Text(
        textScope.text(
          'status.section.summaryText.label',
          params: {
            'headline': section.headline,
            'type': section.type.name,
            'id': webworkStatusShortId(section.id),
          },
        ),
      ),
    );
  }
}

class _DirtyField extends StatelessWidget {
  final WebworkOpenDocument open;

  const _DirtyField({required this.open});

  @override
  Widget build(BuildContext context) {
    final textScope = _texts();
    final document = open.document;
    final dirty = document.dirty;
    final savedAt = open.savedAt;
    final clock = savedAt == null ? null : webworkStatusClock(savedAt);
    // D4 §4.3: whether the unsaved work is kept on the device.
    final note = dirty
        ? WebworkAppState.of(context).unsavedNoteOf(open.locator)
        : null;
    final label =
        note ??
        switch ((clock, dirty)) {
          (null, true) => textScope.text('status.dirty.updatedText.label'),
          (null, false) => textScope.text('status.dirty.notSavedYetText.label'),
          (final time?, true) => textScope.text(
            'status.dirty.modifiedSavedText.label',
            params: {'time': time},
          ),
          (final time?, false) => textScope.text(
            'status.dirty.savedText.label',
            params: {'time': time},
          ),
        };
    final unsaved = document.unsavedSectionIds.length;
    return _PopoverField(
      id: 'webwork-status-dirty',
      grade: textScope.auth('status.dirtyButton'),
      tooltip: dirty
          ? textScope.text('status.dirty.unsavedMessage.text')
          : textScope.text('status.dirty.noUnsavedMessage.text'),
      details: [
        _DetailRow(
          textScope.text('status.dirtyButton.label'),
          !dirty
              ? textScope.text('status.dirty.noneUnsavedMessage.text')
              : unsaved == 0
              ? textScope.text('status.dirty.settingsUnsavedMessage.text')
              : textScope.texts.count(
                  'status.dirty.sectionsUnsavedMessage',
                  unsaved,
                  params: {'count': unsaved},
                ),
        ),
        _DetailRow(
          textScope.text('status.dirty.lastSaveText.label'),
          savedAt == null
              ? textScope.text('status.dirty.neverSavedMessage.text')
              : savedAt.toLocal().toString().substring(0, 19),
        ),
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            dirty ? Icons.circle : Icons.circle_outlined,
            key: Key(
              dirty ? 'webwork-status-modified' : 'webwork-status-clean',
            ),
            size: 8,
          ),
          const SizedBox(width: 4),
          Flexible(child: _Text(label)),
        ],
      ),
    );
  }
}

/// The D4 §2.3 view-mode field: the active tab's mode, and the menu that
/// changes it — the click W4 asks for ("toggle rendered / source").
class _ViewModeField extends StatelessWidget {
  final WebworkTab tab;

  const _ViewModeField({required this.tab});

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final textScope = _texts();
    final section = app.workspace.sectionFor(tab);
    final layout = webworkLayoutModeFor(MediaQuery.sizeOf(context));
    final current = section == null
        ? tab.viewMode
        : webworkEffectiveViewMode(tab.viewMode, section.type, layout);
    // A password section has no source view (D4 §1.3): the field still says
    // what the tab shows, and has nothing to switch to.
    if (section == null || section.type == WebworkBodyKind.password) {
      return Tooltip(
        message: textScope.text('common.noSourceViewMessage.text'),
        child: KeyedSubtree(
          key: const Key('webwork-status-view-mode'),
          child: _Text(current.label),
        ),
      );
    }
    return ForgeGraded(
      grade: textScope.auth('status.viewModeSelect'),
      child: MenuAnchor(
        menuChildren: [
          for (final mode in webworkViewModesFor(layout))
            MenuItemButton(
              key: Key('webwork-status-view-mode-${mode.name}'),
              leadingIcon: Icon(webworkViewModeIcon(mode), size: 16),
              trailingIcon: mode == current
                  ? const Icon(Icons.check, size: 16)
                  : null,
              onPressed: () => app.tabs.setViewMode(tab, mode),
              child: Text(mode.label),
            ),
        ],
        builder: (context, controller, _) => InkWell(
          key: const Key('webwork-status-view-mode'),
          onTap: () =>
              controller.isOpen ? controller.close() : controller.open(),
          child: Tooltip(
            message: textScope.text('status.viewModeSelect.label'),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: _Text(current.label)),
                const Icon(Icons.arrow_drop_down, size: 14),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One choosable status-line field whose choice opens a detail popover
/// (D4 §2.3: "Choosing a field opens its detail popover"), drawn as its
/// [grade] says.
class _PopoverField extends StatelessWidget {
  /// The field's key; its popover is keyed `<id>-popover`.
  final String id;
  final TomAuthState grade;
  final String tooltip;
  final List<_DetailRow> details;
  final Widget child;

  const _PopoverField({
    required this.id,
    required this.grade,
    required this.tooltip,
    required this.details,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => ForgeGraded(
    grade: grade,
    child: MenuAnchor(
      menuChildren: [
        ConstrainedBox(
          key: Key('$id-popover'),
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: details,
            ),
          ),
        ),
      ],
      builder: (context, controller, _) => InkWell(
        key: Key(id),
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
        child: Tooltip(message: tooltip, child: child),
      ),
    ),
  );
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final textScope = _texts();
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: textScope.text(
                'status.detailRowText.label',
                params: {'label': label},
              ),
              style: theme.labelMedium,
            ),
            TextSpan(text: value, style: theme.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// One status-line text: single line, ellipsized, never wrapping, in the
/// line's text style.
///
/// The line is one line high — its own height, 24 px at least — so a field
/// that wraps makes it two lines tall just as surely as a wide one overflows,
/// and `overflow: ellipsis` alone does not prevent wrapping. Both are pinned
/// here so no call site can forget one of them.
class _Text extends StatelessWidget {
  final String text;

  const _Text(this.text);

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.labelSmall,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.ellipsis,
  );
}
