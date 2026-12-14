// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause
//
// The inline comments of test/fixtures/md_inline_comments/ checked against
// the VS Code extension:
//
// - page.json: for each comment the component added (trace.json: the
//   document before, the passage, the comment, the author, the time), what
//   the MD Browser page writes for the same passage — its own
//   mdbLocateSelection, mdbSelectionMark and mdbOwnToken (media/
//   markdownBrowser/blocks.js);
// - expected.ts.json: expected.md read by the TypeScript runtime
//   (tom_som_typescript_runtime's listMarks: kind, comment, authors, time).
//
// test/inline_comments_notation_test.dart compares the component with both.
// Run from the package root:
//   node tool/md_inline_comments_readback.cjs ../../vscode/tom_vscode_extension

'use strict';

const fs = require('fs');
const path = require('path');
const vm = require('vm');

const extension = path.resolve(process.argv[2] || '../../vscode/tom_vscode_extension');
const dir = path.resolve(process.argv[3] || 'test/fixtures/md_inline_comments');
const runtime = require(path.join(extension, 'node_modules', 'tom_som_typescript_runtime'));

// The page's pure functions, as the page loads them (a classic script).
const context = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(extension, 'media', 'markdownBrowser', 'blocks.js'), 'utf-8'), context);
const { mdbLocateSelection, mdbSelectionMark, mdbOwnToken } = context;

const trace = JSON.parse(fs.readFileSync(path.join(dir, 'trace.json'), 'utf-8'));
const adds = trace.map((t) => {
    const range = mdbLocateSelection(t.before, t.passage, '', '', 0, 1);
    if (range.error) { throw new Error(`step ${t.step}: ${range.error}`); }
    const written = mdbSelectionMark(t.before, range, 'comment', t.comment, mdbOwnToken(t.author, t.time));
    if (written.error) { throw new Error(`step ${t.step}: ${written.error}`); }
    return { step: t.step, text: written.text };
});
fs.writeFileSync(path.join(dir, 'page.json'), JSON.stringify({ adds }, null, 2) + '\n');

const doc = new runtime.SpecDocument();
doc.setContent('t', fs.readFileSync(path.join(dir, 'expected.md'), 'utf-8'));
const marks = new runtime.SpecReviewAnnotations(doc).listMarks()
    .map((m) => [m.markKind, m.comment ?? null, m.authors, m.changedAt ?? null]);
fs.writeFileSync(path.join(dir, 'expected.ts.json'), JSON.stringify({ marks }, null, 2) + '\n');
console.log(`page: ${adds.length} comments; TypeScript runtime: ${marks.length} marks`);
