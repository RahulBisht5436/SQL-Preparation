'use strict';

// Compares a learner's result set with the reference result set.
//
// Rules (chosen so that correct answers pass even when they look slightly different):
// - Values are compared as PostgreSQL text output. Numerics are compared by value, so 1349.00 = 1349.0000.
// - Columns are matched by their values, not their names or positions. Extra columns are allowed (with a note).
// - Row order is ignored unless the task names sort columns; then only the order of those columns is checked,
//   so ties may come back in any order.

const NULL_TOKEN = '\u0000NULL'; // PostgreSQL text can never contain NUL, so this cannot collide with data.
const FIELD_SEP = '\u0000|';
const NUMERIC = /^[+-]?(\d+(\.\d*)?|\.\d+)$/;
const MAX_MAPPING_ATTEMPTS = 20000;

function canon(value) {
  if (value === null || value === undefined) return NULL_TOKEN;
  const text = String(value);
  if (!NUMERIC.test(text)) return text;
  let [whole, fraction = ''] = text.replace(/^\+/, '').split('.');
  const negative = whole.startsWith('-');
  whole = whole.replace(/^-/, '').replace(/^0+(?=\d)/, '') || '0';
  fraction = fraction.replace(/0+$/, '');
  const magnitude = fraction ? `${whole}.${fraction}` : whole;
  return negative && magnitude !== '0' ? `-${magnitude}` : magnitude;
}

function rowKey(values) {
  return values.join(FIELD_SEP);
}

function normalise(result) {
  const columns = result.columns.map(String);
  const rows = result.rows.map((row) => row.map(canon));
  const signatures = columns.map((_, c) => rows.map((row) => row[c]).sort().join(FIELD_SEP));
  return { columns, rows, signatures };
}

function sortedRowKeys(rows, columnIndexes) {
  return rows.map((row) => rowKey(columnIndexes.map((c) => row[c]))).sort();
}

function sameList(a, b) {
  return a.length === b.length && a.every((v, i) => v === b[i]);
}

// Finds, for every expected column, a distinct learner column holding the same multiset of values,
// such that the rows also line up. Backtracks because several columns can share identical values.
function mapColumns(exp, act) {
  const expectedKeys = sortedRowKeys(exp.rows, exp.columns.map((_, c) => c));
  const candidates = exp.columns.map((name, e) => {
    const matches = [];
    act.columns.forEach((actName, a) => {
      if (act.signatures[a] === exp.signatures[e]) matches.push(a);
    });
    const lower = name.toLowerCase();
    matches.sort((x, y) => Number(act.columns[y].toLowerCase() === lower) - Number(act.columns[x].toLowerCase() === lower));
    return matches;
  });

  const missing = candidates.findIndex((list) => list.length === 0);
  if (missing !== -1) return { ok: false, reason: 'missing-column', column: missing };

  const order = exp.columns.map((_, e) => e).sort((x, y) => candidates[x].length - candidates[y].length);
  const assignment = new Array(exp.columns.length);
  const used = new Set();
  let attempts = 0;

  function search(depth) {
    if (attempts > MAX_MAPPING_ATTEMPTS) return false;
    if (depth === order.length) {
      attempts += 1;
      return sameList(sortedRowKeys(act.rows, assignment), expectedKeys);
    }
    const e = order[depth];
    for (const a of candidates[e]) {
      if (used.has(a)) continue;
      used.add(a);
      assignment[e] = a;
      if (search(depth + 1)) return true;
      used.delete(a);
    }
    return false;
  }

  if (search(0)) return { ok: true, mapping: assignment.slice() };
  return { ok: false, reason: 'rows-misaligned' };
}

function fail(reason, message, extra = {}) {
  return { passed: false, reason, message, ...extra };
}

function plural(n, word) {
  return `${n} ${word}${n === 1 ? '' : 's'}`;
}

/**
 * @param {{columns: string[], rows: any[][]}} expected reference result (rowMode 'array')
 * @param {{columns: string[], rows: any[][]}} actual learner result (rowMode 'array')
 * @param {{orderBy?: string[]}} [options] expected column names whose order must match
 */
function compareResults(expected, actual, options = {}) {
  const exp = normalise(expected);
  const act = normalise(actual);
  const orderBy = options.orderBy || [];
  const unknownSortColumn = orderBy.find((name) => !exp.columns.includes(name));
  if (unknownSortColumn) {
    throw new Error(`order column "${unknownSortColumn}" is not a column of the reference result`);
  }

  if (act.columns.length === 0) {
    return fail('no-columns', 'Your query returned no columns. A check needs a SELECT that returns rows.');
  }

  if (act.rows.length !== exp.rows.length) {
    const hint = act.rows.length > exp.rows.length
      ? 'Too many rows usually means a missing or too-loose filter, a NULL-unsafe condition, or duplicated rows from a join (fan-out).'
      : 'Too few rows usually means a filter that is too strict, NULLs silently dropped by a comparison, or an INNER JOIN that should be a LEFT JOIN.';
    return fail('row-count', `Expected ${plural(exp.rows.length, 'row')}, but your query returned ${act.rows.length}.`, { hint });
  }

  if (exp.rows.length === 0) {
    return { passed: true, message: 'Correct: both results are empty.', notes: [] };
  }

  const mapped = mapColumns(exp, act);
  if (!mapped.ok) {
    if (mapped.reason === 'missing-column') {
      const name = exp.columns[mapped.column];
      const sameName = act.columns.findIndex((c) => c.toLowerCase() === name.toLowerCase());
      const hint = sameName !== -1
        ? `You have a column called "${act.columns[sameName]}", but its values differ. Check rounding, NULL handling and the formula.`
        : 'Check that you return every column the task asks for, with the right formula and rounding.';
      return fail('missing-column', `The row count is right, but no column in your result matches the expected column "${name}".`, { hint });
    }
    return fail('rows-misaligned', 'Every column holds the right values, but they are paired up into the wrong rows.',
      { hint: 'Check your join conditions and GROUP BY keys: values from different rows are being combined.' });
  }

  const { mapping } = mapped;
  if (orderBy.length > 0) {
    const sortIdx = orderBy.map((name) => exp.columns.indexOf(name));
    const expSeq = exp.rows.map((row) => rowKey(sortIdx.map((c) => row[c])));
    const actSeq = act.rows.map((row) => rowKey(sortIdx.map((c) => row[mapping[c]])));
    const firstDiff = expSeq.findIndex((key, i) => key !== actSeq[i]);
    if (firstDiff !== -1) {
      return fail('order', `The rows are right, but not in the required order (first difference at row ${firstDiff + 1}).`,
        { hint: `Sort by: ${orderBy.join(', ')}. Check the direction (ASC/DESC) and where NULLs go.` });
    }
  }

  const notes = [];
  const usedCols = new Set(mapping);
  const extra = act.columns.filter((_, a) => !usedCols.has(a));
  if (extra.length > 0) {
    notes.push(`Accepted, but your result has extra columns (${extra.join(', ')}). Return only what the task asks for.`);
  }
  const renamed = mapping
    .map((a, e) => [act.columns[a], exp.columns[e]])
    .filter(([mine, ref]) => mine.toLowerCase() !== ref.toLowerCase());
  if (renamed.length > 0) {
    notes.push(`Column names differ from the reference (${renamed.map(([m, r]) => `${m} -> ${r}`).join(', ')}). `
      + 'That is fine unless the task asked for a specific alias.');
  }
  if (orderBy.length === 0) {
    notes.push('Row order was not checked for this task.');
  }
  return { passed: true, message: `Correct: ${plural(exp.rows.length, 'row')} match the reference result.`, notes };
}

module.exports = { compareResults, canon };
