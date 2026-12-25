/// What a kit editor answers the kit with, for a package that implements
/// `ForgeEditor` without taking `tom_editors_shared` itself: its state
/// (`ForgeEditor.stateSnapshot`) and the ids of the standard editing actions
/// it supports (`ForgeEditor.supportedActionIds`).
library;

export 'package:tom_editors_shared/text_types.dart'
    show EditorStateSnapshot, StandardEditingActions;
