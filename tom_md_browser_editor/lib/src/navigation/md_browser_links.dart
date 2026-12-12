// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// What a link of a shown document leads to, and the history of the
/// documents visited with where the reader was in each.
library;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// What following a link does.
enum MdLinkAction {
  /// Scroll to [MdBrowserLink.anchor] in the document shown.
  scrollToAnchor,

  /// Show the Markdown document [MdBrowserLink.path] (at its anchor).
  openDocument,

  /// Hand the link to the host: a file for an editor ([MdBrowserLink.path],
  /// at [MdBrowserLink.line] for `#L20`), or a typed reference (`issue:`,
  /// `todo:`, ...; [MdBrowserLink.reference]).
  openOther,

  /// Open the URL outside ([MdBrowserLink.href]).
  openExternal,

  /// The link leads nowhere ([MdBrowserLink.problem]).
  error,
}

/// Why a link leads nowhere.
enum MdLinkProblem {
  /// It is empty.
  empty,

  /// It is relative and the document shown has no path to resolve it from.
  noDocumentPath,

  /// The document it leads to could not be read ([MdBrowserLink.detail]).
  unreadable,
}

/// A resolved link.
@immutable
class MdBrowserLink {
  /// A link written [href] that does [action].
  const MdBrowserLink(
    this.action,
    this.href, {
    this.path,
    this.anchor,
    this.line,
    this.reference,
    this.problem,
    this.detail,
  });

  /// What following it does.
  final MdLinkAction action;

  /// The link as written.
  final String href;

  /// The file it leads to (resolved against the document's folder).
  final String? path;

  /// The anchor, without `#`.
  final String? anchor;

  /// The 1-based line of `#L20`.
  final int? line;

  /// A typed reference's prefix and identifier, `issue:42`.
  final String? reference;

  /// Why it leads nowhere.
  final MdLinkProblem? problem;

  /// What reading the document answered, for [MdLinkProblem.unreadable].
  final String? detail;

  @override
  String toString() =>
      'MdBrowserLink(${action.name}, $href → ${path ?? anchor ?? reference ?? ''})';
}

/// Resolves links the way the MD Browser does: URLs go outside, `#anchor`
/// stays in the document, a typed reference goes to the host, a path is
/// resolved against the document's folder (then [root]); a Markdown file is
/// shown here, any other file goes to the host. Whether a file exists is
/// for the host's loader to say.
class MdBrowserLinkResolver {
  /// A resolver of [pathContext] paths (default POSIX), relative paths
  /// without a document resolved against [root].
  MdBrowserLinkResolver({
    p.Context? pathContext,
    this.root,
    this.referencePrefixes = const [
      'issue:',
      'todo:',
      'trail:',
      'quest:',
      'test:',
    ],
  }) : _path = pathContext ?? p.posix;

  final p.Context _path;

  /// Where a relative link of a document without a path resolves.
  final String? root;

  /// The typed-reference prefixes handed to the host.
  final List<String> referencePrefixes;

  static final _external = RegExp(
    r'^(https?:|mailto:|tel:)',
    caseSensitive: false,
  );
  static final _lineAnchor = RegExp(r'^L(\d+)', caseSensitive: false);

  /// What following [href] from the document at [from] does.
  MdBrowserLink resolve(String href, {String? from}) {
    final link = href.trim();
    if (link.isEmpty) {
      return MdBrowserLink(
        MdLinkAction.error,
        href,
        problem: MdLinkProblem.empty,
      );
    }
    if (_external.hasMatch(link)) {
      return MdBrowserLink(MdLinkAction.openExternal, link);
    }
    if (link.startsWith('#')) {
      return MdBrowserLink(
        MdLinkAction.scrollToAnchor,
        link,
        anchor: Uri.decodeComponent(link.substring(1)),
      );
    }
    final lower = link.toLowerCase();
    for (final prefix in referencePrefixes) {
      if (lower.startsWith(prefix)) {
        return MdBrowserLink(MdLinkAction.openOther, link, reference: link);
      }
    }
    final hash = link.indexOf('#');
    var part = hash >= 0 ? link.substring(0, hash) : link;
    final anchor = hash >= 0 ? link.substring(hash + 1) : null;
    if (part.startsWith('file://')) part = Uri.parse(part).path;
    part = Uri.decodeComponent(part);
    final String path;
    if (_path.isAbsolute(part)) {
      path = _path.normalize(part);
    } else if (from != null) {
      path = _path.normalize(_path.join(_path.dirname(from), part));
    } else if (root != null) {
      path = _path.normalize(_path.join(root!, part));
    } else {
      return MdBrowserLink(
        MdLinkAction.error,
        link,
        problem: MdLinkProblem.noDocumentPath,
      );
    }
    if (path.toLowerCase().endsWith('.md')) {
      return MdBrowserLink(
        MdLinkAction.openDocument,
        link,
        path: path,
        anchor: anchor,
      );
    }
    final line = anchor == null ? null : _lineAnchor.firstMatch(anchor);
    return MdBrowserLink(
      MdLinkAction.openOther,
      link,
      path: path,
      anchor: anchor,
      line: line == null ? null : int.parse(line.group(1)!),
    );
  }
}

/// Where the reader was in a document: the line of the block at the top of
/// the view and how far that block was scrolled past, plus the raw scroll
/// offset for when the block is gone. A line survives the document being
/// rendered again; an offset alone does not.
@immutable
class MdBrowserReadingPosition {
  /// The position at [line] ([delta] into its block), or at [scrollOffset].
  const MdBrowserReadingPosition({
    this.line,
    this.delta = 0,
    this.scrollOffset = 0,
    this.heading,
  });

  /// The top block's first line, or null.
  final int? line;

  /// How far the top block was scrolled past the view's top.
  final double delta;

  /// The scroll offset.
  final double scrollOffset;

  /// The line of the heading being read, or null.
  final int? heading;

  @override
  String toString() =>
      'MdBrowserReadingPosition(line $line +$delta, @$scrollOffset)';
}

/// One visited document.
class MdBrowserHistoryEntry {
  /// The document at [path].
  MdBrowserHistoryEntry(this.path, {this.position});

  /// Its path.
  final String path;

  /// Where the reader was when they left it.
  MdBrowserReadingPosition? position;
}

/// The documents visited, with where the reader was in each, so going back
/// returns there.
class MdBrowserHistory {
  /// A history of at most [maxEntries] documents.
  MdBrowserHistory({this.maxEntries = 100});

  /// The most entries kept; the oldest go first.
  final int maxEntries;

  final _entries = <MdBrowserHistoryEntry>[];
  var _index = -1;

  /// Whether there is a document before the current one.
  bool get canGoBack => _index > 0;

  /// Whether there is one after it.
  bool get canGoForward => _index < _entries.length - 1;

  /// The current entry, or null.
  MdBrowserHistoryEntry? get current => _index < 0 ? null : _entries[_index];

  /// A new document; the entries after the current one are dropped.
  void push(MdBrowserHistoryEntry entry) {
    _entries.removeRange(_index + 1, _entries.length);
    _entries.add(entry);
    if (_entries.length > maxEntries) _entries.removeAt(0);
    _index = _entries.length - 1;
  }

  /// The previous entry (made current), or null.
  MdBrowserHistoryEntry? goBack() => canGoBack ? _entries[--_index] : null;

  /// The next entry (made current), or null.
  MdBrowserHistoryEntry? goForward() =>
      canGoForward ? _entries[++_index] : null;

  /// Back where [step] moved from, when showing its entry failed.
  void undo(int step) => _index -= step;
}
