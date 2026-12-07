'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { parseSolutionChecks, parseExercisesReadme, loadCatalog, publicCatalog } = require('../src/catalog');
const { parseAnswerFile } = require('../src/cli');

const COURSE_ROOT = process.env.COURSE_ROOT || path.join(__dirname, '..', '..');

test('parseSolutionChecks reads markers, attributes, inline comments and stops at the first statement', () => {
  const sql = [
    '-- 1.1 something',
    '-- @check 1.1 columns=a,b order=b : 3 rows',
    'SELECT a,   -- inline comment',
    '       b',
    'FROM   t;   -- trailing comment',
    '',
    'SELECT ignored FROM t;',
  ].join('\n');
  const [check] = parseSolutionChecks(sql);
  assert.equal(check.taskId, '1.1');
  assert.deepEqual(check.columns, ['a', 'b']);
  assert.deepEqual(check.orderBy, ['b']);
  assert.equal(check.hint, '3 rows');
  assert.match(check.reference, /^SELECT a,/);
  assert.match(check.reference, /FROM {3}t$/);
  assert.doesNotMatch(check.reference, /ignored/);
});

test('parseSolutionChecks rejects malformed or unterminated markers', () => {
  assert.throws(() => parseSolutionChecks('-- @check\nSELECT 1;'), /malformed/);
  assert.throws(() => parseSolutionChecks('-- @check 1.1 bogus=x\nSELECT 1;'), /unknown/);
  assert.throws(() => parseSolutionChecks('-- @check 1.1\nSELECT 1'), /not followed/);
});

test('parseExercisesReadme handles tables, lettered tasks with starters, titled tasks and lists', () => {
  const md = [
    '## Exercise 1 - Basics',
    '| # | Task | Expected |',
    '| --- | --- | --- |',
    '| 1.1 | Show `x`. | 6 rows |',
    '| 1.2 | Join with `\\|`. | 1 row |',
    '',
    '## Exercise 6 - Debug',
    '**A.** "Broken thing." *(3 rows)*',
    '',
    '```sql',
    'SELECT bad;',
    '```',
    '',
    '**6.1 Leaderboard.** List every rep.',
    '',
    '*Expected*: 5 rows.',
    '',
    '3. Write a correct version. Each order',
    '   must show its value.',
  ].join('\n');
  const { exercises, tasks } = parseExercisesReadme(md);
  assert.equal(exercises.get(1), 'Basics');
  assert.deepEqual(
    { prompt: tasks.get('1.1').prompt, expected: tasks.get('1.1').expected },
    { prompt: 'Show `x`.', expected: '6 rows' },
  );
  assert.deepEqual(
    { prompt: tasks.get('1.2').prompt, expected: tasks.get('1.2').expected },
    { prompt: 'Join with `|`.', expected: '1 row' },
  );
  assert.equal(tasks.get('6.A').starter, 'SELECT bad;');
  assert.equal(tasks.get('6.1').prompt, 'Leaderboard. List every rep.');
  assert.equal(tasks.get('6.1').expected, '5 rows.');
  assert.equal(tasks.get('6.3').prompt, 'Write a correct version. Each order must show its value.');
});

test('the real course catalog loads, every task has a prompt, and references stay server-side', async () => {
  const catalog = await loadCatalog(COURSE_ROOT);
  assert.ok(catalog.tasks.size >= 67, `expected at least 67 checks (weeks 01-02), got ${catalog.tasks.size}`);
  for (const task of catalog.tasks.values()) {
    assert.notEqual(task.prompt, `Task ${task.taskId}`, `${task.id} has no prompt in the exercises README`);
    assert.ok(task.reference.length > 0);
    for (const col of task.orderBy) {
      if (task.columns.length > 0) assert.ok(task.columns.includes(col), `${task.id}: order column ${col} is not graded`);
    }
  }
  assert.ok(catalog.tasks.get('01/6.A').starter.includes('annual_salary > 1500000'));
  assert.doesNotMatch(JSON.stringify(publicCatalog(catalog)), /"reference"/);
});

test('parseAnswerFile splits answers by @task markers and resolves the week', () => {
  const answers = parseAnswerFile('-- notes\n-- @task 1.1\nSELECT 1;\n\n-- @task 02/3.4\nSELECT 2;\n', '01');
  assert.deepEqual(answers.map((a) => [a.id, a.sql]), [['01/1.1', 'SELECT 1;'], ['02/3.4', 'SELECT 2;']]);
  assert.throws(() => parseAnswerFile('-- @task 1.1\nSELECT 1;', undefined), /cannot tell the week/);
});
