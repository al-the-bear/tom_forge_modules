// A fixture of the shared carriers: every way Webwork's code names a text
// or an element, and the calls whose literals are no user text. Only read
// as source, never compiled.
const saved = ForgeText.id('save.doneMessage.text', params: {'name': 'x'});
final failure = WebworkUserException(
  ForgeText.id('save.failedMessage.text'),
  'save refused: the developer message',
);
final file = ForgeText.literal('notes.webwork');
final hint = textScope.text('save.hintMessage.text');
final count = texts.count('save.countMessage', 3);
final grade = textScope.auth('save.saveButton');
final button = TomTextButton(tomId: 'save.saveButton');
final logged = TomDiagnosticEvent(operation: 'save', message: 'saved fine');
