# Changelog

## Unreleased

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
