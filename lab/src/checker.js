'use strict';

const db = require('./db');
const { compareResults } = require('./compare');

/** Keeps only the reference columns a task grades (its columns= attribute), in that order. */
function gradedColumns(task, result) {
  if (task.columns.length === 0) return result;
  const indexes = task.columns.map((name) => {
    const i = result.columns.indexOf(name);
    if (i === -1) throw new Error(`task ${task.id}: columns= names "${name}", which the reference query does not return`);
    return i;
  });
  return { ...result, columns: task.columns.slice(), rows: result.rows.map((row) => indexes.map((i) => row[i])) };
}

/**
 * Checks one answer. Never throws for learner mistakes; returns a verdict instead.
 * @returns {Promise<{status: 'pass'|'fail'|'error', message: string, hint?: string, notes?: string[], error?: object}>}
 */
async function checkAnswer(task, sql) {
  if (typeof sql !== 'string' || sql.trim() === '') {
    return { status: 'error', message: 'Write a query first.' };
  }
  let run;
  try {
    run = await db.runCheck(task, sql);
  } catch (err) {
    if (err instanceof db.SqlError) {
      return { status: 'error', message: err.payload.message, error: err.payload };
    }
    throw err;
  }
  const verdict = compareResults(gradedColumns(task, run.expected), run.actual, { orderBy: task.orderBy });
  return {
    status: verdict.passed ? 'pass' : 'fail',
    message: verdict.message,
    hint: verdict.hint,
    notes: verdict.notes || [],
  };
}

/** The reference result restricted to the graded columns, for "Show expected result". */
async function expectedResult(task) {
  return gradedColumns(task, await db.runReference(task));
}

/** Column names a correct answer must contain; runs the reference once when columns= is not given. */
async function requiredColumns(task) {
  if (task.columns.length > 0) return task.columns.slice();
  return (await db.runReference(task)).columns;
}

module.exports = { checkAnswer, expectedResult, requiredColumns };
