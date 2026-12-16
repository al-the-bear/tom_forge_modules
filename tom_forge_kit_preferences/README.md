# Tom Forge Kit Preferences

The Forge kit's preferences kept with `shared_preferences`:
`ForgeSharedPreferencesStateStore`, a `ForgeStateStore` under the `forge.*`
keys of the platform's preferences.

The kit keeps its preferences in the store it is given, and in memory for the
run without one. An application that keeps them across starts passes this
store; the panel shell does by default (`ForgePreferencesService`). It is a
package of its own so the kit, and an application that only uses kit
components (Webwork's desktop app through the quest view), carries no
preferences plugin.

## Using it

```dart
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_kit_preferences/tom_forge_kit_preferences.dart';

final api = DefaultKitApi(
  editorHost: host,
  fileSystem: fileSystem,
  stateStore: ForgeSharedPreferencesStateStore(),
);
```

## How values are stored

| Document | Stored with |
| --- | --- |
| bool | `setBool` |
| int | `setInt` |
| double | `setDouble` |
| String | `setString` |
| `List<String>` | `setStringList` |
| a Map, any other List | `setString(jsonEncode(...))` |
| null | `remove` |

`read` answers the stored value: a Map or other List written here comes back
as its JSON text, as shared_preferences keeps it; the kit's preferences write
their maps as JSON text themselves and decode what they read. These are the
encodings the Forge preferences always used, so an existing user's
preferences load unchanged.

## Licence

BSD-3-Clause, like the rest of Tom Forge.
