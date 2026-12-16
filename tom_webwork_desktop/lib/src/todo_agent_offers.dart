/// The roles and guideline choices a todo of a local document may be given
/// (D8 §4, 05a_woneb9): those of the workspace its folder sits in.
library;

import 'package:tom_todo_ui/io.dart';

/// Whether [locator] names a place on this computer: no `<scheme>:` in
/// front, as the local storage tier decides (`TomLocalFileSystemStorage`).
bool _isLocal(String locator) =>
    !RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]+:').hasMatch(locator);

/// What a desktop root binds as `WebworkAppState.todoAgentOffers`: for a
/// document on this computer, the offers of the nearest workspace at or above
/// it (`tomFindTodoAgentOffers`); for a document in a repository, none.
Future<TomTodoAgentOffers?> webworkDesktopTodoAgentOffers(String locator) =>
    _isLocal(locator)
    ? tomFindTodoAgentOffers(locator)
    : Future<TomTodoAgentOffers?>.value();
