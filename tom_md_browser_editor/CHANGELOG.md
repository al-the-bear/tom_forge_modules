# Changelog

## 0.4.0

- Edit mode and track changes: a text block edited in place; with track
  changes on every typed change is shown as typed (added underlined, removed
  struck through, in the author's review colour) and written as marks
  through the runtime's `markChangeText`, signed by the author — typing on
  in one's own mark updates it, a change inside another author's mark stands
  beside it, code is never marked. On by default when reviewing (`reviewing`,
  or a document holding review marks), remembered per document by the host
  (`MdBrowserTrackingMemory`); the changes are decided singly, by author or
  all.

## 0.3.0

- Inline comments: a selected passage (mouse, keyboard, touch; Ctrl+Alt+M)
  is commented as a commented highlight with its attribution token,
  answered with comment marks after it, resolved by quoting its passage
  (`| resolved`), opened again and removed; shown with a numbered badge and
  a card in the margin (below the paragraph when narrow). A selection
  crossing paragraphs is cut to one with a notice; code refuses a comment.

## 0.2.0

- Editing as the MD Browser page edits, through a host store
  (`MdBrowserStore`) with guarded line edits: answers and options,
  proposed answers, comment paragraphs, inline marks one by one, by member
  and all (through `tom_som_dart_runtime`); the review team from a review's
  `review.yaml`, a round's `round.yaml` or a SOM document; the page's member colours.

## 0.1.0

- The MD Browser component: Markdown with mermaid (drawn in Dart) and math,
  the review notation rendered natively, link navigation with back and
  forward to the reading position, live mode, and the navigation API
  (`reveal`, `readingPosition`, `changed`) for an outline and a review-item
  list.
