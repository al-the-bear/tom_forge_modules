// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause
//
// The review rounds of test/fixtures/md_browser_edits/ replayed through the
// VS Code extension's MD Browser: its page (media/markdownBrowser, its real
// scripts) runs in a JSDOM, each step of `<name>.steps.json` is done there as
// a user does it (the answer button and its editor, an option, the proposal
// buttons, a block's comment button, a comment's own buttons, a mark's
// buttons, the Team popup, Accept all / Reject all, a conflict's choices,
// Rewrite… and Keep open…, a team answer as prefilled), and the message the page
// posts is applied with the extension host's own functions
// (applyMdLineEdit, reviewMarkEdit, decideAuthorChanges, decideAllChanges
// from its compiled `out/`); the file is then sent to the page again, as the
// host does. A scenario with a `release` (its `changeItems`) is a document
// of a release in work: the host writes through the release's writer, as
// `releaseTextWriterFor` makes it (the runtime's SpecChangeWriter over the
// change items and the author) — an edit through `releaseLineEdit`, a mark
// through `reviewMarkEdit` with the writer, accept all and by author through
// `decideChangesInRelease`. A step `editBlock` edits a paragraph with the
// page's edit button in edit mode. The file after every step goes into `<name>.replay.json`
// (`outcome`: written, unchanged — the page sent nothing, or its write
// changed nothing —, or refused, the
// file then shown again). The component replays the same steps and must
// write the same bytes (test/edits_replay_equivalence_test.dart).
//
// The clock is fixed (2026-11-20T08:30Z in Europe/Berlin) for the page and
// the runtime alike; the replay records the change time it gives.
//
// Run from the package root after the extension's `npm install` and
// `npm run compile`:
//   node tool/md_browser_edit_replay.cjs ../../vscode/tom_vscode_extension

'use strict';

process.env.TZ = 'Europe/Berlin';
const FIXED = Date.UTC(2026, 10, 20, 8, 30);
const RealDate = Date;
class FixedDate extends RealDate {
    constructor(...args) { if (args.length === 0) { super(FIXED); } else { super(...args); } }
    static now() { return FIXED; }
}
global.Date = FixedDate;

const fs = require('fs');
const path = require('path');

const extension = path.resolve(process.argv[2] || '../../vscode/tom_vscode_extension');
const fixtures = path.resolve(process.argv[3] || 'test/fixtures/md_browser_edits');
const { JSDOM } = require(path.join(extension, 'node_modules', 'jsdom'));
const out = (file) => require(path.join(extension, 'out', file));
const { transformMarkdown } = out('utils/markdownHeadings.js');
const { applyMdLineEdit } = out('utils/markdownBrowserEdits.js');
const { reviewMarkEdit, decideAuthorChanges, decideAllChanges, decideChangesInRelease, releaseLineEdit } = out('services/review-marks.js');
const { SpecChangeContext, SpecChangeWriter } = require(path.join(extension, 'node_modules', 'tom_som_typescript_runtime'));
const { roundTeamFor } = out('services/review-team.js');

const media = (file) => fs.readFileSync(path.join(extension, 'media', file), 'utf-8');
const MARKED = fs.readFileSync(path.join(extension, 'node_modules', 'marked', 'lib', 'marked.umd.js'), 'utf-8');

function page(posted) {
    const html = media('markdownBrowser/index.html');
    const body = html.split('<body>')[1].split('<script')[0].replace(/\{\{[a-zA-Z]+\}\}/g, '');
    const dom = new JSDOM(`<!DOCTYPE html><head></head><body>${body}</body>`, { runScripts: 'outside-only', pretendToBeVisual: true });
    const window = dom.window;
    // The page's clock: the same fixed instant.
    window.eval(`(function(){ var R = Date; var F = ${FIXED};
        function D() { return arguments.length === 0 ? new R(F) : new (Function.prototype.bind.apply(R, [null].concat([].slice.call(arguments))))(); }
        D.prototype = R.prototype; D.now = function(){ return F; }; D.UTC = R.UTC; D.parse = R.parse; window.Date = D; })();`);
    window.acquireVsCodeApi = () => ({ postMessage: (m) => posted.push(m), setState: () => undefined, getState: () => undefined });
    window.eval(MARKED);
    window.eval(media('shared/mdOverlay.js'));
    window.eval(media('shared/mdQuestions.js'));
    window.eval(media('markdownBrowser/blocks.js'));
    window.eval(media('markdownBrowser/teamReview.js'));
    window.eval(media('markdownBrowser/main.js'));
    return window;
}

const send = (window, msg) => window.dispatchEvent(new window.MessageEvent('message', { data: msg }));

/** The block element of the page whose text contains `snippet` (comment blocks only when `comment`). */
function blockWith(window, snippet, comment) {
    return [...window.document.querySelectorAll('.mdb-block')].find((b) =>
        b.textContent.includes(snippet) && (comment ? !!b.querySelector('.mdb-comment-block') || b.classList.contains('mdb-comment-block') : true));
}

function editor(window) {
    const boxes = window.document.querySelectorAll('.mdb-editor');
    return boxes[boxes.length - 1];
}

function saveEditor(window, value, change) {
    const box = editor(window);
    if (!box) { throw new Error('no editor opened'); }
    const area = box.querySelector('textarea');
    area.value = change ? change(area.value) : value;
    box.querySelector('.mdb-editor-bar .mdb-editor-btn').click();
}

function answerButton(window, id) {
    return [...window.document.querySelectorAll('.mdb-answer-btn')].find((b) => {
        const block = b.closest('.mdb-block');
        return block && block.textContent.includes(`❓ ${id}`) && !(b.previousElementSibling && b.previousElementSibling.dataset.members);
    });
}

/** Does one step on the page. */
function act(window, step) {
    const doc = window.document;
    if (step.answer) {
        const btn = answerButton(window, step.answer);
        btn.__mdbOpenAnswer();
        saveEditor(window, step.text);
    } else if (step.option) {
        const btn = answerButton(window, step.option);
        btn.dispatchEvent(new window.MouseEvent('mouseenter'));
        [...doc.querySelectorAll('.mdb-options-pop .mdb-option')]
            .find((o) => o.textContent.startsWith(`(${step.letter}) `)).click();
    } else if (step.proposal) {
        const block = [...doc.querySelectorAll('.mdb-block')].find((b) => b.textContent.includes(`❓ ${step.proposal}`));
        block.querySelector(`.mdb-proposal-${step.action}`).click();
        if (step.action === 'edit') { saveEditor(window, step.text); }
    } else if (step.addComment) {
        const block = blockWith(window, step.addComment);
        block.querySelector('.mdb-comment-btn').click();
        saveEditor(window, null, (head) => head + step.text);
    } else if (step.editComment) {
        const block = [...doc.querySelectorAll('.mdb-comment-block')].find((b) => b.textContent.includes(step.editComment));
        block.querySelector('.mdb-comment-edit-btn').click();
        let emptied = false;
        saveEditor(window, null, (v) => {
            const next = v.replace(step.replace[0], step.replace[1]);
            emptied = next.replace(/^\s*⬆️?\s*\*\*C-\d+\*\*\s*(\([^()]*\))?\s*:?/, '').trim() === '';
            return next;
        });
        // An empty comment is removed after a second Save, as the page asks.
        if (emptied) { editor(window).querySelector('.mdb-editor-bar .mdb-editor-btn').click(); }
    } else if (step.removeComment) {
        const block = [...doc.querySelectorAll('.mdb-comment-block')].find((b) => b.textContent.includes(step.removeComment));
        (block.closest('.mdb-block') || block).querySelector('.mdb-comment-remove-btn').click();
    } else if (step.mark) {
        const span = [...doc.querySelectorAll('.mdb-rm')].find((s) => (s.dataset.raw || '').includes(step.mark));
        const button = span.querySelector(`:scope > .mdb-rm-actions .mdb-rm-${step.do === 'comment' ? 'comment' : step.do === 'edit' ? 'edit' : step.do}`);
        button.click();
        if (step.do === 'comment' || step.do === 'edit') { saveEditor(window, step.text); }
    } else if (step.author) {
        doc.getElementById('teamBtn').click();
        doc.querySelector(`#teamPop button[data-team-author="${step.author}"][data-team-decide="${step.do}"]`).click();
    } else if (step.conflict) {
        // A conflict block's bar: a choice, then Decide; Rewrite… and Keep open… open an editor.
        const box = [...doc.querySelectorAll('.mdb-conflict')].find((b) => b.textContent.includes(`${step.conflict} —`));
        if (step.choose) { box.querySelector(`.mdb-conflict-choice[data-choice="${step.choose}"]`).click(); }
        if (typeof step.rewrite === 'string') {
            box.querySelector('.mdb-conflict-rewrite').click();
            saveEditor(window, step.rewrite);
        } else if (step.keepOpen) {
            box.querySelector('.mdb-conflict-open').click();
            saveEditor(window, null, (v) => v);
        } else {
            box.querySelector('.mdb-conflict-decide').click();
        }
    } else if (step.teamAnswer) {
        // The team answer's editor, opened with what it is prefilled with, saved as it is.
        answerButton(window, step.teamAnswer).click();
        saveEditor(window, null, (v) => v);
    } else if (step.keepOpen) {
        const block = [...doc.querySelectorAll('.mdb-block')].find((b) => b.textContent.includes(`❓ ${step.keepOpen}`));
        block.querySelector('.mdb-keep-open-btn').click();
        saveEditor(window, null, (v) => v);
    } else if (step.all) {
        doc.getElementById(step.all === 'reject' ? 'rejectAllBtn' : 'acceptAllBtn').click();
    } else if (step.editBlock) {
        // Edit mode, the paragraph's edit button, its editor saved with the change.
        const edit = doc.getElementById('editModeBtn');
        edit.click();
        const block = blockWith(window, step.editBlock);
        block.querySelector('.mdb-edit-btn').click();
        saveEditor(window, null, (v) => v.replace(step.replace[0], step.replace[1]));
        edit.click();
    } else {
        throw new Error(`unknown step ${JSON.stringify(step)}`);
    }
}

/**
 * The host's answer to the page's message: the file's new text, or null when refused. `writerFor`: the release's
 * writer in a release in work (the markdownBrowser handler's `_releaseWriterFor`), else undefined.
 */
function apply(text, msg, writerFor) {
    switch (msg.type) {
        case 'applyEdit': {
            let replacement = String(msg.replacement ?? '');
            if (writerFor) {
                const marked = releaseLineEdit(text, { startLine: Number(msg.startLine), endLine: Number(msg.endLine), expected: String(msg.expected ?? ''), replacement }, writerFor);
                if (!marked.ok) { return null; }
                replacement = marked.text;
            }
            const r = applyMdLineEdit(text, { ...msg, replacement });
            return r.ok ? r.text : null;
        }
        case 'reviewMark': {
            const r = reviewMarkEdit(text, {
                startLine: Number(msg.startLine), endLine: Number(msg.endLine), expected: String(msg.expected ?? ''),
                markup: String(msg.markup ?? ''), occurrence: Number(msg.occurrence) || 0, decision: msg.decision,
                ...(typeof msg.text === 'string' ? { text: msg.text } : {}),
            }, writerFor);
            return r.ok ? r.text : null;
        }
        case 'reviewAuthorChanges': {
            const decision = msg.decision === 'reject' ? 'reject' : 'accept';
            return (writerFor ? decideChangesInRelease(text, decision, writerFor, msg.author) : decideAuthorChanges(text, msg.author, decision)).text;
        }
        case 'reviewAllChanges': {
            const decision = msg.decision === 'reject' ? 'reject' : 'accept';
            return (writerFor ? decideChangesInRelease(text, decision, writerFor) : decideAllChanges(text, decision)).text;
        }
        default: throw new Error(`not a text-changing message: ${msg.type}`);
    }
}

/** The release's writer of a scenario in a release in work, as `releaseTextWriterFor` makes it; else undefined. */
function releaseWriterFor(scenario) {
    if (!scenario.release) { return undefined; }
    return (document) => new SpecChangeWriter(document, new SpecChangeContext(scenario.release.changeItems, { author: scenario.author || null }), {});
}

const CHANGING = new Set(['applyEdit', 'reviewMark', 'reviewAuthorChanges', 'reviewAllChanges']);

for (const file of fs.readdirSync(fixtures).filter((f) => f.endsWith('.steps.json')).sort()) {
    const name = file.replace(/\.steps\.json$/, '');
    const scenario = JSON.parse(fs.readFileSync(path.join(fixtures, file), 'utf-8'));
    const docPath = path.join(fixtures, scenario.document);
    let text = fs.readFileSync(docPath, 'utf-8');
    const posted = [];
    const window = page(posted);
    const show = () => {
        send(window, { type: 'mdContent', content: transformMarkdown(text), filePath: docPath, relativePath: scenario.document, crlf: false, author: scenario.author || '' });
        const round = roundTeamFor(docPath);
        send(window, { type: 'reviewTeam', filePath: docPath, members: round ? round.members : [] });
    };
    show();
    const steps = [];
    for (const step of scenario.steps) {
        if (step.external) {
            // The file changes elsewhere; the page is not told.
            text = text.replace(step.external[0], step.external[1]);
            steps.push({ outcome: 'external', text });
            continue;
        }
        posted.length = 0;
        act(window, step);
        const msg = posted.find((m) => CHANGING.has(m.type));
        if (!msg) {
            steps.push({ outcome: 'unchanged', text });
            show();
            continue;
        }
        const next = apply(text, msg, releaseWriterFor(scenario));
        if (next === null) {
            steps.push({ outcome: 'refused', text });
        } else {
            // A write that changes nothing (Accept all with no change left) is no change.
            steps.push({ outcome: next === text ? 'unchanged' : 'written', text: next });
            text = next;
        }
        // The host answers the page, then sends the file again.
        send(window, msg.type === 'applyEdit'
            ? { type: 'editResult', ok: next !== null, editId: msg.editId, ...(next === null ? { error: 'The file changed since it was shown here.' } : {}) }
            : { type: 'actionDone' });
        // A refused edit leaves its editor open with the reason: the user discards it.
        for (const box of window.document.querySelectorAll('.mdb-editor')) {
            const buttons = box.querySelectorAll('.mdb-editor-bar .mdb-editor-btn');
            if (buttons[1]) { buttons[1].click(); }
        }
        show();
    }
    const replay = {
        clock: window.eval('mdbReviewTime()'), team: (roundTeamFor(docPath) || { members: [] }).members,
        ...(scenario.release ? { release: scenario.release } : {}), steps,
    };
    fs.writeFileSync(path.join(fixtures, `${name}.replay.json`), JSON.stringify(replay, null, 2) + '\n');
    console.log(`${name}: ${steps.map((s) => s.outcome).join(', ')}`);
    window.close();
}
