// Section references: tom_website_editor_specification.md

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart' show TomIconButton, TomText;
import 'package:tom_forge_kit/tom_forge_kit.dart';

import 'website_preview_controller.dart';
import 'website_select_dropdown.dart';
import 'website_texts.dart';

/// Builds the embedded preview surface for [url]. [reloadToken] changes on every
/// [WebsitePreviewController.refresh]; the builder uses it as a key so the same
/// URL is reloaded. Injected so widget tests can render a stub instead of the
/// platform webview.
typedef PreviewWebViewBuilder = Widget Function(
  BuildContext context,
  String url,
  int reloadToken,
);

/// Forge view that embeds the active website's preview (dev server or built
/// index) in a webview, with a toolbar to pick the website, toggle the source,
/// reload, and open the URL in an external browser (§4).
///
/// All state lives in the [WebsitePreviewController]; this view only renders it.
/// The controller is owned by the module (created in `activate`, disposed in
/// `deactivate`) — the view does not dispose it.
class WebsitePreviewView extends ForgeView {
  WebsitePreviewView({
    required this.controller,
    PreviewWebViewBuilder? webViewBuilder,
    ForgeTextScope? textScope,
  })  : textScope = textScope ?? ForgeTextScope(),
        _webViewBuilder = webViewBuilder ?? _defaultWebViewBuilder;

  /// The scope the view's texts are read under (the module's).
  final ForgeTextScope textScope;

  /// Drives URL resolution, source toggle, refresh, and external open.
  final WebsitePreviewController controller;

  final PreviewWebViewBuilder _webViewBuilder;

  late final _title =
      ValueNotifier<String>(textScope.text('views.previewView.title'));
  final _titleExtension = ValueNotifier<String?>(null);

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  IconData get icon => Icons.public;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints(
        minSize: Size(480, 320),
        preferredSize: Size(720, 520),
      );

  @override
  Widget buildMain(BuildContext context) => websiteViewBody(
        context,
        _PreviewContent(
          controller: controller,
          webViewBuilder: _webViewBuilder,
          title: _title,
          textScope: textScope,
        ),
      );

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);

  @override
  List<ForgeAction> get headerActions => [
        ForgeAction(
          id: 'website-preview.refresh',
          title: const ForgeText.id('actions.reloadPreviewAction.label'),
          textResolver: textScope,
          icon: Icons.refresh,
          execute: (_) async {
            controller.refresh();
            return null;
          },
          isEnabled: () => controller.previewUrl != null,
          isVisible: () => true,
        ),
        ForgeAction(
          id: 'website-preview.open-external',
          title: const ForgeText.id('actions.openExternalPreviewAction.label'),
          textResolver: textScope,
          icon: Icons.open_in_browser,
          execute: (_) => controller.openInExternalBrowser(),
          isEnabled: () => controller.previewUrl != null,
          isVisible: () => true,
        ),
      ];
}

/// Stateful body that rebuilds when the controller changes and keeps the view's
/// [title] in sync with the active website.
class _PreviewContent extends StatefulWidget {
  const _PreviewContent({
    required this.controller,
    required this.webViewBuilder,
    required this.title,
    required this.textScope,
  });

  final WebsitePreviewController controller;
  final PreviewWebViewBuilder webViewBuilder;
  final ValueNotifier<String> title;
  final ForgeTextScope textScope;

  @override
  State<_PreviewContent> createState() => _PreviewContentState();
}

class _PreviewContentState extends State<_PreviewContent> {
  ForgeTextScope get textScope => widget.textScope;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    _syncTitle();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    _syncTitle();
    setState(() {});
  }

  void _syncTitle() {
    final id = widget.controller.activeWebsiteId;
    widget.title.value = id == null
        ? textScope.text('views.previewView.title')
        : textScope.text('preview.titleText.label', params: {'website': id});
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildToolbar(context),
        Expanded(child: _buildBody(context)),
      ],
    );
  }

  Widget _buildToolbar(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      color: theme.colorScheme.surface,
      child: Row(
        children: [
          if (controller.websites.isNotEmpty)
            WebsiteSelectDropdown(
              textScope: textScope,
              authId: 'preview.websiteSelect',
              label: textScope.text('preview.websiteSelect.label'),
              websites: controller.websites,
              activeWebsiteId: controller.activeWebsiteId,
              onSelected: controller.selectWebsite,
            ),
          const SizedBox(width: 12),
          _buildSourceSelect(context),
          const Spacer(),
          TomIconButton(
            tomId: 'preview.reloadIconButton',
            scope: textScope.scope,
            icon: const Icon(Icons.refresh, size: 18),
            onPressed:
                controller.previewUrl == null ? null : controller.refresh,
          ),
          TomIconButton(
            tomId: 'preview.openExternalIconButton',
            scope: textScope.scope,
            icon: const Icon(Icons.open_in_browser, size: 18),
            onPressed: controller.previewUrl == null
                ? null
                : () => controller.openInExternalBrowser(),
          ),
        ],
      ),
    );
  }

  /// The dev / built switch, graded as `preview.sourceSelect`: not built for
  /// a user who may not see it, shown without switching for one who may only
  /// read it.
  Widget _buildSourceSelect(BuildContext context) {
    final controller = widget.controller;
    final grade = ForgeAuthGrade.narrow(
      context,
      textScope.auth('preview.sourceSelect'),
    );
    if (!grade.isVisible) return const SizedBox.shrink();
    final select = SegmentedButton<WebsitePreviewSource>(
      segments: [
        ButtonSegment(
          value: WebsitePreviewSource.devUrl,
          label: Text(textScope.text('preview.sourceSelect.devOption.label')),
        ),
        ButtonSegment(
          value: WebsitePreviewSource.builtIndex,
          label: Text(textScope.text('preview.sourceSelect.builtOption.label')),
        ),
      ],
      selected: {controller.source},
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
      ),
      onSelectionChanged: grade.isInteractive
          ? (selection) => controller.setSource(selection.first)
          : null,
    );
    return Tooltip(
      message: grade.isInteractive
          ? textScope.text('preview.sourceSelect.label')
          : forgeNotPermittedTooltip(),
      child: select,
    );
  }

  Widget _buildBody(BuildContext context) {
    final controller = widget.controller;

    final error = controller.resolveError;
    if (error != null) {
      return _PreviewMessage(
        icon: Icons.error_outline,
        title: TomText(
          tomId: 'preview.unresolvedText',
          scope: textScope.scope,
        ),
        detail: TomText(
          tomId: 'preview.unresolvedDetailText',
          scope: textScope.scope,
          params: {
            // The core's message, read below the editor's scope.
            'reason': textScope.resolve(websiteCoreForgeText(error.text)),
            'location': error.location,
          },
        ),
        isError: true,
      );
    }

    final url = controller.previewUrl;
    if (url == null) {
      final scope = textScope.scope;
      return _PreviewMessage(
        icon: Icons.public_off,
        title: TomText(tomId: 'preview.noPreviewText', scope: scope),
        detail: controller.source == WebsitePreviewSource.devUrl
            ? TomText(tomId: 'preview.noDevUrlText', scope: scope)
            : TomText(tomId: 'preview.noBuiltIndexText', scope: scope),
      );
    }

    return ForgeTextScopeWidget(
      textScope: textScope,
      child: widget.webViewBuilder(context, url, controller.reloadToken),
    );
  }
}

/// Centered icon + message used for the error and empty states.
///
/// The title and the detail are the caller's texts (a `TomText` that renders
/// its own words, or a runtime text); the message gives them their style.
class _PreviewMessage extends StatelessWidget {
  const _PreviewMessage({
    required this.icon,
    required this.title,
    required this.detail,
    this.isError = false,
  });

  final IconData icon;
  final Widget title;
  final Widget detail;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color =
        isError ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: color),
            const SizedBox(height: 12),
            DefaultTextStyle.merge(
              style: theme.textTheme.titleMedium,
              child: title,
            ),
            const SizedBox(height: 6),
            DefaultTextStyle.merge(
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
              child: detail,
            ),
          ],
        ),
      ),
    );
  }
}

/// Production webview builder backed by `flutter_inappwebview`. Keyed on
/// `url#reloadToken` so a refresh (or URL change) recreates the platform view.
Widget _defaultWebViewBuilder(
  BuildContext context,
  String url,
  int reloadToken,
) =>
    _PreviewWebView(key: ValueKey('$url#$reloadToken'), url: url);

class _PreviewWebView extends StatelessWidget {
  const _PreviewWebView({super.key, required this.url});

  final String url;

  static bool get _isSupported {
    if (kIsWeb) return true;
    return Platform.isAndroid ||
        Platform.isIOS ||
        Platform.isMacOS ||
        Platform.isWindows ||
        Platform.isLinux;
  }

  @override
  Widget build(BuildContext context) {
    if (!_isSupported) {
      // The view puts its scope above the web view.
      final textScope = ForgeTextScopeWidget.of(context);
      return _PreviewMessage(
        icon: Icons.public_off,
        title: TomText(
          tomId: 'preview.unsupportedText',
          scope: textScope.scope,
        ),
        detail: Text(url),
      );
    }
    return InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(url)),
      initialSettings: InAppWebViewSettings(
        transparentBackground: true,
        allowFileAccessFromFileURLs: true,
        allowUniversalAccessFromFileURLs: true,
      ),
    );
  }
}
