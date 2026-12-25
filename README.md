# Tom Forge Modules

The libraries of the Tom construction kit: Tom Forge's side for building
IDEs and Webwork's side for building business applications, side by side.
Applications — Tom Forge itself (`tom_forge`), Webwork, new projects — depend
on these libraries only, never on another top-level project.

The layers:

1. `tom_ai` with `tom_modules`: the framework and the business models and UI
   modules, free of Forge.
2. **`tom_forge_modules`** (this repository): the kit itself (`tom_forge_core`,
   `tom_editors_shared`, `tom_forge_kit`, `tom_forge_shared_ui`, the panel
   shell `tom_forge_shell` and the area layout `tom_area_layout`), the editors and their plugins, the adapters, the
   views, the terminal, the quest workbench, the agentic views, the hosts, the
   full-desktop umbrella `tom_forge_ui`, the kit's examples, and every
   component that follows the kit's contracts — Webwork's libraries among
   them (the `tom_webwork_*` packages: the document model `tom_webwork_core`,
   the shell `tom_webwork_ui`, the content types, the script host, the AI
   wiring, the Workspace browser, the desktop capabilities and the Forge
   adapter), whose applications live in `app_webwork`.
3. Applications on top.

The packages, their layers within this repository and the contracts between
them are described in the repository's development guidelines
(`_agent_guidelines/platform_architecture.md`), the placement rule in their
index (`_agent_guidelines/index.md`); the guidelines are part of the
repository, not of the published packages.

## License

Every package in this repository is licensed BSD-3-Clause — see
[LICENSE](LICENSE), which each package carries byte-identically. The work of
others Webwork's libraries are built on, the forks they modify among it, is
listed with its terms in [THIRD_PARTY.md](THIRD_PARTY.md).

Webwork's libraries are checked by Webwork's own guards, run from
`tom_webwork_core`: the package-seam audit (`tool/check_package_seams.dart`)
and the manual CI in `app_webwork/tom_webwork_build`, which finds them here.
