# Tom MD Browser Editor example

The MD Browser component with an outline (left) and the document's review
items (right), computed through `tom_som_dart_runtime`; a tap reveals a
heading or an item, the outline marks the heading being read, and both lists
are made again when the document changes. The documents are copied into a
memory store, so answers, comments and mark decisions can be tried out. The documents are in
`assets/docs/`; their links, back and forward work between them.

```sh
buildkit :tom-resources            # assembles assets/resources/
flutter run -d macos               # or chrome, an iOS simulator, an Android emulator
flutter run -d macos -a --trail=mdbrowser   # with the component's trail
```

`integration_test/example_navigation_test.dart` runs on each platform kind
(its header says how).
