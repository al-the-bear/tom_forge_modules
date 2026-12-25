import 'package:flutter/widgets.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization;

import '../text/forge_text_scope.dart';
import 'forge_action.dart';

export 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization;

/// Whether the trail of refused actions is written (`[FA] ...` lines on
/// `debugPrint`): which action was refused where, and its grade. Off by
/// default; a host or a test switches it on at run time (the pattern of
/// `_agent_guidelines/debug_mode.md`).
bool kForgeActionAuthDebug = false;

/// Where the trail of refused actions goes; `debugPrint` unless a test
/// collects the lines.
void Function(String line) forgeActionAuthTrailSink = _print;

void _print(String line) => debugPrint(line);

/// The authorization grade of [action] (the workspace guideline
/// `ui_authorization.md`): what `TomAuthorization` answers for its
/// [ForgeAction.authPath] under the scope its label is read under — the
/// action's text resolver when that is a [ForgeTextScope] (a module's
/// actions are bound to the module's scope, `forgeModuleActions`), else the
/// root scope. A title that is a library's text (`ForgeText.library`) is
/// read at the root wherever it is shown, and so is its grade: its key
/// already names the library. An action without an authorization path (a
/// literal label and no `authId`) is [TomAuthState.full].
///
/// This is the one way Forge asks about an action; read it during build, so
/// a `TomAuthorization.refresh()` shows on the next one.
TomAuthState forgeActionAuth(ForgeAction action) {
  final path = action.authPath;
  if (path == null) return TomAuthState.full;
  final resolver = action.textResolver;
  final atRoot = action.authId == null && (action.title?.isLibrary ?? false);
  final scope = resolver is ForgeTextScope && !atRoot
      ? resolver
      : ForgeTextScope.root;
  return scope.auth(path);
}

/// Whether [action] is listed where actions are presented (a menu, a tool
/// bar, the command palette, a shortcut hint): it is visible by its own
/// rule and its grade is not [TomAuthState.none].
bool forgeActionListed(ForgeAction action) =>
    forgeActionAuth(action).isVisible && action.isVisible();

/// Whether the user may run [action]: its grade is [TomAuthState.full]. An
/// action that is listed but not permitted is shown greyed out with
/// [forgeNotPermittedTooltip] (`ForgeNotPermitted` of `tom_forge_shared_ui`
/// draws it).
bool forgeActionPermitted(ForgeAction action) =>
    forgeActionAuth(action).isInteractive;

/// Refuses to run [action] unless the user may ([forgeActionPermitted]):
/// answers true when it is permitted. A refusal is written to the trail
/// ([kForgeActionAuthDebug]) with [where] (`executeAction`, `shortcut`,
/// `contextMenu`, ...) and shows the user nothing: what he may not run is
/// hidden or greyed out where it is presented, so a refusal here is a stale
/// menu or a programmatic call.
bool forgeActionMayRun(ForgeAction action, {required String where}) {
  final grade = forgeActionAuth(action);
  if (grade.isInteractive) return true;
  if (kForgeActionAuthDebug) {
    forgeActionAuthTrailSink(
      '[FA] refused ${action.id} at $where: ${action.authPath} is '
      '${grade.name}',
    );
  }
  return false;
}

/// The id of the tooltip an action shows that the user sees but may not run:
/// `actions.notPermittedTooltip.tooltip`, relative to the package of the
/// host that draws it (the panel shell's is in `tom_forge_shell_en.json`).
const String forgeNotPermittedTooltipId = 'actions.notPermittedTooltip.tooltip';

/// How [forgeNotPermittedTooltip] is worded: the host that draws actions
/// installs its text scope's reading of [forgeNotPermittedTooltipId] (the
/// panel shell does when its module is constructed). Null: the id is read
/// under the root scope.
String Function()? forgeNotPermittedTooltipText;

/// The tooltip of an action the user sees but may not run.
String forgeNotPermittedTooltip() =>
    forgeNotPermittedTooltipText?.call() ??
    ForgeTextScope.root.text(forgeNotPermittedTooltipId);

/// Rebuilds [builder] whenever `TomAuthorization.refresh()` announces that
/// grades may have changed (a sign-in, new roles, a reloaded policy, another
/// adapter): put it above whatever reads grades during build. The panel
/// shell's scaffold has one of its own.
class ForgeAuthorizationBuilder extends StatefulWidget {
  const ForgeAuthorizationBuilder({super.key, required this.builder});

  /// Builds the subtree; called again after every refresh.
  final WidgetBuilder builder;

  @override
  State<ForgeAuthorizationBuilder> createState() =>
      _ForgeAuthorizationBuilderState();
}

class _ForgeAuthorizationBuilderState extends State<ForgeAuthorizationBuilder> {
  @override
  void initState() {
    super.initState();
    TomAuthorization.addListener(_refreshed);
  }

  @override
  void dispose() {
    TomAuthorization.removeListener(_refreshed);
    super.dispose();
  }

  void _refreshed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// Runs a header action of a view or an editor (the buttons a panel header
/// and an editor tab draw from `headerActions`), unless the user may not
/// ([forgeActionMayRun]): such an action runs itself, without
/// `executeAction`.
void forgeRunHeaderAction(ForgeAction action) {
  if (forgeActionMayRun(action, where: 'headerAction')) action.execute({});
}
