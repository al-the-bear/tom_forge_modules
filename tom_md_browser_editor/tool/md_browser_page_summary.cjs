// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause
//
// What the VS Code extension's MD Browser page shows for each fixture
// document (the component's own and the shared ones shared_documents.json
// names): the page (media/markdownBrowser, its real scripts) runs in a
// JSDOM as the extension's own DOM tests run it, is sent the fixture as the
// host's `mdContent` message (and its review team, from `<name>.team.json`),
// and what it rendered is read from the DOM and written as
// `<name>.page.json` beside the fixture. The component's tests compare their
// own rendering with these files (test/fixtures_page_equivalence_test.dart).
//
// Run from the package root after the extension's `npm install`:
//   node tool/md_browser_page_summary.cjs ../../vscode/tom_vscode_extension
//
// The page's math is not rendered (it has none) and mermaid.js is not loaded
// in a JSDOM: a diagram counts as its fence.

'use strict';

const fs = require('fs');
const path = require('path');

const extension = path.resolve(process.argv[2] || '../../vscode/tom_vscode_extension');
const fixtures = path.resolve(process.argv[3] || 'test/fixtures/md_browser');
const { JSDOM } = require(path.join(extension, 'node_modules', 'jsdom'));

const media = (file) => fs.readFileSync(path.join(extension, 'media', file), 'utf-8');
// The host's rewrite of the headings (their id badges, levels, full ids),
// as the VS Code host sends every document (markdownBrowser-handler.ts).
const { transformMarkdown } = require(path.join(extension, 'out', 'utils', 'markdownHeadings.js'));
const MARKED = fs.readFileSync(path.join(extension, 'node_modules', 'marked', 'lib', 'marked.umd.js'), 'utf-8');

function page() {
    const html = media('markdownBrowser/index.html');
    const body = html.split('<body>')[1].split('<script')[0].replace(/\{\{[a-zA-Z]+\}\}/g, '');
    const dom = new JSDOM(`<!DOCTYPE html><head></head><body>${body}</body>`, { runScripts: 'outside-only', pretendToBeVisual: true });
    const window = dom.window;
    window.acquireVsCodeApi = () => ({ postMessage: () => undefined, setState: () => undefined, getState: () => undefined });
    window.eval(MARKED);
    window.eval(media('shared/mdOverlay.js'));
    window.eval(media('shared/mdQuestions.js'));
    window.eval(media('markdownBrowser/blocks.js'));
    window.eval(media('markdownBrowser/teamReview.js'));
    window.eval(media('markdownBrowser/main.js'));
    return window;
}

const send = (window, msg) => window.dispatchEvent(new window.MessageEvent('message', { data: msg }));

/** The kind of a mark from its markup. */
function markKind(raw) {
    if (raw.startsWith('{++')) { return 'insertion'; }
    if (raw.startsWith('{--')) { return 'deletion'; }
    if (raw.startsWith('{~~')) { return 'substitution'; }
    if (raw.startsWith('{==')) { return 'highlight'; }
    return 'comment';
}

function summarize(window) {
    const root = window.document.getElementById('contentArea');
    const all = (sel) => [...root.querySelectorAll(sel)];
    const text = (el) => el.textContent.replace(/\s+/g, ' ').trim();
    const answerButtons = all('.mdb-answer-btn').filter((b) => {
        const strong = b.previousElementSibling;
        return !(strong && strong.dataset && strong.dataset.members);
    });
    return {
        headings: all('h1, h2, h3, h4, h5, h6').map((h) => [Number(h.tagName[1]), text(h)]),
        headingIds: all('.md-heading-id').map(text),
        marks: all('.mdb-rm').filter((m) => !m.parentElement.closest('.mdb-rm')).map((m) => markKind(m.dataset.raw || '')),
        questions: answerButtons.length,
        openQuestions: answerButtons.filter((b) => b.dataset.unanswered === '1').length,
        comments: all('.mdb-comment-block').map((c) => (text(c).match(/C-\d+/) || [null])[0]),
        conflicts: all('.mdb-conflict').length,
        proposals: all('.mdb-proposal-accept').length,
        chips: all('.mdb-chip').map(text).sort(),
        mermaid: all('code.language-mermaid, .mermaid').length,
        code: all('pre > code').filter((c) => !c.classList.contains('language-mermaid')).length,
        tables: all('table').filter((t) => !t.classList.contains('mdb-form-table')).length,
        links: all('a[href]').map((a) => a.getAttribute('href')).filter((h) => !h.startsWith('javascript:')),
        tasks: all('input[type=checkbox]').length,
    };
}

// The fixtures: the component's own `<name>.md`, and the documents of the
// page's shared fixture set (conformance/md_browser/documents/) that
// shared_documents.json names; each is shown as `<name>.md`.
const shared = JSON.parse(fs.readFileSync(path.join(fixtures, 'shared_documents.json'), 'utf-8'));
const sources = new Map(fs.readdirSync(fixtures).filter((f) => f.endsWith('.md')).map((f) => [f, path.join(fixtures, f)]));
for (const [name, document] of Object.entries(shared.documents)) {
    sources.set(`${name}.md`, path.resolve(fixtures, shared.sharedDocuments, document));
}

for (const file of [...sources.keys()].sort()) {
    const name = file.replace(/\.md$/, '');
    const window = page();
    const content = transformMarkdown(fs.readFileSync(sources.get(file), 'utf-8'));
    send(window, { type: 'mdContent', content, filePath: path.join('/fixtures', file), relativePath: file, crlf: false });
    const teamFile = path.join(fixtures, `${name}.team.json`);
    if (fs.existsSync(teamFile)) {
        send(window, { type: 'reviewTeam', filePath: path.join('/fixtures', file), members: JSON.parse(fs.readFileSync(teamFile, 'utf-8')) });
    }
    const summary = summarize(window);
    fs.writeFileSync(path.join(fixtures, `${name}.page.json`), JSON.stringify(summary, null, 2) + '\n');
    console.log(`${file}: ${summary.headings.length} headings, ${summary.marks.length} marks, ${summary.questions} questions`);
    window.close();
}
