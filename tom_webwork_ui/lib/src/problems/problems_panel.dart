/// The bottom panel's Problems tab (D4 §2.11): the findings of the loaded
/// set grouped by document or file and then by source, each group
/// collapsible, filterable by severity and source — each area keeping its own
/// filter — with a jump to what each is about.
///
/// Webwork's own tab. Tom Forge's `tom_forge_problems_view` (0.3.0) now fits
/// it: a source level and filter, collapsible groups, an info filter, the
/// filter held by the caller per area (`ForgeProblemsFilter`), the
/// application's own jump (`onOpen`), a display name for a URI that is no
/// file (`groupName`) and a row's position or none (`positionOf`). The
/// findings here would become `ForgeDiagnostic`s of a
/// `DefaultDiagnosticManager` (category analysis), shown with `onOpen`,
/// `groupName` and a filter per area (the package README). Switching over is
/// a Webwork todo.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../content/attachment.dart' show webworkUiScope;
import '../notifications/notification_sources.dart' show webworkPlaceName;
import '../shell/app_state.dart';
import '../texts/resolve_text.dart' show webworkResolveText;

/// The Problems tab's id in the bottom panel.
const webworkProblemsTabId = 'problems';

/// A group with more findings than this starts collapsed: a burst (a
/// document with 200 broken references after a sync) is one line until it
/// is opened.
const webworkProblemsBurst = 20;

ForgeTextScope _texts() => ForgeTextScope(webworkUiScope());

/// What an area's Problems tab shows: the severities and sources it hides.
@immutable
class WebworkProblemFilter {
  const WebworkProblemFilter({
    this.hiddenSeverities = const {},
    this.hiddenSources = const {},
  });

  final Set<WebworkProblemSeverity> hiddenSeverities;
  final Set<WebworkProblemSource> hiddenSources;

  bool shows(WebworkProblem problem) =>
      !hiddenSeverities.contains(problem.severity) &&
      !hiddenSources.contains(problem.source);

  WebworkProblemFilter toggleSeverity(WebworkProblemSeverity severity) =>
      WebworkProblemFilter(
        hiddenSeverities: hiddenSeverities.contains(severity)
            ? ({...hiddenSeverities}..remove(severity))
            : {...hiddenSeverities, severity},
        hiddenSources: hiddenSources,
      );

  WebworkProblemFilter toggleSource(WebworkProblemSource source) =>
      WebworkProblemFilter(
        hiddenSeverities: hiddenSeverities,
        hiddenSources: hiddenSources.contains(source)
            ? ({...hiddenSources}..remove(source))
            : {...hiddenSources, source},
      );
}

/// The sources a wave-1b1 build offers a chip for: datasets are wave 2.
const webworkProblemChipSources = [
  WebworkProblemSource.documentParts,
  WebworkProblemSource.references,
  WebworkProblemSource.formulas,
  WebworkProblemSource.sync,
  WebworkProblemSource.annotations,
  WebworkProblemSource.scripts,
  WebworkProblemSource.todoFiles,
  WebworkProblemSource.items,
];

/// The label of [source].
String webworkProblemSourceLabel(WebworkProblemSource source) {
  final textScope = _texts();
  return switch (source) {
    WebworkProblemSource.documentParts => textScope.text(
      'problems.documentPartsChip.label',
    ),
    WebworkProblemSource.references => textScope.text(
      'problems.referencesChip.label',
    ),
    WebworkProblemSource.formulas => textScope.text(
      'problems.formulasChip.label',
    ),
    WebworkProblemSource.sync => textScope.text('problems.syncChip.label'),
    WebworkProblemSource.annotations => textScope.text(
      'problems.annotationsChip.label',
    ),
    WebworkProblemSource.scripts => textScope.text(
      'problems.scriptsChip.label',
    ),
    WebworkProblemSource.todoFiles => textScope.text(
      'problems.todoFilesChip.label',
    ),
    WebworkProblemSource.items => textScope.text('problems.itemsChip.label'),
    WebworkProblemSource.datasets => textScope.text(
      'problems.datasetsChip.label',
    ),
  };
}

TomAuthState _sourceGrade(WebworkProblemSource source) {
  final textScope = _texts();
  return switch (source) {
    WebworkProblemSource.documentParts => textScope.auth(
      'problems.documentPartsChip',
    ),
    WebworkProblemSource.references => textScope.auth(
      'problems.referencesChip',
    ),
    WebworkProblemSource.formulas => textScope.auth('problems.formulasChip'),
    WebworkProblemSource.sync => textScope.auth('problems.syncChip'),
    WebworkProblemSource.annotations => textScope.auth(
      'problems.annotationsChip',
    ),
    WebworkProblemSource.scripts => textScope.auth('problems.scriptsChip'),
    WebworkProblemSource.todoFiles => textScope.auth('problems.todoFilesChip'),
    WebworkProblemSource.items => textScope.auth('problems.itemsChip'),
    WebworkProblemSource.datasets => textScope.auth('problems.datasetsChip'),
  };
}

/// Opens what [problem] is about: its section (at its cell or line), or its
/// todo file at its todo. False when that is no longer loaded.
bool webworkJumpToProblem(WebworkAppState app, WebworkProblem problem) {
  final anchor = problem.anchor;
  final locator = anchor.documentLocator;
  if (locator != null) {
    final document = app.workspace.documents[locator];
    if (document == null) return false;
    final sectionId = anchor.sectionId ?? document.rootId;
    if (!document.sections.containsKey(sectionId)) return false;
    if (anchor.cell case final cell?) {
      app.requestBlockReveal(locator, sectionId, cell);
    }
    if (anchor.line case final line?) {
      app.scripts.requestReveal(
        locator,
        sectionId,
        line: line,
        column: anchor.column,
      );
    }
    app.tabs.openSection(locator: locator, sectionId: sectionId);
    return true;
  }
  final path = anchor.todoFile;
  final tab = path == null ? null : app.problemSources.todoFileTab(path);
  if (tab == null) return false;
  final host = app.workspaceHost;
  if (anchor.todoId case final todoId? when host != null) {
    host.openTodo(tab.root, tab.path, todoId);
  } else {
    app.tabs.openFile(root: tab.root, path: tab.path);
  }
  return true;
}

/// The Problems tab of area [areaId].
class WebworkProblemsPanel extends StatefulWidget {
  const WebworkProblemsPanel({super.key, required this.areaId});

  final String areaId;

  static const emptyKey = Key('webwork-problems-empty');
  static Key severityChipKey(WebworkProblemSeverity severity) =>
      ValueKey('webwork-problems-severity-${severity.name}');
  static Key sourceChipKey(WebworkProblemSource source) =>
      ValueKey('webwork-problems-source-${source.name}');
  static Key ownerKey(String owner) =>
      ValueKey('webwork-problems-owner-$owner');
  static Key groupKey(String owner, WebworkProblemSource source) =>
      ValueKey('webwork-problems-group-$owner-${source.name}');
  static Key rowKey(String owner, WebworkProblemSource source, int index) =>
      ValueKey('webwork-problems-row-$owner-${source.name}-$index');

  @override
  State<WebworkProblemsPanel> createState() => _WebworkProblemsPanelState();
}

class _WebworkProblemsPanelState extends State<WebworkProblemsPanel> {
  /// Groups the user opened or closed; the rest follow the burst rule.
  final Map<String, bool> _expanded = {};

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final filter = app.problemFilterOf(widget.areaId);
    return StreamBuilder<void>(
      stream: app.problems.changes,
      builder: (context, _) => ValueListenableBuilder(
        valueListenable: filter,
        builder: (context, shown, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Toolbar(
              problems: app.problems,
              filter: shown,
              onChanged: (next) => filter.value = next,
            ),
            const Divider(height: 1),
            Expanded(child: _list(context, app, shown)),
          ],
        ),
      ),
    );
  }

  Widget _list(
    BuildContext context,
    WebworkAppState app,
    WebworkProblemFilter filter,
  ) {
    final textScope = _texts();
    final rows = <Widget>[];
    for (final owner in app.problems.owners) {
      final groups = {
        for (final MapEntry(key: source, value: list)
            in app.problems.forOwner(owner).entries)
          if (list.where(filter.shows).toList() case final shown
              when shown.isNotEmpty)
            source: shown,
      };
      if (groups.isEmpty) continue;
      final total = groups.values.fold(0, (n, l) => n + l.length);
      final ownerOpen = _expanded['owner:$owner'] ?? true;
      rows.add(
        _GroupHeader(
          key: WebworkProblemsPanel.ownerKey(owner),
          icon: Icons.description_outlined,
          label: webworkPlaceName(owner),
          count: total,
          open: ownerOpen,
          depth: 0,
          onTap: () => setState(() => _expanded['owner:$owner'] = !ownerOpen),
        ),
      );
      if (!ownerOpen) continue;
      for (final MapEntry(key: source, value: list) in groups.entries) {
        final id = 'group:$owner:${source.name}';
        final open = _expanded[id] ?? list.length <= webworkProblemsBurst;
        rows.add(
          _GroupHeader(
            key: WebworkProblemsPanel.groupKey(owner, source),
            icon: Icons.label_outline,
            label: webworkProblemSourceLabel(source),
            count: list.length,
            open: open,
            depth: 1,
            onTap: () => setState(() => _expanded[id] = !open),
          ),
        );
        if (!open) continue;
        for (final (index, problem) in list.indexed) {
          rows.add(
            _ProblemRow(
              key: WebworkProblemsPanel.rowKey(owner, source, index),
              problem: problem,
              onTap: () => webworkJumpToProblem(app, problem),
            ),
          );
        }
      }
    }
    if (rows.isEmpty) {
      return Center(
        key: WebworkProblemsPanel.emptyKey,
        child: Text(textScope.text('problems.emptyText.label')),
      );
    }
    return ListView(children: rows);
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.problems,
    required this.filter,
    required this.onChanged,
  });

  final WebworkProblems problems;
  final WebworkProblemFilter filter;
  final ValueChanged<WebworkProblemFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final textScope = _texts();
    final all = problems.all;
    int count(WebworkProblemSeverity s) =>
        all.where((p) => p.severity == s).length;
    Widget chip(
      Key key,
      String label,
      TomAuthState grade,
      bool selected,
      VoidCallback toggle,
    ) => Padding(
      padding: const EdgeInsets.only(right: 4),
      child: ForgeGraded(
        grade: grade,
        child: FilterChip(
          key: key,
          label: Text(label),
          selected: selected,
          visualDensity: VisualDensity.compact,
          onSelected: (_) {
            // Checked again when it runs, as every element.
            if (!grade.isInteractive) return;
            toggle();
          },
        ),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: Row(
        children: [
          for (final severity in WebworkProblemSeverity.values)
            chip(
              WebworkProblemsPanel.severityChipKey(severity),
              switch (severity) {
                WebworkProblemSeverity.error => textScope.text(
                  'problems.errorsChip.label',
                  params: {'count': count(severity)},
                ),
                WebworkProblemSeverity.warning => textScope.text(
                  'problems.warningsChip.label',
                  params: {'count': count(severity)},
                ),
                WebworkProblemSeverity.info => textScope.text(
                  'problems.infosChip.label',
                  params: {'count': count(severity)},
                ),
              },
              switch (severity) {
                WebworkProblemSeverity.error => textScope.auth(
                  'problems.errorsChip',
                ),
                WebworkProblemSeverity.warning => textScope.auth(
                  'problems.warningsChip',
                ),
                WebworkProblemSeverity.info => textScope.auth(
                  'problems.infosChip',
                ),
              },
              !filter.hiddenSeverities.contains(severity),
              () => onChanged(filter.toggleSeverity(severity)),
            ),
          const SizedBox(width: 8),
          for (final source in webworkProblemChipSources)
            chip(
              WebworkProblemsPanel.sourceChipKey(source),
              webworkProblemSourceLabel(source),
              _sourceGrade(source),
              !filter.hiddenSources.contains(source),
              () => onChanged(filter.toggleSource(source)),
            ),
        ],
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    super.key,
    required this.icon,
    required this.label,
    required this.count,
    required this.open,
    required this.depth,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int count;
  final bool open;
  final int depth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(8 + depth * 16.0, 4, 8, 4),
        child: Row(
          children: [
            Icon(open ? Icons.expand_more : Icons.chevron_right, size: 16),
            const SizedBox(width: 4),
            Icon(icon, size: 16),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge,
              ),
            ),
            const SizedBox(width: 6),
            Text('$count', style: theme.textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

class _ProblemRow extends StatelessWidget {
  const _ProblemRow({super.key, required this.problem, required this.onTap});

  final WebworkProblem problem;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textScope = _texts();
    final (icon, color) = switch (problem.severity) {
      WebworkProblemSeverity.error => (Icons.error, theme.colorScheme.error),
      WebworkProblemSeverity.warning => (
        Icons.warning_amber,
        theme.colorScheme.tertiary,
      ),
      WebworkProblemSeverity.info => (
        Icons.info_outline,
        theme.colorScheme.primary,
      ),
    };
    final anchor = problem.anchor;
    final place = [
      ?problem.headline,
      if (anchor.cell case final cell?)
        textScope.text('problems.cellText.label', params: {'cell': cell}),
      if (anchor.line case final line?)
        textScope.text('problems.lineText.label', params: {'line': line}),
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(48, 3, 8, 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                webworkResolveText(problem.message),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (place.isNotEmpty) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  place,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
