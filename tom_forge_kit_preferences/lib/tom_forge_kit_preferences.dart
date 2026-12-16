/// Forge preferences kept with `shared_preferences`
/// ([ForgeSharedPreferencesStateStore]).
///
/// The kit keeps its preferences in the store it is given, and in memory
/// without one; an application that keeps them across starts passes this
/// store (the panel shell does), so only it carries the plugin.
library;

export 'src/forge_shared_preferences_state_store.dart';
