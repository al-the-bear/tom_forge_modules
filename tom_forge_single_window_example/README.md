# tom_forge_single_window_example

The single-window example of Tom Forge's parts: one YAML editor in a window
of its own, without the panel shell. It shows what an application built on
the Forge kit alone looks like.

- **Its own layout.** One window: a bar with the File and Edit menus and the
  toolbar, the editor below it, a status line with the editor type, the file
  and whether it has unsaved changes (`lib/src/kit_yaml_window.dart`).
- **Its own toolbar and menus from the kit's models.** The menus are
  `ForgeMenuModel`s of the actions the example's module places in File
  (Save) and Edit (Undo, Redo; Cut, Copy, Paste), drawn by
  `ForgeMenuButton`; the toolbar is a `ForgeActionBarModel` drawn by
  `ForgeKitActionBar` (`lib/src/kit_yaml_tool.dart`).
- **Its own `ForgeEditorHost`.** `SingleWindowEditorHost` gives the window
  one editor at a time, opens a file with the YAML editor type, and keeps an
  editor with unsaved changes open (`lib/src/single_window_host.dart`).
- **Undo, redo, the clipboard, keys.** `ForgeEditorSurface` connects the
  editor to the kit: the standard editing actions reach the editor by key,
  by menu and by toolbar alike.
- **Its texts and grades from the assembled files.** `buildkit.yaml` mounts
  the example's own texts, the YAML editor under its package's name and the
  same package again under the nested scope `sample.tom_forge_yaml_editor`
  (the copy that opens the sample file, titled "Sample YAML Editor" by
  `lib/resources/overrides_en.json`); `buildkit :tom-resources` writes
  `assets/resources/`, which `main` installs before the first widget. The
  policy `auth_policy.yaml` lets a `viewer` only read what is tagged `edit`.

It depends on `tom_forge_kit`, `tom_forge_shared_ui` and the YAML adapter
`tom_forge_yaml_editor` (with `tom_yaml_editor`, `tom_editors_shared` and
`tom_file_system`, which they bring anyway): no `tom_forge_shell`, terminal,
webview, analyzer, office or PDF editor.

## Running it

```bash
flutter run -d macos                                   # the sample file
flutter run -d macos --dart-entrypoint-args ~/notes/config.yaml
```

Without a file on the command line it opens `settings.yaml` under
`~/Library/Application Support/tom_forge_single_window_example/` (written the first
time, kept afterwards). A release build:

```bash
flutter build macos --release
build/macos/Build/Products/Release/tom_forge_single_window_example.app/Contents/MacOS/tom_forge_single_window_example ~/notes/config.yaml
```

### Debug trails

`--trail=yaml` switches on the YAML editor's trail (`kYamlEditorDebug`,
prefix `[YE]`), `--trail=kit` the editor integration's (the action and key
routing between the editor and the kit, `kShellEditorIntegrationDebug`),
`--trail` alone both. A release build prints nothing to stdout; read its
trail with `/usr/bin/log show --predicate 'process == "tom_forge_single_window_example"'`.

### Signing in with a role

`--role=viewer` signs in a viewer of the example's policy: Save is shown
greyed out with the not-permitted tooltip and cannot be run. Without
`--role` nobody is signed in and every element has its package default.

## Tests

```bash
flutter test                                                  # widget tests
flutter test integration_test/kit_yaml_macos_test.dart -d macos
```

Both open a YAML file, edit it, undo the edit with Edit > Undo, edit it again
and save it with the toolbar, then check the file's content. The widget tests
also show the two scopes of the YAML editor and the viewer's restricted Save
(`test/scopes_and_policy_test.dart`), hold the texts and declarations to the
code (the coverage tests) and run `buildkit :tom-resources --check`.

## License

BSD-3-Clause, see [LICENSE](LICENSE).
