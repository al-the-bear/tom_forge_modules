// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The MD Browser as a Flutter component: [MdBrowserView] shows the document
/// of a [MdBrowserController] — Markdown with mermaid and math, and the
/// review notation, rendered natively — and the controller is the
/// navigation API (reveal, reading position, changed, back and forward,
/// live mode).
library;

export 'src/editing/md_browser_editing.dart';
export 'src/editing/md_browser_store.dart';
export 'src/editing/md_release_writing.dart';
export 'src/editing/md_inline_comments.dart'
    show
        MdInlineThread,
        MdInlineReply,
        MdInlineRefusal,
        mdInlineThreads,
        mdInlineToken;
export 'src/editing/md_review_text.dart'
    show MdLineEdit, MdEditRefusal, applyMdLineEdit;
export 'src/editing/md_team_review.dart';
export 'src/editing/md_team_review_text.dart'
    show
        MdConflict,
        MdConflictAlternative,
        MdConflictChoice,
        MdIndividualAnswer,
        MdConflictEdit,
        mdbConflictAt,
        mdbConflictEdit,
        mdbDecisionLineEdit,
        mdbIndividualAnswers,
        mdbMostChosen,
        mdbOpenSummary;
export 'src/editing/md_tracked_text.dart'
    show MdTrackedText, MdTrackKind, MdTrackRun;
export 'src/md_browser_controller.dart' hide MdBrowserControllerView;
export 'src/md_browser_texts.dart';
export 'src/md_browser_trail.dart';
export 'src/mermaid/mermaid_model.dart';
export 'src/mermaid/mermaid_parser.dart' show parseMermaid;
export 'src/mermaid/mermaid_view.dart';
export 'src/model/md_browser_document.dart';
export 'src/model/md_browser_syntaxes.dart' show MdAttribution;
export 'src/model/md_browser_target.dart';
export 'src/model/md_review_round.dart';
export 'src/model/md_search_highlight.dart';
export 'src/navigation/md_browser_links.dart';
export 'src/view/md_block_renderer.dart'
    show MdBrowserImageBuilder, MdRenderLog;
export 'src/view/md_browser_style.dart';
export 'src/view/md_browser_toolbar.dart';
export 'src/view/md_browser_view.dart';
export 'src/view/md_team_review_bar.dart';
export 'src/view/md_tracked_field.dart';
