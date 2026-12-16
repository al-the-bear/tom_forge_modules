/// The texts and grades a composition root installs before its first widget
/// (the workspace guidelines i18n.md section 8 and ui_authorization.md
/// section 7).
///
/// A root assembles one text file per language and one authorization file
/// from the packages it mounts (`buildkit :tom-resources`, its
/// `buildkit.yaml`'s `tom-resources:` entry) and installs both here. Tom
/// Core's components read their texts by id under the scope they are
/// constructed in, and reading before a provider is installed is an error,
/// so the installs come before `runApp`; [WebworkResourcesScope], once above
/// the shell, rebuilds it when either changes.
library;

import 'dart:convert';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show
        TomAuthorization,
        TomCatalogueAuthorization,
        TomCatalogueAuthorizationAdapter,
        TomObservableObservation,
        TomObserver,
        TomPrincipal,
        TomTextResourceProvider;
import 'package:tom_flutter_ui/tom_flutter_ui.dart' show TomAuthorizationScope;

/// Loads the assembled texts at [asset] from [bundle] (default the root's
/// asset bundle) and installs them as the application's text resources.
Future<void> webworkInstallTextResources(
  String asset, {
  AssetBundle? bundle,
}) async {
  final text = await (bundle ?? rootBundle).loadString(asset);
  TomTextResourceProvider.setAppResourceProvider(
    TomTextResourceProvider.from(jsonDecode(text) as Map<String, dynamic>),
  );
}

/// Loads the assembled authorization file at [asset] from [bundle] and
/// installs Tom Core's catalogue adapter over it.
///
/// [principal] answers the session's principal on every resolve; its roles
/// are the policy's. Without one nobody is signed in: without a policy (the
/// Webwork roots ship none, webwork decision 05d_woneb2) every element has
/// its package default, with one the policy's role `*` applies. A root whose
/// principal changes calls [TomAuthorization.refresh], which
/// [WebworkResourcesScope] turns into a rebuild. Installing refreshes too.
///
/// A malformed file is refused with a `TomCatalogueAuthorizationException`
/// whose path names [asset].
Future<void> webworkInstallAuthorization(
  String asset, {
  AssetBundle? bundle,
  TomPrincipal? Function()? principal,
}) async {
  final auth = await TomCatalogueAuthorization.load(
    asset,
    (bundle ?? rootBundle).loadString,
  );
  TomAuthorization.adapter = TomCatalogueAuthorizationAdapter(
    auth,
    principal: principal ?? () => null,
  );
}

/// Placed once, above the shell: rebuilds every element below when the
/// installed texts change (`TomTextResourceProvider.appResourcesRevision`:
/// another language, a reloaded overlay) and, through the
/// [TomAuthorizationScope] it holds, when the grades change.
///
/// Components read their texts and grades while they build and register
/// with nothing, so a change reaches them only by a rebuild of the whole
/// subtree, as a hot reload does. A change is rare, so the full rebuild is
/// paid seldom.
class WebworkResourcesScope extends StatefulWidget {
  /// Rebuilds [child]'s subtree on a new text bundle or a new grade.
  const WebworkResourcesScope({super.key, required this.child});

  /// The shell.
  final Widget child;

  @override
  State<WebworkResourcesScope> createState() => _WebworkResourcesScopeState();
}

class _WebworkResourcesScopeState extends State<WebworkResourcesScope> {
  // Why: observers are held weakly; this field keeps it alive.
  late final TomObserver _observer;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    _observer =
        TomTextResourceProvider.appResourcesRevision >> (_) => _textsChanged();
  }

  @override
  void dispose() {
    TomTextResourceProvider.appResourcesRevision.removeObserver(_observer);
    super.dispose();
  }

  void _textsChanged() {
    if (!mounted) return;
    // Why: an install during a build may not mark elements dirty; the
    // rebuild waits for the end of the frame.
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      if (_scheduled) return;
      _scheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _scheduled = false;
        _rebuildAll();
      });
      return;
    }
    _rebuildAll();
  }

  void _rebuildAll() {
    if (!mounted) return;
    void markAll(Element element) {
      element.markNeedsBuild();
      element.visitChildren(markAll);
    }

    (context as Element).visitChildren(markAll);
  }

  @override
  Widget build(BuildContext context) =>
      TomAuthorizationScope(child: widget.child);
}
