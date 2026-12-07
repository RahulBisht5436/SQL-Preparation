'use strict';

// Builds the list of auto-checkable tasks from the course files, so nothing is duplicated:
// - reference queries come from week-NN-*/solutions/exercise-NN/solution.sql, marked with
//       -- @check <task> [columns=col1,col2] [order=col1,col2] [: expected-result hint]
//   placed directly above the statement. columns= limits grading to the reference columns the task
//   actually asks for; order= names the columns whose row order must match;
// - task prompts, expected-result hints and starter code come from week-NN-*/exercises/README.md.

const fs = require('node:fs/promises');
const path = require('node:path');

const MARKER = /^--\s*@check\s+(\d+\.[0-9A-Za-z]+)((?:\s+[a-z]+=[^\s:]+)*)\s*(?::\s*(.*))?$/;
const WEEK_DIR = /^week-(\d{2})-/;
const EXERCISE_DIR = /^exercise-(\d{2})$/;

function stripLineComment(line) {
  const idx = line.indexOf('--');
  return idx === -1 ? line : line.slice(0, idx);
}

function parseAttributes(text) {
  const attrs = {};
  for (const pair of text.trim().split(/\s+/).filter(Boolean)) {
    const [key, value] = pair.split('=');
    attrs[key] = value;
  }
  return attrs;
}

/** Extracts every `-- @check` reference query from a solution file. */
function parseSolutionChecks(sqlText, source = 'solution.sql') {
  const lines = sqlText.split(/\r?\n/);
  const checks = [];
  for (let i = 0; i < lines.length; i += 1) {
    const marker = MARKER.exec(lines[i].trim());
    if (!marker) {
      if (/^--\s*@check\b/.test(lines[i].trim())) {
        throw new Error(`${source}:${i + 1}: malformed @check marker`);
      }
      continue;
    }
    const [, taskId, attrText, hint] = marker;
    const attrs = parseAttributes(attrText);
    const unknown = Object.keys(attrs).filter((k) => k !== 'order' && k !== 'columns');
    if (unknown.length > 0) throw new Error(`${source}:${i + 1}: unknown @check attribute(s): ${unknown.join(', ')}`);

    const body = [];
    let terminated = false;
    for (let j = i + 1; j < lines.length; j += 1) {
      const code = stripLineComment(lines[j]).trimEnd();
      if (code.endsWith(';')) {
        body.push(code.slice(0, -1));
        terminated = true;
        i = j;
        break;
      }
      body.push(lines[j]);
    }
    const reference = body.join('\n').trim();
    if (!terminated || reference === '') {
      throw new Error(`${source}:${i + 1}: @check ${taskId} is not followed by a statement ending in ';'`);
    }
    checks.push({
      taskId,
      reference,
      orderBy: attrs.order ? attrs.order.split(',').filter(Boolean) : [],
      columns: attrs.columns ? attrs.columns.split(',').filter(Boolean) : [],
      hint: hint ? hint.trim() : '',
    });
  }
  return checks;
}

function collectParagraph(lines, start) {
  const out = [];
  let i = start;
  while (i < lines.length && lines[i].trim() !== '') {
    out.push(lines[i].trim());
    i += 1;
  }
  return { text: out.join(' '), next: i };
}

function skipBlank(lines, i) {
  while (i < lines.length && lines[i].trim() === '') i += 1;
  return i;
}

// GitHub-flavoured Markdown: `\|` is a literal pipe inside a cell, not a column separator.
function splitTableRow(line) {
  return line
    .split(/(?<!\\)\|/)
    .slice(1, -1)
    .map((c) => c.trim().replace(/\\\|/g, '|'));
}

/** Reads exercise titles and task prompts from an exercises README. */
function parseExercisesReadme(markdown) {
  const lines = markdown.split(/\r?\n/);
  const exercises = new Map();
  const tasks = new Map();
  let exercise = null;

  const setTask = (id, data) => {
    if (!tasks.has(id)) tasks.set(id, { exercise, prompt: '', expected: '', starter: '', ...data });
  };

  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i];
    let m;
    if ((m = /^##\s+Exercise\s+(\d+)\s*-\s*(.+)$/.exec(line))) {
      exercise = Number(m[1]);
      exercises.set(exercise, m[2].trim());
      continue;
    }
    if (/^#{1,2}\s/.test(line)) {
      exercise = null;
      continue;
    }
    if (exercise === null) continue;

    // Table row: | 1.2 | task | expected |
    if (line.startsWith('|')) {
      const cells = splitTableRow(line);
      if (cells.length >= 3 && /^\d+\.\d+$/.test(cells[0])) {
        setTask(cells[0], { prompt: cells[1], expected: cells[2] });
      }
      continue;
    }

    // Lettered task with an optional ```sql starter block: **A.** text
    if ((m = /^\*\*([A-Z])\.\*\*\s*/.exec(line))) {
      const para = collectParagraph(lines, i);
      const prompt = para.text.replace(/^\*\*[A-Z]\.\*\*\s*/, '');
      let j = skipBlank(lines, para.next);
      let starter = '';
      if (j < lines.length && /^```sql\s*$/.test(lines[j].trim())) {
        const code = [];
        for (j += 1; j < lines.length && !/^```\s*$/.test(lines[j].trim()); j += 1) code.push(lines[j]);
        starter = code.join('\n');
      }
      setTask(`${exercise}.${m[1]}`, { prompt, starter });
      i = j;
      continue;
    }

    // Titled task followed by an *Expected* paragraph: **6.1 Title.** text
    if ((m = /^\*\*(\d+\.\d+)\s+([^*]+?)\*\*\s*/.exec(line))) {
      const para = collectParagraph(lines, i);
      const prompt = `${m[2].trim()} ${para.text.replace(/^\*\*[^*]+\*\*\s*/, '')}`.trim();
      const j = skipBlank(lines, para.next);
      let expected = '';
      let next = para.next;
      if (j < lines.length && /^\*Expected\*\s*:/.test(lines[j].trim())) {
        const exp = collectParagraph(lines, j);
        expected = exp.text.replace(/^\*Expected\*\s*:\s*/, '');
        next = exp.next;
      }
      setTask(m[1], { prompt, expected });
      i = next;
      continue;
    }

    // Numbered list item with indented continuation lines: 3. text
    if ((m = /^(\d+)\.\s+(.*)$/.exec(line))) {
      const text = [m[2].trim()];
      while (i + 1 < lines.length && /^\s{2,}\S/.test(lines[i + 1])) {
        i += 1;
        text.push(lines[i].trim());
      }
      setTask(`${exercise}.${m[1]}`, { prompt: text.join(' ') });
    }
  }
  return { exercises, tasks };
}

async function readOptional(file) {
  try {
    return await fs.readFile(file, 'utf8');
  } catch (err) {
    if (err.code === 'ENOENT') return null;
    throw err;
  }
}

async function listDirs(dir, pattern) {
  let entries;
  try {
    entries = await fs.readdir(dir, { withFileTypes: true });
  } catch (err) {
    if (err.code === 'ENOENT') return [];
    throw err;
  }
  return entries
    .filter((d) => d.isDirectory() && pattern.test(d.name))
    .map((d) => d.name)
    .sort();
}

/**
 * Loads every week that has @check markers.
 * Returns { weeks: [...] } for the UI (no reference SQL) and a Map of task id -> full task.
 */
async function loadCatalog(courseRoot) {
  const weeks = [];
  const tasks = new Map();

  for (const weekDir of await listDirs(courseRoot, WEEK_DIR)) {
    const weekId = WEEK_DIR.exec(weekDir)[1];
    const weekPath = path.join(courseRoot, weekDir);
    const readme = await readOptional(path.join(weekPath, 'README.md'));
    const titleMatch = readme && /^#\s+Week\s+\d+\s*-\s*(.+)$/m.exec(readme);
    const exercisesMd = await readOptional(path.join(weekPath, 'exercises', 'README.md'));
    const prompts = exercisesMd ? parseExercisesReadme(exercisesMd) : { exercises: new Map(), tasks: new Map() };

    const exercises = [];
    for (const exDir of await listDirs(path.join(weekPath, 'solutions'), EXERCISE_DIR)) {
      const exerciseNo = Number(EXERCISE_DIR.exec(exDir)[1]);
      const solutionFile = path.join(weekPath, 'solutions', exDir, 'solution.sql');
      const sql = await readOptional(solutionFile);
      if (!sql) continue;
      const checks = parseSolutionChecks(sql, path.relative(courseRoot, solutionFile));
      if (checks.length === 0) continue;

      const exerciseTasks = checks.map((check) => {
        if (!check.taskId.startsWith(`${exerciseNo}.`)) {
          throw new Error(`${path.relative(courseRoot, solutionFile)}: @check ${check.taskId} does not belong to exercise ${exerciseNo}`);
        }
        const id = `${weekId}/${check.taskId}`;
        if (tasks.has(id)) throw new Error(`Duplicate @check id ${id}`);
        const info = prompts.tasks.get(check.taskId) || {};
        const task = {
          id,
          week: weekId,
          exercise: exerciseNo,
          taskId: check.taskId,
          prompt: info.prompt || `Task ${check.taskId}`,
          expected: info.expected || check.hint,
          starter: info.starter || '',
          orderBy: check.orderBy,
          columns: check.columns,
          reference: check.reference,
        };
        tasks.set(id, task);
        return task;
      });

      exercises.push({
        number: exerciseNo,
        title: prompts.exercises.get(exerciseNo) || `Exercise ${exerciseNo}`,
        tasks: exerciseTasks,
      });
    }

    if (exercises.length > 0) {
      weeks.push({ id: weekId, title: titleMatch ? titleMatch[1].trim() : `Week ${weekId}`, exercises });
    }
  }
  return { weeks, tasks };
}

/** The catalog as sent to the browser: everything except the reference SQL. */
function publicCatalog(catalog) {
  return {
    weeks: catalog.weeks.map((w) => ({
      id: w.id,
      title: w.title,
      exercises: w.exercises.map((e) => ({
        number: e.number,
        title: e.title,
        tasks: e.tasks.map(({ reference, ...rest }) => rest),
      })),
    })),
  };
}

module.exports = { loadCatalog, publicCatalog, parseSolutionChecks, parseExercisesReadme };
