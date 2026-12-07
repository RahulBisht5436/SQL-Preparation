'use strict';

(() => {
  const STORE = 'sqlLab.';
  const SCRATCH = 'scratch';
  const NUMERIC = /^-?\d+(\.\d+)?$/;

  const $ = (id) => document.getElementById(id);
  const els = {
    tree: $('tree'), editor: $('editor'), output: $('output'), status: $('db-status'),
    title: $('task-title'), prompt: $('task-prompt'), expected: $('task-expected'), order: $('task-order'),
    run: $('btn-run'), check: $('btn-check'), showExpected: $('btn-expected'), starter: $('btn-starter'),
    reset: $('btn-reset'), schemaBtn: $('btn-schema'), schemaPanel: $('schema-panel'), schemaTree: $('schema-tree'),
    exportBtn: $('btn-export'),
  };

  const state = { catalog: null, tasks: new Map(), current: SCRATCH, passed: loadPassed(), ready: false };

  // ---------- storage ----------
  function loadPassed() {
    try { return new Set(JSON.parse(localStorage.getItem(`${STORE}passed`) || '[]')); } catch { return new Set(); }
  }
  function savePassed() { localStorage.setItem(`${STORE}passed`, JSON.stringify([...state.passed])); }
  function draftKey(id) { return `${STORE}draft.${id}`; }
  function saveDraft() { localStorage.setItem(draftKey(state.current), els.editor.value); }

  // ---------- DOM helpers (textContent only: data is never parsed as HTML) ----------
  function el(tag, props = {}, children = []) {
    const node = document.createElement(tag);
    for (const [key, value] of Object.entries(props)) {
      if (key === 'class') node.className = value;
      else if (key === 'text') node.textContent = value;
      else if (key === 'dataset') Object.assign(node.dataset, value);
      else node.setAttribute(key, value);
    }
    for (const child of [].concat(children)) if (child) node.append(child);
    return node;
  }

  // Minimal inline markdown used in the exercise READMEs: `code`, **bold**, *italic*.
  function renderInline(target, text) {
    target.replaceChildren();
    for (const part of String(text || '').split(/(`[^`]+`|\*\*[^*]+\*\*|\*[^*]+\*)/)) {
      if (!part) continue;
      if (part.startsWith('`')) target.append(el('code', { text: part.slice(1, -1) }));
      else if (part.startsWith('**')) target.append(el('strong', { text: part.slice(2, -2) }));
      else if (part.startsWith('*') && part.length > 2) target.append(el('em', { text: part.slice(1, -1) }));
      else target.append(document.createTextNode(part));
    }
  }

  // ---------- API ----------
  async function api(path, body) {
    const options = body === undefined ? {} : {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
    };
    let response;
    try {
      response = await fetch(path, options);
    } catch {
      throw new Error('The lab server is not reachable. Is the lab container running?');
    }
    const data = await response.json().catch(() => ({}));
    if (!response.ok) throw new Error((data.error && data.error.message) || `Request failed (${response.status})`);
    return data;
  }

  async function busy(button, fn) {
    const buttons = [els.run, els.check, els.showExpected, els.reset];
    buttons.forEach((b) => { b.disabled = true; });
    try { await fn(); } catch (err) { showError({ message: err.message }); } finally {
      buttons.forEach((b) => { b.disabled = false; });
      if (button) button.focus({ preventScroll: true });
    }
  }

  // ---------- rendering ----------
  function renderTable(columns, rows) {
    const head = el('tr', {}, columns.map((c) => el('th', { text: c })));
    const body = rows.map((row) => el('tr', {}, row.map((value) => {
      if (value === null) return el('td', { class: 'null', text: 'NULL' });
      return el('td', { class: NUMERIC.test(value) ? 'num' : '', text: value });
    })));
    return el('div', { class: 'table-wrap' }, el('table', {}, [el('thead', {}, head), el('tbody', {}, body)]));
  }

  function renderResult(result, label) {
    const parts = [label || result.command || 'OK'];
    if (result.columns.length > 0) parts.push(`${result.rowCount ?? result.rows.length} row${result.rows.length === 1 ? '' : 's'}`);
    else if (result.rowCount !== null && result.rowCount !== undefined) parts.push(`${result.rowCount} row(s) affected`);
    if (result.truncated) parts.push(`showing first ${result.rows.length}`);
    const box = el('div', { class: 'result' }, el('div', { class: 'result-head', text: parts.join(' \u00b7 ') }));
    if (result.columns.length > 0) box.append(renderTable(result.columns, result.rows));
    return box;
  }

  function showError(error) {
    const box = el('div', { class: 'verdict verdict-error' }, [
      el('h3', { text: 'Error' }),
      el('p', { text: error.message }),
    ]);
    if (error.line) box.append(el('p', { class: 'small muted', text: `Line ${error.line}, column ${error.column}${error.code ? ` \u00b7 SQLSTATE ${error.code}` : ''}` }));
    if (error.detail) box.append(el('p', { class: 'small', text: `Detail: ${error.detail}` }));
    if (error.hint) box.append(el('p', { class: 'small', text: `Hint: ${error.hint}` }));
    els.output.replaceChildren(box);
  }

  function highlightError(error, offset) {
    if (!error || !error.position) return;
    const start = offset + error.position - 1;
    els.editor.focus();
    els.editor.setSelectionRange(start, Math.min(start + 1, els.editor.value.length));
  }

  // ---------- sidebar ----------
  function renderTree() {
    els.tree.replaceChildren();
    for (const week of state.catalog.weeks) {
      const ids = week.exercises.flatMap((e) => e.tasks.map((t) => t.id));
      const done = ids.filter((id) => state.passed.has(id)).length;
      const details = el('details', { class: 'week' }, el('summary', {}, [
        document.createTextNode(`Week ${week.id} - ${week.title}`),
        el('span', { class: 'week-progress', text: `${done}/${ids.length}` }),
      ]));
      details.open = state.current.startsWith(`${week.id}/`) || (state.current === SCRATCH && week === state.catalog.weeks[0]);
      for (const ex of week.exercises) {
        details.append(el('div', { class: 'exercise-title', text: `${ex.number}. ${ex.title}` }));
        details.append(el('div', { class: 'task-grid' }, ex.tasks.map((t) => el('button', {
          type: 'button',
          class: `task-link${state.passed.has(t.id) ? ' passed' : ''}${state.current === t.id ? ' active' : ''}`,
          dataset: { task: t.id },
          title: t.prompt.replace(/[`*]/g, ''),
          text: t.taskId,
        }))));
      }
      els.tree.append(details);
    }
    document.querySelector('.task-link.scratch').classList.toggle('active', state.current === SCRATCH);
  }

  function selectTask(id) {
    if (id !== SCRATCH && !state.tasks.has(id)) id = SCRATCH;
    if (state.ready) saveDraft();
    state.ready = true;
    state.current = id;
    const task = state.tasks.get(id);
    if (task) {
      els.title.textContent = `Week ${task.week} \u00b7 Task ${task.taskId}`;
      renderInline(els.prompt, task.prompt);
      els.expected.hidden = !task.expected;
      renderInline(els.expected, task.expected ? `Expected: ${task.expected}` : '');
      els.order.hidden = false;
      const graded = task.requiredColumns && task.requiredColumns.length > 0
        ? `Graded columns (matched by value, so any name or position works): ${task.requiredColumns.join(', ')}. `
        : '';
      els.order.textContent = graded + (task.orderBy.length > 0
        ? `Row order is checked by ${task.orderBy.join(', ')}.`
        : 'Row order is not checked.');
      els.starter.hidden = !task.starter;
    } else {
      els.title.textContent = 'Scratchpad';
      renderInline(els.prompt, 'Free practice against the ShopSphere database. Nothing here is graded. Open the Schema panel to see the tables.');
      els.expected.hidden = true;
      els.order.hidden = true;
      els.starter.hidden = true;
    }
    els.check.disabled = !task;
    els.showExpected.disabled = !task;
    const saved = localStorage.getItem(draftKey(id));
    els.editor.value = saved !== null ? saved
      : task ? (task.starter || `-- Task ${task.taskId}\n`) : 'SELECT * FROM departments;\n';
    if (location.hash.slice(1) !== id) history.replaceState(null, '', `#${id}`);
    renderTree();
    els.output.replaceChildren(el('p', { class: 'muted', text: 'Run your query, then Check answer.' }));
  }

  // ---------- actions ----------
  function runText() {
    const { selectionStart: s, selectionEnd: e, value } = els.editor;
    return s !== e ? { sql: value.slice(s, e), offset: s } : { sql: value, offset: 0 };
  }

  function doRun() {
    return busy(els.run, async () => {
      const { sql, offset } = runText();
      saveDraft();
      const data = await api('/api/run', { sql });
      if (!data.ok) { showError(data.error); highlightError(data.error, offset); return; }
      const nodes = data.results.map((r) => renderResult(r));
      nodes.push(el('p', { class: 'small muted', text: `${data.results.length} statement(s) in ${data.durationMs.toFixed(1)} ms` }));
      els.output.replaceChildren(...nodes);
    });
  }

  function doCheck() {
    const task = state.tasks.get(state.current);
    if (!task) return Promise.resolve();
    return busy(els.check, async () => {
      saveDraft();
      const verdict = await api('/api/check', { taskId: task.id, sql: els.editor.value });
      const titles = { pass: 'Correct', fail: 'Not quite', error: 'Your query failed' };
      const box = el('div', { class: `verdict verdict-${verdict.status}` }, [
        el('h3', { text: titles[verdict.status] }),
        el('p', { text: verdict.message }),
      ]);
      if (verdict.error && verdict.error.line) box.append(el('p', { class: 'small muted', text: `Line ${verdict.error.line}, column ${verdict.error.column}` }));
      if (verdict.error && verdict.error.hint) box.append(el('p', { class: 'small', text: `Hint: ${verdict.error.hint}` }));
      if (verdict.hint) box.append(el('p', { class: 'small', text: `Hint: ${verdict.hint}` }));
      for (const note of verdict.notes || []) box.append(el('p', { class: 'small muted', text: note }));
      els.output.replaceChildren(box);
      if (verdict.error) highlightError(verdict.error, 0);
      if (verdict.status === 'pass' && !state.passed.has(task.id)) {
        state.passed.add(task.id);
        savePassed();
        renderTree();
      }
    });
  }

  function doExpected() {
    const task = state.tasks.get(state.current);
    if (!task) return Promise.resolve();
    return busy(els.showExpected, async () => {
      const result = await api('/api/expected', { taskId: task.id });
      els.output.replaceChildren(
        el('p', { class: 'small muted', text: 'Reference result (computed live from the current data). Try to match it without opening the solution file.' }),
        renderResult(result, 'Expected'),
      );
    });
  }

  function doReset() {
    // eslint-disable-next-line no-alert
    if (!confirm('Restore the original ShopSphere data? Tables you created and data you changed will be lost.')) return Promise.resolve();
    return busy(els.reset, async () => {
      const data = await api('/api/reset', {});
      els.output.replaceChildren(el('div', { class: 'verdict verdict-pass' }, el('p', { text: data.message })));
      if (!els.schemaPanel.hidden) await loadSchema();
    });
  }

  function insertAtCursor(text) {
    const { selectionStart: s, selectionEnd: e, value } = els.editor;
    els.editor.value = value.slice(0, s) + text + value.slice(e);
    els.editor.focus();
    els.editor.setSelectionRange(s + text.length, s + text.length);
  }

  async function loadSchema() {
    const tables = await api('/api/schema');
    els.schemaTree.replaceChildren(...tables.map((t) => {
      const name = el('button', { type: 'button', class: 'schema-name', text: t.name });
      name.addEventListener('click', (ev) => { ev.preventDefault(); insertAtCursor(t.name); });
      return el('details', { class: 'schema-table' }, [
        el('summary', {}, name),
        el('ul', {}, t.columns.map((c) => {
          const col = el('button', { type: 'button', class: 'schema-name', text: c.name });
          col.addEventListener('click', () => insertAtCursor(c.name));
          return el('li', {}, [col, el('span', { class: 'schema-type', text: `${c.type}${c.nullable ? '' : ' not null'}` })]);
        })),
      ]);
    }));
  }

  function exportAnswers() {
    saveDraft();
    const week = state.current === SCRATCH ? state.catalog.weeks[0] : state.catalog.weeks.find((w) => state.current.startsWith(`${w.id}/`));
    if (!week) return;
    const lines = [`-- Week ${week.id} answers exported from the SQL Lab. Check with: lab check my-answers/week-${week.id}.sql`, ''];
    for (const ex of week.exercises) {
      for (const t of ex.tasks) {
        const draft = localStorage.getItem(draftKey(t.id));
        if (!draft || !draft.trim()) continue;
        lines.push(`-- @task ${t.taskId}`, draft.trim(), '');
      }
    }
    const url = URL.createObjectURL(new Blob([lines.join('\n')], { type: 'text/plain' }));
    const link = el('a', { href: url, download: `week-${week.id}.sql` });
    document.body.append(link);
    link.click();
    link.remove();
    URL.revokeObjectURL(url);
  }

  async function pollHealth() {
    try {
      const health = await api('/api/health');
      els.status.className = `status ${health.database ? 'status-ok' : 'status-down'}`;
      els.status.textContent = health.database ? 'database connected' : 'database unreachable';
    } catch {
      els.status.className = 'status status-down';
      els.status.textContent = 'lab server unreachable';
    }
  }

  // ---------- wiring ----------
  function wire() {
    els.run.addEventListener('click', doRun);
    els.check.addEventListener('click', doCheck);
    els.showExpected.addEventListener('click', doExpected);
    els.reset.addEventListener('click', doReset);
    els.exportBtn.addEventListener('click', exportAnswers);
    els.starter.addEventListener('click', () => {
      const task = state.tasks.get(state.current);
      if (task && task.starter) els.editor.value = task.starter;
    });
    els.schemaBtn.addEventListener('click', async () => {
      els.schemaPanel.hidden = !els.schemaPanel.hidden;
      els.schemaBtn.setAttribute('aria-expanded', String(!els.schemaPanel.hidden));
      if (!els.schemaPanel.hidden) await loadSchema().catch((err) => showError({ message: err.message }));
    });
    document.getElementById('sidebar').addEventListener('click', (ev) => {
      const button = ev.target.closest('[data-task]');
      if (button) selectTask(button.dataset.task);
    });
    els.editor.addEventListener('keydown', (ev) => {
      if ((ev.ctrlKey || ev.metaKey) && ev.key === 'Enter') {
        ev.preventDefault();
        if (ev.shiftKey) doCheck(); else doRun();
      } else if (ev.key === 'Tab' && !ev.ctrlKey && !ev.altKey) {
        ev.preventDefault();
        insertAtCursor('    ');
      }
    });
    els.editor.addEventListener('input', () => { if (state.ready) saveDraft(); });
    window.addEventListener('hashchange', () => selectTask(decodeURIComponent(location.hash.slice(1)) || SCRATCH));
  }

  async function init() {
    wire();
    pollHealth();
    setInterval(pollHealth, 10000);
    try {
      state.catalog = await api('/api/catalog');
    } catch (err) {
      els.tree.replaceChildren(el('p', { class: 'muted', text: err.message }));
      state.catalog = { weeks: [] };
    }
    for (const week of state.catalog.weeks) {
      for (const ex of week.exercises) for (const t of ex.tasks) state.tasks.set(t.id, t);
    }
    state.current = SCRATCH;
    selectTask(decodeURIComponent(location.hash.slice(1)) || SCRATCH);
  }

  init();
})();
