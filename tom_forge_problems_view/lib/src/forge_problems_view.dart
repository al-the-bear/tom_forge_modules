import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

/// Problems panel showing diagnostics grouped by file.
///
/// Severity icon, message, and source location. Clicking a diagnostic
/// opens the file at the diagnostic position ([openFile]).
///
/// A kit component: it takes the diagnostics of [diagnosticManager] and
/// opens files through [openFile], so any application on the kit shows it
/// ([ForgeProblemsView.forApi]).
///
/// Its words are the entries `views.problemsView.*` of its package, read
/// under [textScope]; the severity filters, the filter field, the search
/// toggles and the Copy entry are elements of their own, graded below the
/// view's grade. The diagnostics' messages are shown as they came.
class ForgeProblemsView extends ForgeView {
  final ForgeDiagnosticManager diagnosticManager;

  /// Opens the file of a diagnostic at its position.
  final ForgeOpenFileAt openFile;

  /// The scope the view's texts are read under: its module's.
  final ForgeTextScope textScope;

  late final _title = ValueNotifier<String>(
    textScope.text('views.problemsView.title'),
  );
  final _titleExtension = ValueNotifier<String?>(null);

  ForgeProblemsView({
    required this.diagnosticManager,
    required this.openFile,
    ForgeTextScope? textScope,
  }) : textScope = textScope ?? ForgeTextScope() {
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
    return _ProblemsContent(
      diagnosticManager: diagnosticManager,
      openFile: openFile,
      textScope: textScope,
    );
  }

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}

/// Filter mode for the problems panel.
enum _SeverityFilter { all, errors, warnings }

class _ProblemsContent extends StatefulWidget {
  final ForgeDiagnosticManager diagnosticManager;
  final ForgeOpenFileAt openFile;
  final ForgeTextScope textScope;

  const _ProblemsContent({
    required this.diagnosticManager,
    required this.openFile,
    required this.textScope,
  });

  @override
  State<_ProblemsContent> createState() => _ProblemsContentState();
}

class _ProblemsContentState extends State<_ProblemsContent> {
  _SeverityFilter _filter = _SeverityFilter.all;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _searchIsRegex = false;
  bool _searchFullWord = false;
  bool _searchCaseSensitive = false;
  final Set<ForgeDiagnostic> _selected = {};

  @override
  void initState() {
    super.initState();
    if (widget.diagnosticManager is DefaultDiagnosticManager) {
      final dm = widget.diagnosticManager as DefaultDiagnosticManager;
      dm.allNotifier.addListener(_onDiagnosticsChanged);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    if (widget.diagnosticManager is DefaultDiagnosticManager) {
      final dm = widget.diagnosticManager as DefaultDiagnosticManager;
      dm.allNotifier.removeListener(_onDiagnosticsChanged);
    }
    super.dispose();
  }

  void _onDiagnosticsChanged() {
    if (mounted) setState(() {});
  }

  List<ForgeDiagnostic> get _filteredDiags {
    // Only show analysis diagnostics (tool results), not system messages.
    var diags = widget.diagnosticManager.all
        .where((d) => d.category == DiagnosticCategory.analysis)
        .toList();
    diags = switch (_filter) {
      _SeverityFilter.all => diags,
      _SeverityFilter.errors =>
        diags.where((d) => d.severity == ForgeSeverity.error).toList(),
      _SeverityFilter.warnings =>
        diags
            .where(
              (d) =>
                  d.severity == ForgeSeverity.error ||
                  d.severity == ForgeSeverity.warning,
            )
            .toList(),
    };
    if (_searchQuery.isEmpty) return diags;
    final RegExp? pattern = _buildSearchPattern();
    if (pattern == null) return diags;
    return diags.where((d) {
      final fileName = d.uri.pathSegments.isNotEmpty
          ? d.uri.pathSegments.last
          : d.uri.path;
      return pattern.hasMatch(d.message) || pattern.hasMatch(fileName);
    }).toList();
  }

  RegExp? _buildSearchPattern() {
    if (_searchQuery.isEmpty) return null;
    try {
      if (_searchIsRegex) {
        return RegExp(_searchQuery, caseSensitive: _searchCaseSensitive);
      }
      var query = RegExp.escape(_searchQuery);
      if (_searchFullWord) {
        query = '\\b$query\\b';
      }
      return RegExp(query, caseSensitive: _searchCaseSensitive);
    } catch (_) {
      return null; // Invalid regex
    }
  }

  @override
  Widget build(BuildContext context) {
    final allDiags = _filteredDiags;

    return Column(
      children: [
        _buildToolBar(context),
        Expanded(
          child: allDiags.isEmpty
              ? Center(
                  child: Text(
                    widget.textScope.text('views.problemsView.empty'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                )
              : _buildDiagnosticList(context, allDiags),
        ),
      ],
    );
  }

  /// Combined filter chips + search bar.
  /// Shows them in one row when wide enough, wraps to two rows when narrow.
  /// Nothing overflows at any width: the chips scroll sideways when they do
  /// not fit, the info count is cut with an ellipsis, and the search toggles
  /// give way to the field below [_searchTogglesMinWidth].
  Widget _buildToolBar(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Below 560 px (three chips with three-digit counts, a usable search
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
            _buildFilterBar(context),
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

  /// The counts the filter chips show.
  ({int all, int errors, int warnings, int infos}) get _counts {
    final all = widget.diagnosticManager.all;
    int count(ForgeSeverity s) => all.where((d) => d.severity == s).length;
    return (
      all: all.length,
      errors: count(ForgeSeverity.error),
      warnings: count(ForgeSeverity.warning),
      infos: count(ForgeSeverity.info),
    );
  }

  /// One filter chip: an element of the view ([grade], narrowed by the
  /// view's), not shown for none and inactive under the not-permitted
  /// tooltip otherwise.
  Widget _chip(
    BuildContext context,
    _SeverityFilter f,
    IconData icon,
    Color color,
    String label,
    TomAuthState grade,
  ) {
    final theme = Theme.of(context);
    final effective = ForgeAuthGrade.narrow(context, grade);
    if (!effective.isVisible) return const SizedBox.shrink();
    final selected = _filter == f;
    final chip = Padding(
      padding: const EdgeInsets.only(right: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: effective.isInteractive
            ? () => setState(() => _filter = f)
            : null,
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
    return effective.isInteractive
        ? chip
        : Tooltip(message: forgeNotPermittedTooltip(), child: chip);
  }

  /// The three severity filters, each graded as its element.
  List<Widget> _buildFilterChips(BuildContext context) {
    final theme = Theme.of(context);
    final textScope = widget.textScope;
    final counts = _counts;
    return [
      _chip(
        context,
        _SeverityFilter.all,
        Icons.list,
        theme.colorScheme.onSurface,
        textScope.text(
          'views.problemsView.allFilterChip.label',
          params: {'count': counts.all},
        ),
        textScope.auth('views.problemsView.allFilterChip'),
      ),
      _chip(
        context,
        _SeverityFilter.errors,
        Icons.error,
        theme.colorScheme.error,
        textScope.text(
          'views.problemsView.errorsFilterChip.label',
          params: {'count': counts.errors},
        ),
        textScope.auth('views.problemsView.errorsFilterChip'),
      ),
      _chip(
        context,
        _SeverityFilter.warnings,
        Icons.warning_amber,
        Colors.orange,
        textScope.text(
          'views.problemsView.warningsFilterChip.label',
          params: {'count': counts.warnings},
        ),
        textScope.auth('views.problemsView.warningsFilterChip'),
      ),
    ];
  }

  /// The chips with the info count after them: the stacked layout's first
  /// row.
  Widget _buildFilterBar(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      color: theme.colorScheme.surface,
      child: Row(
        children: [
          Expanded(child: _scrollingChips(_buildFilterChips(context))),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 64),
            child: Text(
              widget.textScope.text(
                'views.problemsView.infoCountText.label',
                params: {'count': _counts.infos},
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The filter field: hint-only, an element of the view.
  Widget _buildSearchField(BuildContext context) {
    final theme = Theme.of(context);
    final effective = ForgeAuthGrade.narrow(
      context,
      widget.textScope.auth('views.problemsView.filterSearchField'),
    );
    if (!effective.isVisible) return const SizedBox.shrink();
    return SizedBox(
      height: 22,
      child: TextField(
        controller: _searchController,
        enabled: effective.isInteractive,
        onChanged: (v) => setState(() => _searchQuery = v),
        decoration: InputDecoration(
          hintText: widget.textScope.text(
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
          suffixIcon: _searchQuery.isNotEmpty
              ? GestureDetector(
                  onTap: () => setState(() {
                    _searchController.clear();
                    _searchQuery = '';
                  }),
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
  Widget _toggle(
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
    final textScope = widget.textScope;
    return [
      _toggle(
        context,
        '.*',
        _searchIsRegex,
        () => setState(() => _searchIsRegex = !_searchIsRegex),
        textScope.text('views.problemsView.useRegexIconButton.tooltip'),
        textScope.auth('views.problemsView.useRegexIconButton'),
      ),
      _toggle(
        context,
        'W',
        _searchFullWord,
        () => setState(() => _searchFullWord = !_searchFullWord),
        textScope.text('views.problemsView.matchWordIconButton.tooltip'),
        textScope.auth('views.problemsView.matchWordIconButton'),
      ),
      _toggle(
        context,
        'Aa',
        _searchCaseSensitive,
        () => setState(() => _searchCaseSensitive = !_searchCaseSensitive),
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

  Widget _buildDiagnosticList(
    BuildContext context,
    List<ForgeDiagnostic> diags,
  ) {
    // Group by URI.
    final grouped = <Uri, List<ForgeDiagnostic>>{};
    for (final diag in diags) {
      grouped.putIfAbsent(diag.uri, () => []).add(diag);
    }

    // Flatten into a list of display items for virtualized rendering.
    // Each item is either a file header or a diagnostic row.
    final items = <_DiagListItem>[];
    for (final entry in grouped.entries) {
      items.add(_DiagListItem.header(entry.key, entry.value.length));
      for (final diag in entry.value) {
        items.add(_DiagListItem.diagnostic(diag));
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
              widget.textScope.text(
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
            itemExtent: null,
            itemBuilder: (context, index) {
              final item = displayItems[index];
              if (item.isHeader) {
                return _buildFileHeader(context, item.uri!, item.headerCount!);
              }
              return _buildDiagnostic(context, item.diagnostic!);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFileHeader(BuildContext context, Uri uri, int count) {
    final name = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : uri.path;
    return Padding(
      padding: const EdgeInsets.only(left: 8, top: 6, bottom: 2),
      child: Row(
        children: [
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$count',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        ],
      ),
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
            widget.openFile(
              diag.uri,
              line: diag.range.start.line,
              column: diag.range.start.column,
            );
          }
        },
        child: Container(
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.15)
              : null,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Row(
            children: [
              Icon(iconData, size: 14, color: iconColor),
              const SizedBox(width: 6),
              Expanded(
                flex: 3,
                child: Text(
                  diag.message,
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (diag.source.isNotEmpty) ...[
                // The source gives way before the message and the position.
                Flexible(
                  child: Text(
                    diag.source,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                '${diag.range.start.line + 1}:${diag.range.start.column + 1}',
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
      widget.textScope.auth('views.problemsView.copyMenuItem'),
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
                ? widget.textScope.text('views.problemsView.copyMenuItem.label')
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
      return {
        'file': diag.uri.path,
        'line': line,
        'column': column,
        'message': diag.message,
        'issueType': diag.severity.name,
        'source': diag.source,
      };
    }).toList();

    final json = const JsonEncoder.withIndent(
      '  ',
    ).convert(items.length == 1 ? items.first : items);
    Clipboard.setData(ClipboardData(text: json));
  }
}

/// Display item for the virtualized problems list.
/// Either a file header or a diagnostic row.
class _DiagListItem {
  final bool isHeader;
  final Uri? uri;
  final int? headerCount;
  final ForgeDiagnostic? diagnostic;

  _DiagListItem._({
    required this.isHeader,
    this.uri,
    this.headerCount,
    this.diagnostic,
  });

  factory _DiagListItem.header(Uri uri, int count) =>
      _DiagListItem._(isHeader: true, uri: uri, headerCount: count);

  factory _DiagListItem.diagnostic(ForgeDiagnostic diag) =>
      _DiagListItem._(isHeader: false, diagnostic: diag);
}
