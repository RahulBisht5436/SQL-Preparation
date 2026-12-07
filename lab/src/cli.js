'use strict';

// Terminal front end for the lab.
//   node src/cli.js list [week]            list the auto-checked tasks
//   node src/cli.js check <file> [--week NN]
//   node src/cli.js selftest               every reference solution must pass its own check
//   node src/cli.js reset                  restore the original data
//
// Answer files mark each answer with a task id; the week comes from the file name (week-01.sql),
// --week, or a full id such as 01/2.3:
//   -- @task 2.3
//   SELECT ...;

const fs = require('node:fs/promises');
const path = require('node:path');
const config = require('./config');
const db = require('./db');
const { loadCatalog } = require('./catalog');
const { checkAnswer } = require('./checker');

const useColor = process.stdout.isTTY && !process.env.NO_COLOR;
const paint = (code) => (text) => (useColor ? `\u001b[${code}m${text}\u001b[0m` : text);
const green = paint('32');
const red = paint('31');
const yellow = paint('33');
const dim = paint('2');

const TASK_MARKER = /^--\s*@task\s+(?:(\d{2})\/)?(\d+\.[0-9A-Za-z]+)\s*$/;

class UsageError extends Error {}

function parseAnswerFile(text, defaultWeek) {
  const answers = [];
  let current = null;
  text.split(/\r?\n/).forEach((line, index) => {
    const m = TASK_MARKER.exec(line.trim());
    if (m) {
      const week = m[1] || defaultWeek;
      if (!week) throw new UsageError(`line ${index + 1}: cannot tell the week; name the file week-NN.sql, pass --week NN, or write -- @task NN/${m[2]}`);
      current = { id: `${week}/${m[2]}`, line: index + 1, sql: [] };
      answers.push(current);
    } else if (current) {
      current.sql.push(line);
    }
  });
  return answers.map((a) => ({ ...a, sql: a.sql.join('\n').trim() }));
}

function printVerdict(label, verdict) {
  const mark = verdict.status === 'pass' ? green('PASS') : verdict.status === 'fail' ? red('FAIL') : yellow('ERROR');
  console.log(`${mark}  ${label}  ${verdict.message}`);
  if (verdict.error && verdict.error.line) console.log(dim(`        at line ${verdict.error.line}, column ${verdict.error.column} of the answer`));
  if (verdict.error && verdict.error.hint) console.log(dim(`        hint: ${verdict.error.hint}`));
  if (verdict.hint) console.log(dim(`        hint: ${verdict.hint}`));
}

async function cmdList(week) {
  const catalog = await loadCatalog(config.courseRoot);
  for (const w of catalog.weeks) {
    if (week && w.id !== week.padStart(2, '0')) continue;
    console.log(`\nWeek ${w.id} - ${w.title}`);
    for (const ex of w.exercises) {
      console.log(`  Exercise ${ex.number} - ${ex.title}`);
      for (const t of ex.tasks) console.log(`    ${t.taskId.padEnd(5)} ${dim(t.expected || '')}`);
    }
  }
}

async function cmdCheck(file, weekOption) {
  if (!file) throw new UsageError('usage: check <answers.sql> [--week NN]');
  const text = await fs.readFile(file, 'utf8');
  const fromName = /week-?(\d{1,2})/i.exec(path.basename(file));
  const rawWeek = weekOption || (fromName && fromName[1]);
  const defaultWeek = rawWeek ? rawWeek.padStart(2, '0') : undefined;
  const answers = parseAnswerFile(text, defaultWeek);
  if (answers.length === 0) throw new UsageError(`no "-- @task <id>" markers found in ${file}`);

  const catalog = await loadCatalog(config.courseRoot);
  let passed = 0;
  for (const answer of answers) {
    const task = catalog.tasks.get(answer.id);
    if (!task) {
      printVerdict(answer.id, { status: 'error', message: `no auto-check exists for this task (line ${answer.line})` });
      continue;
    }
    const verdict = await checkAnswer(task, answer.sql);
    if (verdict.status === 'pass') passed += 1;
    printVerdict(answer.id, verdict);
  }
  console.log(`\n${passed}/${answers.length} passed`);
  return passed === answers.length ? 0 : 1;
}

async function cmdSelftest() {
  const catalog = await loadCatalog(config.courseRoot);
  let failures = 0;
  for (const task of catalog.tasks.values()) {
    let verdict;
    try {
      verdict = await checkAnswer(task, task.reference);
    } catch (err) {
      verdict = { status: 'error', message: err.message };
    }
    if (verdict.status !== 'pass') failures += 1;
    printVerdict(task.id, verdict);
  }
  console.log(`\n${catalog.tasks.size - failures}/${catalog.tasks.size} reference solutions pass their own check`);
  return failures === 0 ? 0 : 1;
}

async function main(argv) {
  const [command, ...rest] = argv;
  const weekFlag = rest.indexOf('--week');
  const week = weekFlag !== -1 ? rest.splice(weekFlag, 2)[1] : undefined;
  switch (command) {
    case 'list': await cmdList(rest[0]); return 0;
    case 'check': return cmdCheck(rest[0], week);
    case 'selftest': return cmdSelftest();
    case 'reset': await db.resetDatabase(); console.log('Database restored to the original ShopSphere data.'); return 0;
    default: throw new UsageError('commands: list [week] | check <file> [--week NN] | selftest | reset');
  }
}

if (require.main === module) {
  main(process.argv.slice(2))
    .then((code) => { process.exitCode = code; })
    .catch((err) => {
      console.error(err instanceof UsageError ? err.message : `error: ${err.message}`);
      process.exitCode = 2;
    });
}

module.exports = { parseAnswerFile };
