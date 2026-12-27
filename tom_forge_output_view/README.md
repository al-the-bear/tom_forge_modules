# Tom Forge Output View

Forge's Output view as a kit component: `ForgeOutputView` shows the application's output channels: a channel picker, the selected channel's lines as they come within its bound, a line saying from when it holds text (and that older text was dropped), auto-scroll while at the bottom, Copy of the whole channel, and Clear. It depends on
the Forge kit (`tom_forge_kit`) only, never on the panel shell, so any
application on the kit can show it.

## Using it

`forgeOutputViewModule()` is a `ForgeKitModule`: registered with an application
(`DefaultKitApi.registerModule`, the panel shell's
`DefaultShellApi.registerModule`), it makes the view at activation from the
application's `ForgeKitApi`, lists it in `views` and hands its placement
hint over as a `ForgeViewContributionsExtra`: id `forge.view.output`,
messages, group `Output`, order 10. The hint names no panel; the application maps it to its layout (the
panel shell: `forgeContributedPanelTabs`), or passes another hint
(`placement:`), or builds the view itself.

## Channels

- **The kit's channels** (`DefaultOutputChannel`): their `[HH:MM:SS] [TYPE] text` lines, kept within the channel's bound (`maxLines` and `maxBytes`, whichever is reached first: the oldest lines go), with Copy and Clear.
- **An application's own channels**: a `ForgeOutputChannel` that also implements `ForgeOutputPresentation` is shown as its owner says:
  - `outputText`: its lines as the owner formats them (fields of a diagnostic, not the `[TYPE]` form), after its own filters, within its bound (`forgeBoundedOutput` with a `ForgeOutputBound`), with from when it holds text;
  - `readOnly`: no Clear for the owner's record;
  - `buildToolbar`: the channel's own controls after the channel select, such as its filters (by level, by operation) or *Open log file*;
  - `changes`: new text or a changed filter, which the view follows.

An application with channels of its own hands the view a `ForgeOutputChannelManager` that lists them (`ForgeOutputView(channelManager: ...)`).

License: BSD-3-Clause.
