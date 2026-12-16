import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { stableApi } from './api-normalize.mjs';

export function compareBudgets(before, after, path = '') {
  const changes = [];
  for (const [key, value] of Object.entries(before)) {
    const name = path ? `${path}.${key}` : key;
    if (!(key in after)) changes.push(`${name}: removed`);
    else if (value && typeof value === 'object') {
      if (!after[key] || typeof after[key] !== 'object')
        changes.push(`${name}: invalid replacement`);
      else changes.push(...compareBudgets(value, after[key], name));
    } else {
      const higher = name.startsWith('coverage.') || name.endsWith('.minSamples');
      if (
        typeof after[key] !== 'number' ||
        !Number.isFinite(after[key]) ||
        (name.endsWith('.nodeMajor') // any change disables or re-bases the perf gate
          ? after[key] !== value
          : higher
            ? after[key] < value
            : after[key] > value)
      )
        changes.push(`${name}: ${value} → ${after[key]}`);
    }
  }
  return changes;
}
export function compareApi(before, after) {
  before = stableApi(before);
  after = stableApi(after);
  return Object.keys(before)
    .filter((key) => JSON.stringify(before[key]) !== JSON.stringify(after[key]))
    .map((key) => `${key}: ${key in after ? 'changed' : 'removed'}`);
}
export const GUARDED_PATHS = [
  'scripts/guard/',
  '.github/workflows/',
  'biome.json',
  'tsconfig.json',
  // the precision gate (budgets.json precision against the Horizons fixtures)
  'ocaml/test/ephemeris/',
  // main's tolerances, kept as the floor the engine must meet
  'ocaml/js/test/reference.test.mjs',
];
/** Fixture trees: adding files is fine; editing, renaming or deleting them needs approval. */
export const FIXTURE_PATHS = ['ocaml/test/fixtures/', 'src/ephemeris/__fixtures__/'];
/** Test files anywhere: deleting or renaming one needs approval (src/ is main's tree). */
const TEST_FILE = /(\.test\.(ts|mjs)|_test\.ml)$/;
/** Changed gate files, deleted/renamed test files, and changed check/test scripts. */
export function guardrailChanges(nameStatus, oldScripts, newScripts) {
  const changes = nameStatus
    .split('\n')
    .filter(Boolean)
    .filter((line) => {
      const [status, file] = line.split('\t');
      if (GUARDED_PATHS.some((path) => file === path || file.startsWith(path))) return true;
      return TEST_FILE.test(file) && /^[DR]/.test(status);
    });
  for (const key of new Set([...Object.keys(oldScripts), ...Object.keys(newScripts)]))
    if (/^(check|test|prepublishOnly|budgets)/.test(key) && oldScripts[key] !== newScripts[key])
      changes.push(`package.json scripts.${key}: ${oldScripts[key]} → ${newScripts[key]}`);
  return changes;
}
export const APPROVAL_TAGS = [
  '[budget-increase-approved]',
  '[api-change-approved]',
  '[guardrails-change-approved]',
  '[fixtures-regenerated]',
];
/** `Approved-by: <human>, YYYY-MM-DD: '<quoted words>'` (straight or typographic quotes). */
export const APPROVED_BY =
  /^Approved-by: *[^,\n]*[^,\s][^,\n]*, *\d{4}-\d{2}-\d{2}: *(['"\u2018\u201c]).*\S.*['"\u2019\u201d] *$/m;
/** Commits that carry an approval tag without a quoted human approval trailer. */
export function approvalTrailerFailures(commits) {
  return commits
    .filter(({ message }) => APPROVAL_TAGS.some((tag) => message.includes(tag)))
    .filter(({ message }) => !APPROVED_BY.test(message))
    .map(
      ({ sha }) =>
        `${sha.slice(0, 12)}: approval tag without an Approved-by trailer quoting the human`,
    );
}
function git(...args) {
  return execFileSync('git', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
}
export function selectBase(explicit) {
  if (explicit) return git('rev-parse', '--verify', `${explicit}^{commit}`);
  for (const ref of ['origin/main', 'main']) {
    try {
      return git('merge-base', 'HEAD', ref);
    } catch {
      /* Try the next documented fallback. */
    }
  }
  return git('rev-parse', 'HEAD~1');
}
function run() {
  const index = process.argv.indexOf('--base');
  if (index >= 0 && !process.argv[index + 1]) throw new Error('--base needs a ref');
  const base = selectBase(index >= 0 ? process.argv[index + 1] : process.env.RATCHET_BASE);
  // PR workflows check out a synthetic merge; use only actual PR head commit messages.
  const event =
    process.env.GITHUB_EVENT_PATH && existsSync(process.env.GITHUB_EVENT_PATH)
      ? JSON.parse(readFileSync(process.env.GITHUB_EVENT_PATH, 'utf8'))
      : null;
  const head = event?.pull_request?.head?.sha ?? 'HEAD';
  const messages = git('log', '--format=%B', `${base}..${head}`);
  const failures = approvalTrailerFailures(
    git('log', '--format=%H%x1f%B%x1e', `${base}..${head}`)
      .split('\x1e')
      .map((entry) => entry.trim())
      .filter(Boolean)
      .map((entry) => {
        const [sha, message = ''] = entry.split('\x1f');
        return { sha, message };
      }),
  );
  for (const [file, tag, compare] of [
    ['budgets.json', '[budget-increase-approved]', compareBudgets],
    ['api-surface.json', '[api-change-approved]', compareApi],
  ]) {
    // Only a genuinely absent file is bootstrapping; other git errors must fail.
    const files = git('ls-tree', '--name-only', base, '--', file);
    if (!files) {
      console.log(`Ratchet: initializing ${file} (absent at base).`);
      continue;
    }
    const old = JSON.parse(git('show', `${base}:${file}`));
    const current = JSON.parse(readFileSync(file, 'utf8'));
    const changes = compare(old, current);
    if (changes.length) {
      console.log(`${file}:\n${changes.join('\n')}`);
      if (!messages.includes(tag)) failures.push(`Requires ${tag}`);
    }
  }
  // Adding fixture files is fine; editing, renaming or deleting them is not.
  const fixtureChanges = git('diff', '--name-status', base, '--', ...FIXTURE_PATHS)
    .split('\n')
    .filter((line) => line && !line.startsWith('A'))
    .join('\n');
  if (fixtureChanges) {
    console.log(`Fixture changes:\n${fixtureChanges}`);
    if (!messages.includes('[fixtures-regenerated]'))
      failures.push('Requires [fixtures-regenerated]');
  }
  // The gates themselves: weakening them must be as visible as loosening a budget.
  const guardChanges = guardrailChanges(
    git('diff', '--name-status', base, '--', ...GUARDED_PATHS, 'src', 'ocaml', 'scripts'),
    JSON.parse(git('show', `${base}:package.json`)).scripts ?? {},
    JSON.parse(readFileSync('package.json', 'utf8')).scripts ?? {},
  );
  if (guardChanges.length) {
    console.log(`Guardrail changes:\n${guardChanges.join('\n')}`);
    if (!messages.includes('[guardrails-change-approved]'))
      failures.push('Requires [guardrails-change-approved]');
  }
  if (failures.length) throw new Error(failures.join('\n'));
  console.log(`Ratchet passed against ${base}.`);
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) run();
