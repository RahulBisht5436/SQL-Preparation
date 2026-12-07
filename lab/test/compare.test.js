'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { compareResults, canon } = require('../src/compare');

const result = (columns, rows) => ({ columns, rows });

test('canon normalises numerics by value but leaves text alone', () => {
  assert.equal(canon('1349.0000'), '1349');
  assert.equal(canon('1349.00'), '1349');
  assert.equal(canon('0.0825'), '0.0825');
  assert.equal(canon('-0.00'), '0');
  assert.equal(canon('007'), '7');
  assert.equal(canon('-12.50'), '-12.5');
  assert.equal(canon('Mumbai'), 'Mumbai');
  assert.equal(canon('2024-12-31 23:30:00'), '2024-12-31 23:30:00');
  assert.notEqual(canon(null), canon('NULL'));
});

test('identical results pass', () => {
  const r = result(['id', 'name'], [['1', 'a'], ['2', 'b']]);
  assert.equal(compareResults(r, r).passed, true);
});

test('row order is ignored when no order columns are given', () => {
  const exp = result(['id'], [['1'], ['2'], ['3']]);
  const act = result(['id'], [['3'], ['1'], ['2']]);
  const v = compareResults(exp, act);
  assert.equal(v.passed, true);
  assert.ok(v.notes.some((n) => /order was not checked/i.test(n)));
});

test('columns are matched by value: renamed, reordered and extra columns are accepted with notes', () => {
  const exp = result(['full_name', 'salary'], [['Asha Rao', '100.00'], ['Ben Li', '90.00']]);
  const act = result(['emp_id', 'pay', 'name'], [['2', '90', 'Ben Li'], ['1', '100.0', 'Asha Rao']]);
  const v = compareResults(exp, act);
  assert.equal(v.passed, true);
  assert.ok(v.notes.some((n) => n.includes('extra columns (emp_id)')));
  assert.ok(v.notes.some((n) => n.includes('pay -> salary')));
});

test('wrong row count fails with a direction-specific hint', () => {
  const exp = result(['id'], [['1'], ['2']]);
  const more = compareResults(exp, result(['id'], [['1'], ['2'], ['3']]));
  assert.equal(more.reason, 'row-count');
  assert.match(more.hint, /fan-out/);
  const fewer = compareResults(exp, result(['id'], [['1']]));
  assert.match(fewer.hint, /LEFT JOIN/);
});

test('a column with the right name but wrong values is reported', () => {
  const exp = result(['monthly'], [['20833.33']]);
  const v = compareResults(exp, result(['monthly'], [['20833.333333']]));
  assert.equal(v.passed, false);
  assert.equal(v.reason, 'missing-column');
  assert.match(v.hint, /rounding/);
});

test('NULL is distinct from the text NULL and from empty string', () => {
  const exp = result(['city'], [[null]]);
  assert.equal(compareResults(exp, result(['city'], [['NULL']])).passed, false);
  assert.equal(compareResults(exp, result(['city'], [['']])).passed, false);
  assert.equal(compareResults(exp, result(['city'], [[null]])).passed, true);
});

test('values in the right columns but paired into the wrong rows fail', () => {
  const exp = result(['name', 'dept'], [['Asha', 'Sales'], ['Ben', 'HR']]);
  const act = result(['name', 'dept'], [['Asha', 'HR'], ['Ben', 'Sales']]);
  assert.equal(compareResults(exp, act).reason, 'rows-misaligned');
});

test('backtracking resolves columns with identical values', () => {
  const exp = result(['a', 'b', 'c'], [['1', '2', 'x'], ['2', '1', 'y']]);
  // learner's first two columns hold the same multiset {1,2}; only one pairing lines up with c.
  const act = result(['p', 'q', 'r'], [['2', '1', 'x'], ['1', '2', 'y']]);
  assert.equal(compareResults(exp, act).passed, true);
});

test('order is checked only on the named columns, so ties may come back in any order', () => {
  const exp = result(['name', 'salary'], [['Asha', '300'], ['Ben', '200'], ['Cara', '200'], ['Dev', '100']]);
  const tiesSwapped = result(['name', 'salary'], [['Asha', '300'], ['Cara', '200'], ['Ben', '200'], ['Dev', '100']]);
  assert.equal(compareResults(exp, tiesSwapped, { orderBy: ['salary'] }).passed, true);

  const ascending = result(['name', 'salary'], [['Dev', '100'], ['Ben', '200'], ['Cara', '200'], ['Asha', '300']]);
  const v = compareResults(exp, ascending, { orderBy: ['salary'] });
  assert.equal(v.reason, 'order');
  assert.match(v.message, /row 1/);
});

test('order check follows the column mapping when the learner renames the sort column', () => {
  const exp = result(['salary'], [['3'], ['2'], ['1']]);
  const act = result(['pay'], [['3'], ['2'], ['1']]);
  assert.equal(compareResults(exp, act, { orderBy: ['salary'] }).passed, true);
});

test('unknown order column is a configuration error, not a learner failure', () => {
  const r = result(['id'], [['1']]);
  assert.throws(() => compareResults(r, r, { orderBy: ['nope'] }), /not a column/);
});

test('empty expected and empty actual pass; a query with no columns fails', () => {
  assert.equal(compareResults(result(['id'], []), result(['x'], [])).passed, true);
  assert.equal(compareResults(result(['id'], [['1']]), result([], [])).reason, 'no-columns');
});
