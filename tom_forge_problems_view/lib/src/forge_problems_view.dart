import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

import 'forge_problems_filter.dart';

/// Opens what a diagnostic is about, as the application decides (a section,
/// a cell, a script line, a todo), instead of a file at a text position.
typedef ForgeProblemOpen = void Function(ForgeDiagnostic diagnostic);

/// The name a group of diagnostics is shown under, for its URI (a document
/// locator, not only a file).
typedef ForgeProblemGroupName = String Function(Uri uri);

/// The position a row shows for a diagnostic (`12:4`), or null for none.
typedef ForgeProblemPosition = String? Function(ForgeDiagnostic diagnostic);

/// The name a group is shown under by default: the URI's last path segment.
String forgeProblemsFileName(Uri uri) =>
    uri.pathSegments.isNotEmpty ? uri.pathSegments.last : uri.path;

/// The position a row shows by default: the range's start, one-based.
String? forgeProblemsLineColumn(ForgeDiagnostic diagnostic) =>
    '${diagnostic.range.start.line + 1}:${diagnostic.range.start.column + 1}';

/// Problems panel showing diagnostics grouped by file, then by source.
///
/// Severity icon, message, and source location. Each group (a file, a
/// source under it) folds; one with more than [collapseThreshold] findings
/// starts folded. Clicking a diagnostic opens it: through [onOpen] when the
/// application decides the jump, else the file at the diagnostic position
/// ([openFile]).
///
/// The tool bar filters by severity (all, errors, errors and warnings,
/// info), by source (a chip per source present) and by text. The filter is
/// a [ForgeProblemsFilter] in [filter] when the caller holds it (one per
/// place it shows the view), else the view's own.
///
/// A kit component: it takes the diagnostics of [diagnosticManager] and
/// opens files through [openFile], so any application on the kit shows it
/// ([ForgeProblemsView.forApi]). A group is named by [groupName] (default:
/// the file name), a row's position by [positionOf] (default `line:column`).
///
/// Its words are the entries `views.problemsView.*` of its package, read
/// under [textScope]; the severity filters, the filter field, the search
/// toggles and the Copy entry are elements of their own, graded below the
/// view's grade. The diagnostics' messages are shown as they came.
class ForgeProblemsView extends ForgeView {
  final ForgeDiagnosticManager diagnosticManager;

  /// Opens the file of a diagnostic at its position, when [onOpen] is not
  /// given.
  final ForgeOpenFileAt? openFile;

  /// Opens what a diagnostic is about, as the application decides; wins
  /// over [openFile].
  final ForgeProblemOpen? onOpen;

  /// The filter, when the caller holds it; null: the view keeps its own.
  final ValueNotifier<ForgeProblemsFilter>? filter;

  /// The name a group is shown under, for its URI.
  final ForgeProblemGroupName groupName;

  /// The position a row shows, or null for none.
  final ForgeProblemPosition positionOf;

  /// A group with more findings than this starts folded.
  final int collapseThreshold;

  /// The scope the view's texts are read under: its module's.
  final ForgeTextScope textScope;

  late final _title = ValueNotifier<String>(
    textScope.text('views.problemsView.title'),
  );
  final _titleExtension = ValueNotifier<String?>(null);

  ForgeProblemsView({
    required this.diagnosticManager,
    this.openFile,
    this.onOpen,
    this.filter,
    this.groupName = forgeProblemsFileName,
    this.positionOf = forgeProblemsLineColumn,
    this.collapseThreshold = 20,
    ForgeTextScope? textScope,
  }) : assert(
         openFile != null || onOpen != null,
         'a Problems view opens a diagnostic through openFile or onOpen',
       ),
       textScope = textScope ?? ForgeTextScope() {
    // Keep the title extension in sync with diagnostic count.
    if (diagnosticManager is DefaultDiagnosticManager) {
      final dm = diagnosticManager as DefaultDiagnosticManager;
      dm.allNotifier.addListener(_updateTitleExtension);
      _updateTitleExtension();
    }
  }

  /// The view over [api]: its diagnostics, opening a diagnostic through the
  /// application's [ForgeFileNavigator] ([forgeOpenFileAtOf]).
  factory ForgeProblemsView.forApi(
    ForgeKitApi api, {
    ForgeTextScope? textScope,
  }) => ForgeProblemsView(
    diagnosticManager: api.diagnostics,
    openFile: forgeOpenFileAtOf(api),
    textScope: textScope,
  );

  void _updateTitleExtension() {
    final count = diagnosticManager.all.length;
    _titleExtension.value = count > 0 ? '($count)' : null;
  }

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  IconData get icon => Icons.error_outline;

  @override
  ForgeComponentSizeHints get sizeHints =>
      const ForgeComponentSizeHints(preferredSize: Size(400, 200));

  @override
  Widget buildMain(BuildContext context) {
    return _ProblemsContent(view: this);
  }

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}

class _ProblemsContent extends StatefulWidget {
  final ForgeProblemsView view;

  const _ProblemsContent({required this.view});

  @override
  State<_ProblemsContent> createState() => _ProblemsContentState();
}

/// A file group, then its source groups, each with its findings.
typedef _Group = ({
  Uri uri,
  String name,
  List<({String source, List<ForgeDiagnostic> diagnostics})> sources,
  int count,
});

class _ProblemsContentState extends State<_ProblemsContent> {
  ValueNotifier<ForgeProblemsFilter>? _ownFilter;
  late ValueNotifier<ForgeProblemsFilter> _filter;
  final TextEditingController _searchController = TextEditingController();
  final Set<ForgeDiagnostic> _selected = {};

  /// The groups the user opened or folded: group key -> open. A group not
  /// in here is open unless it has more than the view's collapse threshold.
  final Map<String, bool> _open = {};

  ForgeProblemsView get _view => widget.view;
  ForgeTextScope get _textScope => _view.textScope;

  @override
  void initState() {
    super.initState();
    _bindFilter();
    final dm = _view.diagnosticManager;
    if (dm is DefaultDiagnosticManager) {
      dm.allNotifier.addListener(_onDiagnosticsChanged);
    }
  }

  void _bindFilter() {
    _filter =
        _view.filter ??
        (_ownFilter ??= ValueNotifier(const ForgeProblemsFilter()));
    _filter.addListener(_onFilterChanged);
    _searchController.text = _filter.value.query;
  }

  @override
  void didUpdateWidget(covariant _ProblemsContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.view.filter, _view.filter)) {
      _filter.removeListener(_onFilterChanged);
      _bindFilter();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _filter.removeListener(_onFilterChanged);
    _ownFilter?.dispose();
    final dm = _view.diagnosticManager;
    if (dm is DefaultDiagnosticManager) {
      dm.allNotifier.removeListener(_onDiagnosticsChanged);
    }
    super.dispose();
  }

  void _onDiagnosticsChanged() {
    if (mounted) setState(() {});
  }

  void _onFilterChanged() {
    if (!mounted) return;
    final query = _filter.value.query;
    if (_searchController.text != query) _searchController.text = query;
    setState(() {});
  }

  void _setFilter(ForgeProblemsFilter Function(ForgeProblemsFilter) change) =>
      _filter.value = change(_filter.value);

  /// The analysis diagnostics (tool results, not system messages).
  List<ForgeDiagnostic> get _analysis => _view.diagnosticManager.all
      .where((d) => d.category == DiagnosticCategory.analysis)
      .toList();

  /// The shown diagnostics, grouped by URI and then by source, in the order
  /// they came.
  List<_Group> get _groups {
    final filter = _filter.value;
    final byUri = <Uri, Map<String, List<ForgeDiagnostic>>>{};
    for (final d in _analysis) {
      if (!filter.shows(d, groupName: _view.groupName(d.uri))) continue;
      byUri.putIfAbsent(d.uri, () => {}).putIfAbsent(d.source, () => []).add(d);
    }
    return [
      for (final MapEntry(key: uri, value: sources) in byUri.entries)
        (
          uri: uri,
          name: _view.groupName(uri),
          sources: [
            for (final MapEntry(key: source, value: list) in sources.entries)
              (source: source, diagnostics: list),
          ],
          count: sources.values.fold(0, (n, l) => n + l.length),
        ),
    ];
  }

  static String _fileKey(Uri uri) => 'file:$uri';
  static String _sourceKey(Uri uri, String source) =>
      'source:$uri\u0000$source';

  bool _isOpen(String key, int count) =>
      _open[key] ?? count <= _view.collapseThreshold;

  void _toggle(String key, int count) =>
      setState(() => _open[key] = !_isOpen(key, count));

  @override
  Widget build(BuildContext context) {
    final groups = _groups;
    return Column(
      children: [
        _buildToolBar(context),
        Expanded(
          child: groups.isEmpty
              ? Center(
                  child: Text(
                    _textScope.text('views.problemsView.empty'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.4),
                    ),
                  ),
                )
              : _buildDiagnosticList(context, groups),
        ),
      ],
    );
  }

  /// Combined filter chips + search bar.
  /// Shows them in one row when wide enough, wraps to two rows when narrow.
  /// Nothing overflows at any width: the chips scroll sideways when they do
  /// not fit, and the search toggles give way to the field below
  /// [_searchTogglesMinWidth].
  Widget _buildToolBar(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Below 560 px (the chips with three-digit counts, a usable search
        // field and the toggles), stack vertically.
        final inline = constraints.maxWidth >= 560;
        if (inline) {
          return Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            color: Theme.of(context).colorScheme.surface,
            child: Row(
              children: [
                Flexible(
                  flex: 3,
                  child: _scrollingChips(_buildFilterChips(context)),
                ),
                const SizedBox(width: 8),
                Expanded(flex: 2, child: _buildSearchField(context)),
                const SizedBox(width: 4),
                ..._buildSearchToggles(context),
              ],
            ),
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 26,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              color: Theme.of(context).colorScheme.surface,
              child: _scrollingChips(_buildFilterChips(context)),
            ),
            _buildSearchBar(context, constraints.maxWidth),
          ],
        );
      },
    );
  }

  /// The narrowest search bar that still shows the regex / word / case
  /// toggles beside the field.
  static const double _searchTogglesMinWidth = 200;

  /// [chips] in one line that scrolls sideways when it is wider than the
  /// space it gets.
  Widget _scrollingChips(List<Widget> chips) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(mainAxisSize: MainAxisSize.min, children: chips),
  );

  /// One chip of the tool bar: an element of the view ([grade], narrowed by
  /// the view's), not shown for none and inactive under the not-permitted
  /// tooltip otherwise.
  Widget _chip(
    BuildContext context, {
    Key? key,
    required bool selected,
    required VoidCallback onTap,
    required IconData icon,
    required Color color,
    required String label,
    required TomAuthState grade,
    String? tooltip,
  }) {
    final theme = Theme.of(context);
    final effective = ForgeAuthGrade.narrow(context, grade);
    if (!effective.isVisible) return const SizedBox.shrink();
    final chip = Padding(
      key: key,
      padding: const EdgeInsets.only(right: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: effective.isInteractive ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: selected
                ? theme.colorScheme.primaryContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 3),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: selected
                      ? theme.colorScheme.onPrimaryContainer
                      : theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!effective.isInteractive) {
      return Tooltip(message: forgeNotPermittedTooltip(), child: chip);
    }
    return tooltip == null ? chip : Tooltip(message: tooltip, child: chip);
  }

  /// The four severity filters, then one chip per source present, each
  /// graded as its element.
  List<Widget> _buildFilterChips(BuildContext context) {
    final theme = Theme.of(context);
    final textScope = _textScope;
    final filter = _filter.value;
    final analysis = _analysis;
    int count(ForgeSeverity s) => analysis.where((d) => d.severity == s).length;
    Widget severity(
      ForgeProblemsSeverity mode,
      IconData icon,
      Color color,
      String label,
      TomAuthState grade,
    ) => _chip(
      context,
      key: ValueKey('forge.problems.severity.${mode.name}'),
      selected: filter.severity == mode,
      onTap: () => _setFilter((f) => f.copyWith(severity: mode)),
      icon: icon,
      color: color,
      label: label,
      grade: grade,
    );
    final sources = {
      for (final d in analysis)
        if (d.source.isNotEmpty) d.source,
    }.toList()..sort();
    return [
      severity(
        ForgeProblemsSeverity.all,
        Icons.list,
        theme.colorScheme.onSurface,
        textScope.text(
          'views.problemsView.allFilterChip.label',
          params: {'count': analysis.length},
        ),
        textScope.auth('views.problemsView.allFilterChip'),
      ),
      severity(
        ForgeProblemsSeverity.errors,
        Icons.error,
        theme.colorScheme.error,
        textScope.text(
          'views.problemsView.errorsFilterChip.label',
          params: {'count': count(ForgeSeverity.error)},
        ),
        textScope.auth('views.problemsView.errorsFilterChip'),
      ),
      severity(
        ForgeProblemsSeverity.warnings,
        Icons.warning_amber,
        Colors.orange,
        textScope.text(
          'views.problemsView.warningsFilterChip.label',
          params: {'count': count(ForgeSeverity.warning)},
        ),
        textScope.auth('views.problemsView.warningsFilterChip'),
      ),
      severity(
        ForgeProblemsSeverity.infos,
        Icons.info_outline,
        theme.colorScheme.primary,
        textScope.text(
          'views.problemsView.infosFilterChip.label',
          params: {'count': count(ForgeSeverity.info)},
        ),
        textScope.auth('views.problemsView.infosFilterChip'),
      ),
      if (sources.isNotEmpty)
        Container(
          width: 1,
          height: 14,
          margin: const EdgeInsets.only(left: 2, right: 6),
          color: theme.colorScheme.outlineVariant,
        ),
      for (final source in sources)
        _chip(
          context,
          key: ValueKey('forge.problems.source.$source'),
          selected: !filter.hiddenSources.contains(source),
          onTap: () => _setFilter((f) => f.toggleSource(source)),
          icon: filter.hiddenSources.contains(source)
              ? Icons.check_box_outline_blank
              : Icons.check_box,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
          label: textScope.text(
            'views.problemsView.sourceFilterChip.label',
            params: {
              'source': source,
              'count': analysis.where((d) => d.source == source).length,
            },
          ),
          tooltip: textScope.text(
            'views.problemsView.sourceFilterChip.tooltip',
          ),
          grade: textScope.auth('views.problemsView.sourceFilterChip'),
        ),
    ];
  }

  /// The filter field: hint-only, an element of the view.
  Widget _buildSearchField(BuildContext context) {
    final theme = Theme.of(context);
    final effective = ForgeAuthGrade.narrow(
      context,
      _textScope.auth('views.problemsView.filterSearchField'),
    );
    if (!effective.isVisible) return const SizedBox.shrink();
    final query = _filter.value.query;
    return SizedBox(
      height: 22,
      child: TextField(
        controller: _searchController,
        enabled: effective.isInteractive,
        onChanged: (v) => _setFilter((f) => f.copyWith(query: v)),
        decoration: InputDecoration(
          hintText: _textScope.text(
            'views.problemsView.filterSearchField.hint',
          ),
          hintStyle: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
          ),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 4,
          ),
          border: const OutlineInputBorder(),
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: 6, right: 4),
            child: Icon(
              Icons.search,
              size: 14,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            ),
          ),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 24,
            minHeight: 22,
          ),
          suffixIcon: query.isNotEmpty
              ? GestureDetector(
                  onTap: () => _setFilter((f) => f.copyWith(query: '')),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Icon(
                      Icons.close,
                      size: 14,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                )
              : null,
          suffixIconConstraints: const BoxConstraints(
            minWidth: 22,
            minHeight: 22,
          ),
        ),
        style: theme.textTheme.bodySmall,
      ),
    );
  }

  /// One search toggle: its glyph, its tooltip and its grade.
  Widget _searchToggle(
    BuildContext context,
    String glyph,
    bool active,
    VoidCallback onTap,
    String tooltip,
    TomAuthState grade,
  ) {
    final theme = Theme.of(context);
    final effective = ForgeAuthGrade.narrow(context, grade);
    if (!effective.isVisible) return const SizedBox.shrink();
    return Tooltip(
      message: effective.isInteractive ? tooltip : forgeNotPermittedTooltip(),
      child: GestureDetector(
        onTap: effective.isInteractive ? onTap : null,
        child: Container(
          width: 24,
          height: 22,
          margin: const EdgeInsets.only(left: 2),
          decoration: BoxDecoration(
            color: active
                ? theme.colorScheme.primary.withValues(alpha: 0.2)
                : null,
            borderRadius: BorderRadius.circular(2),
            border: Border.all(
              color: active
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outline,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            glyph,
            style: TextStyle(
              fontSize: 10,
              fontWeight: active ? FontWeight.bold : FontWeight.normal,
              color: active
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ),
      ),
    );
  }

  /// The regex, whole-word and case toggles.
  List<Widget> _buildSearchToggles(BuildContext context) {
    final textScope = _textScope;
    final filter = _filter.value;
    return [
      _searchToggle(
        context,
        '.*',
        filter.regex,
        () => _setFilter((f) => f.copyWith(regex: !f.regex)),
        textScope.text('views.problemsView.useRegexIconButton.tooltip'),
        textScope.auth('views.problemsView.useRegexIconButton'),
      ),
      _searchToggle(
        context,
        'W',
        filter.wholeWord,
        () => _setFilter((f) => f.copyWith(wholeWord: !f.wholeWord)),
        textScope.text('views.problemsView.matchWordIconButton.tooltip'),
        textScope.auth('views.problemsView.matchWordIconButton'),
      ),
      _searchToggle(
        context,
        'Aa',
        filter.caseSensitive,
        () => _setFilter((f) => f.copyWith(caseSensitive: !f.caseSensitive)),
        textScope.text('views.problemsView.matchCaseIconButton.tooltip'),
        textScope.auth('views.problemsView.matchCaseIconButton'),
      ),
    ];
  }

  /// The field and the toggles: the stacked layout's second row.
  Widget _buildSearchBar(BuildContext context, double width) {
    final theme = Theme.of(context);
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      color: theme.colorScheme.surface,
      child: Row(
        children: [
          Expanded(child: _buildSearchField(context)),
          const SizedBox(width: 4),
          if (width >= _searchTogglesMinWidth) ..._buildSearchToggles(context),
        ],
      ),
    );
  }

  Widget _buildDiagnosticList(BuildContext context, List<_Group> groups) {
    // Flatten into a list of display items for virtualized rendering: a
    // file header, its source headers, and the rows of the open groups.
    final items = <Widget Function()>[];
    for (final group in groups) {
      final fileKey = _fileKey(group.uri);
      final fileOpen = _isOpen(fileKey, group.count);
      items.add(
        () => _buildGroupHeader(
          context,
          key: ValueKey('forge.problems.group.${group.uri}'),
          label: group.name,
          count: group.count,
          open: fileOpen,
          indent: 0,
          bold: true,
          onTap: () => _toggle(fileKey, group.count),
        ),
      );
      if (!fileOpen) continue;
      for (final source in group.sources) {
        final count = source.diagnostics.length;
        final key = _sourceKey(group.uri, source.source);
        final open = _isOpen(key, count);
        items.add(
          () => _buildGroupHeader(
            context,
            key: ValueKey('forge.problems.group.${group.uri}.${source.source}'),
            label: source.source.isEmpty
                ? _textScope.text('views.problemsView.noSourceText.label')
                : source.source,
            count: count,
            open: open,
            indent: 12,
            bold: false,
            onTap: () => _toggle(key, count),
          ),
        );
        if (!open) continue;
        for (final diag in source.diagnostics) {
          items.add(() => _buildDiagnostic(context, diag));
        }
      }
    }

    // Show truncation warning for very large diagnostic sets.
    const scalabilityLimit = 10000;
    final truncated = items.length > scalabilityLimit;
    final displayItems = truncated
        ? items.take(scalabilityLimit).toList()
        : items;

    return Column(
      children: [
        if (truncated)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            color: Colors.orange.withValues(alpha: 0.15),
            child: Text(
              _textScope.text(
                'views.problemsView.truncatedText.label',
                params: {'shown': scalabilityLimit, 'total': items.length},
              ),
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 2),
            itemCount: displayItems.length,
            itemBuilder: (context, index) => displayItems[index](),
          ),
        ),
      ],
    );
  }

  /// A group's header: a fold arrow, its name and its count; a tap folds
  /// or opens it.
  Widget _buildGroupHeader(
    BuildContext context, {
    required Key key,
    required String label,
    required int count,
    required bool open,
    required double indent,
    required bool bold,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      key: key,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.only(left: 4 + indent, top: 4, bottom: 2),
        child: Row(
          children: [
            Icon(
              open ? Icons.expand_more : Icons.chevron_right,
              size: 14,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
            const SizedBox(width: 2),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                softWrap: false,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: bold ? FontWeight.bold : null,
                  color: bold
                      ? null
                      : theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('$count', style: theme.textTheme.labelSmall),
            ),
          ],
        ),
      ),
    );
  }

  void _openDiagnostic(ForgeDiagnostic diag) {
    final onOpen = _view.onOpen;
    if (onOpen != null) {
      onOpen(diag);
      return;
    }
    _view.openFile?.call(
      diag.uri,
      line: diag.range.start.line,
      column: diag.range.start.column,
    );
  }

  Widget _buildDiagnostic(BuildContext context, ForgeDiagnostic diag) {
    final theme = Theme.of(context);
    final isSelected = _selected.contains(diag);
    final iconData = switch (diag.severity) {
      ForgeSeverity.error => Icons.error,
      ForgeSeverity.warning => Icons.warning_amber,
      ForgeSeverity.info => Icons.info_outline,
      ForgeSeverity.hint => Icons.lightbulb_outline,
    };
    final iconColor = switch (diag.severity) {
      ForgeSeverity.error => theme.colorScheme.error,
      ForgeSeverity.warning => Colors.orange,
      ForgeSeverity.info => theme.colorScheme.primary,
      ForgeSeverity.hint => Colors.grey,
    };
    final position = _view.positionOf(diag);

    return GestureDetector(
      onSecondaryTapUp: (details) {
        // Right-click context menu.
        if (!_selected.contains(diag)) {
          setState(() {
            _selected
              ..clear()
              ..add(diag);
          });
        }
        _showContextMenu(context, details.globalPosition);
      },
      child: InkWell(
        onTap: () {
          final isCtrl = HardwareKeyboard.instance.logicalKeysPressed.any(
            (k) =>
                k == LogicalKeyboardKey.controlLeft ||
                k == LogicalKeyboardKey.controlRight ||
                k == LogicalKeyboardKey.metaLeft ||
                k == LogicalKeyboardKey.metaRight,
          );
          if (isCtrl) {
            setState(() {
              if (_selected.contains(diag)) {
                _selected.remove(diag);
              } else {
                _selected.add(diag);
              }
            });
          } else {
            setState(() {
              _selected
                ..clear()
                ..add(diag);
            });
            _openDiagnostic(diag);
          }
        },
        child: Container(
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.15)
              : null,
          padding: const EdgeInsets.only(
            left: 34,
            right: 16,
            top: 2,
            bottom: 2,
          ),
          child: Row(
            children: [
              Icon(iconData, size: 14, color: iconColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  diag.message,
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (position != null)
                Text(
                  position,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showContextMenu(BuildContext context, Offset position) {
    // Copy is an element of the view: left out for none, inactive under
    // the not-permitted tooltip below full.
    final copy = ForgeAuthGrade.narrow(
      context,
      _textScope.auth('views.problemsView.copyMenuItem'),
    );
    if (!copy.isVisible) return;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        position & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem(
          value: 'copy',
          enabled: copy.isInteractive,
          child: Text(
            copy.isInteractive
                ? _textScope.text('views.problemsView.copyMenuItem.label')
                : forgeNotPermittedTooltip(),
          ),
        ),
      ],
    ).then((value) {
      if (value == 'copy' && _selected.isNotEmpty) {
        _copySelectedAsJson();
      }
    });
  }

  void _copySelectedAsJson() {
    final items = _selected.map((diag) {
      final line = diag.range.start.line + 1;
      final column = diag.range.start.column + 1;
      final uri = diag.uri;
      return {
        // A file's path; a URI that is no file as it is written.
        'file': uri.scheme.isEmpty || uri.scheme == 'file'
            ? uri.path
            : uri.toString(),
        'line': line,
        'column': column,
        'message': diag.message,
        'issueType': diag.severity.name,
        'source': diag.source,
      };
    }).toList();

    final json = const JsonEncoder.withIndent('  ')
        .convert(items.length == 1 ? items.first : items);
    Clipboard.setData(ClipboardData(text: json));
  }
}
