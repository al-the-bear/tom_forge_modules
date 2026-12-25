/// The area layout on Forge's kit (D4 §2): a full-screen application of
/// areas switched from an action bar, each with a left panel of tabs, a
/// middle panel of 1–4 panes of kit editors and a bottom panel, one right
/// panel across areas, the harmonium, draggable separators, the icon bar and
/// the status line — kept through the kit's state store. It names no
/// application: an application registers its areas
/// ([TomAreaRegistration]) and draws [TomAreaLayout] over a
/// [TomAreaLayoutController].
library;

export 'src/area_layout.dart';
export 'src/area_layout_controller.dart';
export 'src/area_layout_texts.dart';
export 'src/area_registration.dart';
export 'src/harmonium.dart';
export 'src/separator.dart';
