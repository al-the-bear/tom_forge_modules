# tom_forge_kit example

One window without editors: it builds a `DefaultKitApi` over a
`ForgeMemoryStateStore` and an in-memory file system, registers a module and
shows the kit's actions as text. Beside them a right panel
(`ForgeRightPanelModel` drawn by `ForgeRightPanel`): a global Notifications
tab and a Review tab the Review area adds; *Notify* puts a badge on
Notifications while the Review tab is in front. Building it for the web, iOS, Android and
macOS shows the kit builds on each:

```sh
flutter build web
flutter build apk --debug
flutter build ios --debug --no-codesign
flutter build macos --debug
```
