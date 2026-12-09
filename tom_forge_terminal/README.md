# Tom Forge Terminal

Forge's terminal for the panel shell (`tom_forge_shell`): PTY-backed
terminals (`PtyTerminalManager`) for a shell over a folder on disk,
process-backed ones (`DefaultTerminalManager`) otherwise, and the view a
terminal is shown in (`SingleTerminalView`, a kit `ForgeView`).

It is the Forge adapter of `tom_terminal_view`, which holds the shell in a
pseudo-terminal (`TomTerminalSession`, over `flutter_pty`) and the xterm
widget (`TomTerminalView`, the `xterm` fork) without Forge: a `PtyTerminal` is
Forge's `ForgeTerminal` over a session (`PtyTerminal.session`), and
`SingleTerminalView` shows it in a `TomTerminalView`. An application that
wants a terminal without Forge takes `tom_terminal_view` alone.

It takes the kit for the view (`ForgeView`, `ForgeAction`), `tom_forge_core`
for the terminal contracts and the shell only for `ForgeShellComponents`.

`forgeTerminalComponents()` makes all of it as `ForgeShellComponents`, which a
shell takes when it is made or which `ForgeShellComponents.register` registers
(`tom_forge_ui`'s `useForgeDesktopComponents()` does). It makes them in the
scope it is called in: an application calls it in the scope it mounts this
package under (its package name,
`forgeInScope('tom_forge_terminal', forgeTerminalComponents)`).

`forgeTerminalModule()` is a `ForgeKitModule` that tells the application where
the terminals go: it hands over the placement hint `forgeTerminalViewPlacement`
(id `forge.view.terminal`, messages, group `Terminal` with `Icons.code`, order
100) as a `ForgeTerminalSectionsExtra`. The panel shell makes its terminal tab
from it (`forgeContributedTerminalTab`, a tab with `terminalSections`) and
shows one section per open terminal there; without the module it shows no
terminal tab.

**Texts and authorization.** The module's name, the tab's title
(`groupTitle`), the terminals' default names (`Terminal 1`, ...), their
output-channel lines and the views' actions (*Clear Terminal*, *Kill
Terminal*) are in `lib/resources/tom_forge_terminal_en.json`, read in the
scope the components and the module are made in; the actions are declared in
`lib/resources/tom_forge_terminal_auth.json` and graded there
(`actions.clearTerminalAction`, `actions.killTerminalAction`). A PTY terminal
makes its session in the scope `tom_terminal_view`.

Part of Tom Forge; the layers are in `tom_ai/modules_forge/_agent_guidelines/platform_architecture.md`.

## License

BSD-3-Clause; see [LICENSE](LICENSE).
