/// Forge's text reference ([ForgeText]) and the interface a resolver of it
/// takes ([ForgeTextResolver]), on their own.
///
/// A **narrow, platform-neutral** entry point beside the default
/// `tom_forge_core.dart` barrel, which reaches `dart:io` through the gitignore
/// walk: a pure-Dart package whose own entry point must stay web-linkable
/// (`tom_webwork_core`) takes the reference from here. A text is resolved by
/// whoever shows it, under its owner's scope (`tom_forge_kit`'s
/// `ForgeTextScope`).
library;

export 'src/configuration/forge_text.dart';
