import 'package:flutter/widgets.dart';
import 'package:tom_core_kernel/tom_core_kernel.dart' show TomScope;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;

/// Hands the shell's text scope to the shell's own widgets: the scope the
/// application mounted the shell's module with (`TomForgeShellModule
/// .textScope`), put above the scaffold's subtree.
///
/// A widget of the shell gives it to the `tom_flutter_ui` components it
/// constructs (`TomText(tomId: 'editorTabs.closeMenuItem', scope:
/// context.shellScope)`), so each reads its texts and is graded under the
/// shell's scope although Flutter builds outside the zone the module was
/// constructed in (the workspace guideline `i18n.md` section 0). A text that
/// is no widget's is read with `context.shellTextScope.text('<id>.<key>')`.
///
/// It is the shell's own, not `ForgeTextScopeWidget`: the views and editors
/// below the scaffold belong to their modules and read under their modules'
/// scopes.
class ForgeShellScope extends InheritedWidget {
  const ForgeShellScope({
    super.key,
    required this.textScope,
    required super.child,
  });

  /// The shell's text scope.
  final ForgeTextScope textScope;

  /// The shell's text scope above [context]; the root scope when the widget
  /// is shown outside a shell (a test of one widget).
  static ForgeTextScope of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ForgeShellScope>()
          ?.textScope ??
      ForgeTextScope.root;

  /// Keeps the shell's scope for a route pushed from [context] (a dialog, a
  /// popup menu), whose subtree is not below the scaffold.
  static WidgetBuilder keep(BuildContext context, WidgetBuilder builder) {
    final textScope = of(context);
    return (context) => ForgeShellScope(
      textScope: textScope,
      child: Builder(builder: builder),
    );
  }

  @override
  bool updateShouldNotify(ForgeShellScope oldWidget) =>
      oldWidget.textScope != textScope;
}

/// A module that says under which scope the panel shell's own texts and
/// elements are mounted: `TomForgeShellModule` (its own text scope), or the
/// shell module of an application that registers another one.
abstract interface class ForgeShellTextScopeOwner {
  /// The scope the application mounts `tom_forge_shell` under.
  ForgeTextScope get shellTextScope;
}

/// The scope the shell's own texts and elements are read and graded under:
/// what the first registered [ForgeShellTextScopeOwner] of [modules] says,
/// else the root scope. The one way the shell asks.
ForgeTextScope forgeShellTextScopeOf(Iterable<Object> modules) =>
    modules.whereType<ForgeShellTextScopeOwner>().firstOrNull?.shellTextScope ??
    ForgeTextScope.root;

/// The shell's scope, read where a widget of the shell builds.
extension ForgeShellScopeContext on BuildContext {
  /// The shell's text scope ([ForgeShellScope.of]).
  ForgeTextScope get shellTextScope => ForgeShellScope.of(this);

  /// The `TomScope` a `tom_flutter_ui` component of the shell is given.
  TomScope get shellScope => ForgeShellScope.of(this).scope;
}
