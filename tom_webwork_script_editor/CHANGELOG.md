# Changelog

## 0.1.0

- D33 §3's analyzer-backed script editor in a package of its own, moved from `tom_webwork_views` (webwork 10_woneb1): `openWebworkDartScriptEditor`, `WebworkDartScriptEditor`, `webworkScriptEditorScope`, `webworkScriptEditorImplicitImports`. The content views no longer carry the analyzer, so the mobile root takes them without it.
