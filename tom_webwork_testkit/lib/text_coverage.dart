/// The text and authorization coverage every Webwork package's tests run
/// (the workspace guidelines `i18n.md` § 7 and `ui_authorization.md` § 8,
/// `app_webwork/_agent_guidelines/i18n.md` § Tests).
///
/// The carriers — where an id is written in Webwork's code — and the calls
/// whose literals are not user text are defined here once, so no package
/// copies them. A package's `test/i18n_coverage_test.dart` calls
/// [expectWebworkTextCoverage] and its `test/auth_coverage_test.dart`
/// [expectWebworkAuthCoverage], adding only what is its own (a carrier of a
/// helper of its own, an allowed literal with its reason).
library;

// What a package hands in beside the shared carriers: an allowed literal
// with its reason, a carrier of a helper of its own.
export 'package:tom_resource_testing/tom_resource_testing.dart'
    show AllowedLiteral, TextIdCarrier;

import 'package:tom_resource_testing/tom_resource_testing.dart';

/// Where Webwork's code writes a text id, beside `tom_resource_testing`'s
/// standard carriers (a widget's `tomId:`, `TomCtr.resolvePath(...)`):
///
/// - `WebworkCoreText('<id>.<key>', params: {...})` and its kin in
///   `tom_webwork_export`, `_structure`, `_scripts` and `_documents` — a
///   `ForgeText` whose key carries the package, for a text another package
///   shows (a refusal, a notice, an undo label);
/// - `ForgeText.id('<id>.<key>', params: {...})` — the text reference of code
///   without a scope (the kit's, webwork decision 05d_woneb1), an exception's
///   user message, an action's title, a configuration label;
/// - `textScope.text('<id>.<key>', params: {...})` — a `ForgeTextScope` read in
///   place;
/// - `texts.text('<id>.<key>', params: {...})` — a `TomTexts` read in place
///   (`texts`, `_texts`);
/// - `texts.count('<id>', n)` — a count text, its forms under the id.
const List<TextIdCarrier> webworkTextCarriers = [
  TextIdCarrier.call(
    r'\b[wW]ebwork(Core|Export|Structure|Scripts|Documents|Spreadsheets)Text',
    includesKey: true,
    paramsArgument: 'params',
  ),
  TextIdCarrier.call(
    r'\bForgeText\.id',
    includesKey: true,
    paramsArgument: 'params',
  ),
  TextIdCarrier.call(
    r'\b[tT]extScope\.text',
    includesKey: true,
    paramsArgument: 'params',
  ),
  TextIdCarrier.call(
    r'\b_?texts\.text',
    includesKey: true,
    paramsArgument: 'params',
  ),
  TextIdCarrier.call(r'\b_?texts\.count'),
];

/// Where Webwork's code names an element whose grade it reads: the text
/// carriers that name an element with a key (an action's title, a text read
/// in place), `textScope.auth('<id>')`, and a kit registration's `authId:`.
const List<TextIdCarrier> webworkAuthCarriers = [
  TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
  TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
  TextIdCarrier.call(r'\b_?texts\.text', includesKey: true),
  TextIdCarrier.call(r'\b[tT]extScope\.auth'),
  TextIdCarrier.namedArgument('authId'),
];

/// Calls whose string arguments are not user text, beside
/// `tom_resource_testing`'s defaults (`print`, `debugPrint`, `log`, the
/// trail calls, every `…Error` / `…Exception` constructor, keys, `Uri.`):
///
/// - a named constructor of an error or exception
///   (`ArgumentError.value(...)`, `StateError`'s kin): a developer message,
///   as the unnamed constructors the defaults match;
/// - `ForgeText.literal(...)` — a runtime text nothing looks up (a file name,
///   a model answer, script output);
/// - `TomDiagnosticEvent(...)` — the D3 §7 log record, read by developers;
/// - `ErrorDescription(...)` — Flutter's developer diagnostics.
///
/// An exception's English developer message is covered by the defaults; its
/// user message is a `ForgeText.id`, which [webworkTextCarriers] finds.
const List<String> webworkNonUserCalls = [
  r'(Error|Exception)\.[a-z]\w*$',
  r'^ForgeText\.literal$',
  r'^TomDiagnosticEvent$',
  r'^ErrorDescription$',
];

/// [packageName]'s texts against its code with Webwork's carriers and
/// non-user calls, plus [carriers] and [nonUserCalls] of its own.
TextCoverageReport checkWebworkTextCoverage(
  String packageName, {
  String packageRoot = '.',
  List<TextIdCarrier> carriers = const [],
  List<String> nonUserCalls = const [],
  List<AllowedLiteral> allowedLiterals = const [],
  bool checkLiterals = true,
}) => checkTextCoverage(
  packageName,
  packageRoot: packageRoot,
  carriers: [...webworkTextCarriers, ...carriers],
  nonUserCalls: [...webworkNonUserCalls, ...nonUserCalls],
  allowedLiterals: allowedLiterals,
  checkLiterals: checkLiterals,
);

/// Fails naming every finding unless [checkWebworkTextCoverage] is clean:
/// the one call of a package's `test/i18n_coverage_test.dart`.
void expectWebworkTextCoverage(
  String packageName, {
  String packageRoot = '.',
  List<TextIdCarrier> carriers = const [],
  List<String> nonUserCalls = const [],
  List<AllowedLiteral> allowedLiterals = const [],
  bool checkLiterals = true,
}) => expectTextCoverage(
  packageName,
  packageRoot: packageRoot,
  carriers: [...webworkTextCarriers, ...carriers],
  nonUserCalls: [...webworkNonUserCalls, ...nonUserCalls],
  allowedLiterals: allowedLiterals,
  checkLiterals: checkLiterals,
);

/// [packageName]'s authorization declarations against its code with
/// Webwork's carriers, plus [carriers] of its own and [usedIds] built from
/// data.
AuthCoverageReport checkWebworkAuthCoverage(
  String packageName, {
  String packageRoot = '.',
  List<TextIdCarrier> carriers = const [],
  Iterable<String> usedIds = const [],
}) => checkAuthCoverage(
  packageName,
  packageRoot: packageRoot,
  carriers: [...webworkAuthCarriers, ...carriers],
  usedIds: usedIds,
);

/// Fails naming every finding unless [checkWebworkAuthCoverage] is clean:
/// the one call of a package's `test/auth_coverage_test.dart`.
void expectWebworkAuthCoverage(
  String packageName, {
  String packageRoot = '.',
  List<TextIdCarrier> carriers = const [],
  Iterable<String> usedIds = const [],
}) => expectAuthCoverage(
  packageName,
  packageRoot: packageRoot,
  carriers: [...webworkAuthCarriers, ...carriers],
  usedIds: usedIds,
);
