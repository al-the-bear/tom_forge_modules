# Changelog

## Unreleased

- **The chat view hands its grade down**: `AgentChatView` no longer wraps the
  connection picker and the composer in an `IgnorePointer` for a read grade;
  it passes `readOnly` and Forge's not-permitted tooltip to them, so a view
  the user may only read greys out what changes state while scrolling,
  selecting and copying still work. The views are constructed at the root,
  where the hosts mount `tom_agentic_ui`.
- **Read-only by authorization**: `PromptQueueEditor` and
  `PromptTrailEditor` draw their body through `forgeEditorBody`, so they
  follow `authorizationReadOnly` too. A read grade no longer blocks every
  pointer: the queue's items stay shown while Send next, Retry, Move up,
  Move down and Remove are greyed out under the not-permitted tooltip and do
  nothing; the trail still scrolls and opens an exchange to read and copy.
- **Texts and authorization in the package's resource files**
  (`lib/resources/tom_forge_agentic_en.json`, `_auth.json`): the module's
  name and the view's and editors' titles, read in the module's scope
  (`textScope` on `AgentChatView`, `PromptQueueEditor`,
  `PromptTrailEditor`); the view is graded through `forgeBindViewAuth`, the
  editors grade their own body (`forgeGradedBody`).

## 0.1.0

- Initial scaffold (Stage B, step 8). UI-only package depending on
  `tom_core_agentic`. Exports `AgentPanelPlaceholder`; concrete agent views
  follow in Stage C/D.
