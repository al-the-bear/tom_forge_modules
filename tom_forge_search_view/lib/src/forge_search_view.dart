import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

/// Search view with query input, toggle options, and results grouped by file.
///
/// Uses streaming search for progressive results: files appear as they are
/// found rather than waiting for the entire search to complete. Clicking a
/// match opens the file at the match location ([openFile]).
///
/// A kit component: it searches with [searchManager], opens files through
/// [openFile] and records its query in [searchState] when given, so any
/// application on the kit shows it ([ForgeSearchView.forApi]).
class ForgeSearchView extends ForgeView {
  final ForgeSearchManager searchManager;

  /// Opens the file of a match at its position.
  final ForgeOpenFileAt openFile;

  /// Where the query is recorded (the application's state), or null.
  final ForgeSearchQueryState? searchState;

  /// Workspace root path for displaying relative file paths.
  final String? workspaceRoot;

  /// The scope the view's texts are read under: its module's.
  final ForgeTextScope textScope;

  late final _title = ValueNotifier<String>(
    textScope.text('views.searchView.title'),
  );
  final _titleExtension = ValueNotifier<String?>(null);

  ForgeSearchView({
    required this.searchManager,
    required this.openFile,
    this.searchState,
    this.workspaceRoot,
    ForgeTextScope? textScope,
  }) : textScope = textScope ?? ForgeTextScope();

  /// The view over [api]: its search manager, opening a match through the
  /// application's [ForgeFileNavigator] ([forgeOpenFileAtOf]), recording the
  /// query in its state when that is a [ForgeSearchQueryState], with paths
  /// relative to [workspaceRoot] (default: the state's [ForgeWorkspaceRoot]).
  factory ForgeSearchView.forApi(
    ForgeKitApi api, {
    String? workspaceRoot,
    ForgeTextScope? textScope,
  }) {
    final state = api.state;
    return ForgeSearchView(
      textScope: textScope,
      searchManager: api.search,
      openFile: forgeOpenFileAtOf(api),
      searchState: switch (state) {
        final ForgeSearchQueryState queryState => queryState,
        _ => null,
      },
      workspaceRoot:
          workspaceRoot ??
          switch (state) {
            final ForgeWorkspaceRoot root => root.workspaceRootPath,
            _ => null,
          },
    );
  }

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  IconData get icon => Icons.search;

  @override
  ForgeComponentSizeHints get sizeHints =>
      const ForgeComponentSizeHints(preferredSize: Size(400, 300));

  @override
  Widget buildMain(BuildContext context) {
    return _SearchContent(
      searchManager: searchManager,
      openFile: openFile,
      searchState: searchState,
      workspaceRoot: workspaceRoot,
      textScope: textScope,
    );
  }

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}

class _SearchContent extends StatefulWidget {
  final ForgeSearchManager searchManager;
  final ForgeOpenFileAt openFile;
  final ForgeSearchQueryState? searchState;
  final String? workspaceRoot;
  final ForgeTextScope textScope;

  const _SearchContent({
    required this.searchManager,
    required this.openFile,
    required this.textScope,
    this.searchState,
    this.workspaceRoot,
  });

  @override
  State<_SearchContent> createState() => _SearchContentState();
}

class _SearchContentState extends State<_SearchContent> {
  static const _caseToggleKey = ValueKey<String>('forge.search.toggle.case');
  static const _wordToggleKey = ValueKey<String>('forge.search.toggle.word');
  static const _regexToggleKey = ValueKey<String>('forge.search.toggle.regex');
  static const _stopSearchKey = ValueKey<String>('forge.search.stop');

  final _queryController = TextEditingController();
  bool _isCaseSensitive = false;
  bool _isWordMatch = false;
  bool _isRegExp = false;
  List<ForgeSearchResult> _results = [];
  bool _isSearching = false;
  Timer? _debounceTimer;
  int _totalMatchCount = 0;
  String? _searchError;
  StreamSubscription<ForgeSearchResult>? _searchSubscription;

  @override
  void initState() {
    super.initState();
    _queryController.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    _cancelSearch();
    _debounceTimer?.cancel();
    _queryController.removeListener(_onQueryChanged);
    _queryController.dispose();
    super.dispose();
  }

  void _cancelSearch() {
    _searchSubscription?.cancel();
    _searchSubscription = null;
  }

  void _onQueryChanged() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      _doSearch();
    });
  }

  Future<void> _doSearch() async {
    final query = _queryController.text;

    // Sync with system state.
    widget.searchState?.setSearchQuery(query);
    widget.searchState?.setSearchActive(query.isNotEmpty);

    // Cancel any in-progress search.
    _cancelSearch();

    if (query.isEmpty) {
      setState(() {
        _results = [];
        _totalMatchCount = 0;
        _isSearching = false;
        _searchError = null;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _results = [];
      _totalMatchCount = 0;
      _searchError = null;
    });

    try {
      final stream = widget.searchManager.searchStream(
        query,
        isCaseSensitive: _isCaseSensitive,
        isWordMatch: _isWordMatch,
        isRegExp: _isRegExp,
      );

      _searchSubscription = stream.listen(
        (result) {
          if (!mounted) return;
          setState(() {
            _results.add(result);
            _totalMatchCount += result.matches.length;
          });
        },
        onError: (Object error) {
          if (!mounted) return;
          setState(() {
            _searchError = error.toString();
            _isSearching = false;
          });
        },
        onDone: () {
          if (!mounted) return;
          setState(() {
            _isSearching = false;
          });
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _searchError = e.toString();
          _isSearching = false;
        });
      }
    }
  }

  /// Make a file URI relative to the workspace root.
  String _relativePath(Uri uri) =>
      forgeSearchRelativePath(uri, widget.workspaceRoot);

  @override
  Widget build(BuildContext context) {
    final textScope = widget.textScope;
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    // A hint-only field that grades itself by its element
                    // (UI authorization), never wider than the view.
                    child: TomTextField(
                      tomId: 'search.querySearchField',
                      scope: textScope.scope,
                      authorizer: ForgeAuthGrade.authorizer(context),
                      controller: _queryController,
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        border: OutlineInputBorder(),
                      ),
                      style: theme.textTheme.bodySmall,
                      onSubmitted: (_) => _doSearch(),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _buildToggle(
                    'Aa',
                    _isCaseSensitive,
                    () {
                      setState(() => _isCaseSensitive = !_isCaseSensitive);
                      _doSearch();
                    },
                    key: _caseToggleKey,
                    tooltip: textScope.text(
                      'search.matchCaseIconButton.tooltip',
                    ),
                    grade: textScope.auth('search.matchCaseIconButton'),
                  ),
                  _buildToggle(
                    'W',
                    _isWordMatch,
                    () {
                      setState(() => _isWordMatch = !_isWordMatch);
                      _doSearch();
                    },
                    key: _wordToggleKey,
                    tooltip: textScope.text(
                      'search.matchWordIconButton.tooltip',
                    ),
                    grade: textScope.auth('search.matchWordIconButton'),
                  ),
                  _buildToggle(
                    '.*',
                    _isRegExp,
                    () {
                      setState(() => _isRegExp = !_isRegExp);
                      _doSearch();
                    },
                    key: _regexToggleKey,
                    tooltip: textScope.text(
                      'search.useRegexIconButton.tooltip',
                    ),
                    grade: textScope.auth('search.useRegexIconButton'),
                  ),
                ],
              ),
              if (_results.isNotEmpty || _isSearching || _searchError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _searchError != null
                              ? textScope.text(
                                  'search.errorMessage.text',
                                  params: {'reason': '$_searchError'},
                                )
                              : _isSearching
                              ? textScope.text(
                                  'search.searchingMessage.text',
                                  params: {
                                    'matches': _totalMatchCount,
                                    'files': _results.length,
                                  },
                                )
                              : textScope.text(
                                  'search.resultsMessage.text',
                                  params: {
                                    'matches': _totalMatchCount,
                                    'files': _results.length,
                                  },
                                ),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: _searchError != null
                                ? theme.colorScheme.error
                                : theme.colorScheme.onSurface.withValues(
                                    alpha: 0.5,
                                  ),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (_isSearching)
                        TomIconButton(
                          key: _stopSearchKey,
                          tomId: 'search.stopIconButton',
                          scope: textScope.scope,
                          onPressed: () {
                            _cancelSearch();
                            setState(() => _isSearching = false);
                          },
                          icon: Icon(
                            Icons.stop,
                            size: 14,
                            color: theme.colorScheme.error,
                          ),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(2),
                          constraints: const BoxConstraints(
                            minWidth: 20,
                            minHeight: 20,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (_isSearching) const LinearProgressIndicator(),
        Expanded(child: _buildResults(context)),
      ],
    );
  }

  Widget _buildToggle(
    String label,
    bool active,
    VoidCallback onTap, {
    required Key key,
    required String tooltip,
    required TomAuthState grade,
  }) {
    final theme = Theme.of(context);
    // A toggle is an element of the view ([grade], its own narrowed by the
    // view's): not shown for none, inactive under the not-permitted tooltip
    // for disabled and read.
    final effective = ForgeAuthGrade.narrow(context, grade);
    if (!effective.isVisible) return const SizedBox.shrink();
    return Tooltip(
      message: effective.isInteractive ? tooltip : forgeNotPermittedTooltip(),
      child: Semantics(
        button: true,
        toggled: active,
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(2),
          onTap: effective.isInteractive ? onTap : null,
          child: Container(
            width: 24,
            height: 24,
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
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10,
                fontWeight: active ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResults(BuildContext context) {
    if (_results.isEmpty) {
      return Center(
        child: Text(
          _queryController.text.isEmpty
              ? widget.textScope.text('search.typeToSearchText.label')
              : widget.textScope.text('views.searchView.empty'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.4),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 2),
      children: [
        for (final result in _results) ...[
          _buildFileHeader(context, result),
          for (final match in result.matches)
            _buildMatch(context, result.uri, match),
        ],
      ],
    );
  }

  Widget _buildFileHeader(BuildContext context, ForgeSearchResult result) {
    final theme = Theme.of(context);
    final relativePath = _relativePath(result.uri);
    final name = result.uri.pathSegments.isNotEmpty
        ? result.uri.pathSegments.last
        : result.uri.path;
    return Padding(
      padding: const EdgeInsets.only(left: 8, top: 6, bottom: 2, right: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (relativePath != name)
                  Text(
                    relativePath,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              '${result.matches.length}',
              style: theme.textTheme.labelSmall?.copyWith(fontSize: 9),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMatch(BuildContext context, Uri uri, ForgeSearchMatch match) {
    final theme = Theme.of(context);
    final query = _queryController.text;
    return InkWell(
      onTap: () => widget.openFile(
        uri,
        line: match.range.start.line,
        column: match.range.start.column,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 1),
        child: Row(
          children: [
            Text(
              '${match.range.start.line + 1}: ',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                fontFamily: 'monospace',
                fontSize: 11,
              ),
            ),
            Expanded(
              child: _buildHighlightedText(match.lineText, query, theme),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHighlightedText(String text, String query, ThemeData theme) {
    if (query.isEmpty) {
      return Text(
        text,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
        overflow: TextOverflow.ellipsis,
      );
    }

    final spans = <TextSpan>[];
    final lowerText = _isCaseSensitive ? text : text.toLowerCase();
    final lowerQuery = _isCaseSensitive ? query : query.toLowerCase();
    var start = 0;

    while (start < text.length) {
      final idx = lowerText.indexOf(lowerQuery, start);
      if (idx < 0) {
        spans.add(TextSpan(text: text.substring(start)));
        break;
      }
      if (idx > start) {
        spans.add(TextSpan(text: text.substring(start, idx)));
      }
      spans.add(
        TextSpan(
          text: text.substring(idx, idx + query.length),
          style: TextStyle(
            fontWeight: FontWeight.bold,
            backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.2),
            color: theme.colorScheme.primary,
          ),
        ),
      );
      start = idx + query.length;
    }

    return RichText(
      text: TextSpan(
        style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
        children: spans,
      ),
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// [uri] relative to the workspace [root] (a host path), `/`-separated; the
/// last three segments when it is not under [root] or [root] is null.
///
/// Both sides are compared as URI paths, `/`-separated on every host: a
/// Windows root `C:\w` and the file `file:///C:/w/lib/a.dart` give
/// `lib/a.dart`. [windows] reads [root] as a Windows path (default: the
/// host's convention).
@visibleForTesting
String forgeSearchRelativePath(Uri uri, String? root, {bool? windows}) {
  if (root != null) {
    final rootPath = Uri.decodeComponent(
      Uri.directory(root, windows: windows).path,
    );
    final filePath = Uri.decodeComponent(uri.path);
    if (filePath.startsWith(rootPath)) {
      return filePath.substring(rootPath.length);
    }
  }
  // Fallback: show full path segments.
  return uri.pathSegments.isNotEmpty
      ? uri.pathSegments
            .skip(uri.pathSegments.length > 3 ? uri.pathSegments.length - 3 : 0)
            .join('/')
      : uri.path;
}
