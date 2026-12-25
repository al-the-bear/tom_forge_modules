# Changelog

## Unreleased

- **The terminal is no longer hosted as a legacy Material widget.** The xterm
  fork (4.0.0+tom.2) is built on `material_ui`, so `TomTerminalView` shows
  `xterm.TerminalView` directly; the dependency on `tom_ui_support` is gone.
- **The exit message in the package's resource file**
  (`lib/resources/tom_terminal_view_en.json`): `TomTerminalSession` reads it
  through Tom Core's `TomTexts` (`tom_core_kernel`, a new dependency), by
  default in the scope it is constructed in (`texts:` names another).

## 0.1.0

- `TomTerminalSession`: a shell in a pseudo-terminal (`flutter_pty`) with the
  xterm terminal model it writes into; `TomTerminalOptions` (shell,
  arguments, working directory, environment, size, scrollback, exit
  message), `output`, `title`, `exitCode`, `write`, `sendText`, `clear`,
  `text`, `close`, and `onExit` / `onTitleChange`. `TomTerminalProcess` is
  the process it talks to (`TomPtyProcess` by default; a test gives its own).
- `TomTerminalView`: the widget that shows a session (the `xterm` fork's
  view) and forwards the keys to it; `TomTerminalStyle` (font family and
  size) and `TomTerminalColors` (text, background, cursor, selection, the 16
  ANSI colours).
