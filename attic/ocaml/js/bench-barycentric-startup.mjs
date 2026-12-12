// Time the first query in fresh Node and native processes. Browser-neutral
// consumer bundles run on the same Node runtime as the published ESM graph.
import { execFileSync } from 'node:child_process';
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'esbuild';
import { gzipSync } from 'fflate';
import { withMainBuild } from './main-build.mjs';

const worker = fileURLToPath(new URL('./cold-ephemeris-worker.mjs', import.meta.url));
const option = (name) => {
  const i = process.argv.indexOf(name);
  if (i < 0) return null;
  if (!process.argv[i + 1] || process.argv[i + 1].startsWith('--')) throw Error('Expected value for ' + name);
  return process.argv[i + 1];
};
const median = (rows) => {
  const a = rows.toSorted((x, y) => x - y);
  return ((a[(a.length - 1) >> 1] + a[a.length >> 1]) / 2).toFixed(3);
};

// Trace the installed module graph in a separate process. The timed workers
// below use the ordinary loader without hooks or filesystem instrumentation.
function sourceGraph(entry, label) {
  const hook = `import { writeSync } from 'node:fs';
    export async function load(url, context, next) {
      const result = await next(url, context);
      if (url.startsWith('file:') && result.source != null)
        writeSync(1, Buffer.byteLength(result.source) + '\\n');
      return result;
    }`;
  const url = 'data:text/javascript,' + encodeURIComponent(hook);
  const boot = `import { register } from 'node:module'; register(${JSON.stringify(url)})`;
  const text = execFileSync(process.execPath, [
    '--import', 'data:text/javascript,' + encodeURIComponent(boot),
    '--input-type=module', '-e', 'await import(process.argv[1])', pathToFileURL(entry).href,
  ], { encoding: 'utf8' });
  const bytes = text.trim().split('\n').map(Number);
  console.log('installed graph', label, bytes.length, bytes.reduce((sum, n) => sum + n, 0));
}

async function neutralConsumer(entry, body, label, directory) {
  const names = body === 'Neptune' ? 'getNeptunePosition' : 'getAllPositions, CelestialBody';
  const result = await build({
    stdin: { contents: `export { ${names} } from ${JSON.stringify(entry)}`, resolveDir: process.cwd() },
    bundle: true, minify: true, platform: 'neutral', conditions: ['import'], format: 'esm',
    write: false, metafile: true, logLevel: 'silent',
  });
  const emitted = result.outputFiles[0].contents;
  const path = join(directory, label + '-' + body + '.mjs');
  await writeFile(path, emitted);
  const inputNames = Object.keys(result.metafile.inputs).filter((name) => name !== '<stdin>');
  const graphBytes = inputNames.reduce((sum, name) => sum + result.metafile.inputs[name].bytes, 0);
  console.log('graph', body, label, inputNames.length, graphBytes, emitted.length, gzipSync(emitted, { level: 9, mtime: 0 }).length);
  return path;
}

const js = (label, entry) => ({
  label, name: label + ' JS',
  query(body, speed) {
    return JSON.parse(execFileSync(process.execPath, [worker, pathToFileURL(entry).href, body, String(speed)], { encoding: 'utf8' }));
  },
});
const native = (label, binary) => ({
  label, name: label + ' native',
  query(body, speed) {
    const row = execFileSync(resolve(binary), [], { input: `Cold${body} ${speed}\n`, encoding: 'utf8' })
      .trim().split(' ').map(Number);
    if (row.length !== 3 || !row.every(Number.isFinite)) throw Error('Invalid native result');
    return { times: [null, row[0], null], score: row[2] };
  },
});

function measure(lanes, body, speed, format) {
  const n = lanes.length, rounds = 2 * n * Math.ceil(8 / n);
  const samples = lanes.map(() => []), scores = new Map();
  for (let r = 0; r < rounds; r++) {
    for (let k = 0; k < n; k++) {
      const i = ((r % n) + (r % (2 * n) < n ? k : n - k)) % n;
      const lane = lanes[i], start = performance.now();
      const {times, score} = lane.query(body, speed);
      samples[i].push([...times, performance.now() - start]);
      if (!Number.isFinite(score) || (scores.has(lane.label) && Math.abs(score - scores.get(lane.label)) > 1e-7))
        throw Error('Inconsistent ' + lane.label + ' ' + body + ' checksum');
      scores.set(lane.label, score);
    }
  }
  console.log('cold', format, body, speed, rounds, 'rounds; median ms: import / first query / combined / process start through exit');
  for (const [i, rows] of samples.entries())
    console.log(lanes[i].name, ...[0, 1, 2, 3].map((k) =>
      rows[0][k] === null ? '—' : median(rows.map((row) => row[k]))));
}

if (!process.argv[2]) throw Error('Expected previous ephemeris.js');
const entries = [
  ['previous', resolve(process.argv[2])],
  ['final', option('--current-js') ? resolve(option('--current-js')) : fileURLToPath(new URL('./dist/ephemeris.js', import.meta.url))],
];
const nativeLanes = [];
const ix = process.argv.indexOf('--native-workers');
if (ix >= 0) {
  if (!process.argv[ix + 2]) throw Error('Expected both native workers');
  nativeLanes.push(native('previous', process.argv[ix + 1]), native('final', process.argv[ix + 2]));
}
const neutral = process.argv.includes('--neutral');
async function compare(allEntries) {
  if (process.argv.includes('--groups')) {
    for (const speed of process.argv.includes('--both-speeds') ? [false, true] : [false]) {
      const byLane = allEntries.map(() => ({}));
      // Each group occupies every slot equally often in both directions. Each
      // query is a separate public batch, sharing prior lazy initialization.
      for (let round = 0; round < 16; round++) {
        for (let k = 0; k < allEntries.length; k++) {
          const i = (round + k) % allEntries.length;
          const result = JSON.parse(execFileSync(process.execPath, [
            worker, pathToFileURL(allEntries[i][1]).href, 'groups', String(speed), String(round),
          ], { encoding: 'utf8' }));
          for (const [group, ms] of Object.entries(result)) (byLane[i][group] ??= []).push(ms);
        }
      }
      for (const [i, groups] of byLane.entries())
        for (const [group, ms] of Object.entries(groups))
          console.log('group', allEntries[i][0], speed, group, median(ms));
    }
    return;
  }
  const directory = neutral && await mkdtemp(join(tmpdir(), 'celestine-cold-'));
  try {
    if (neutral) for (const [label, entry] of allEntries) sourceGraph(entry, label);
    for (const body of (option('--cold-bodies') ?? 'Catalog').split(',')) {
      if (!['Catalog', 'Neptune'].includes(body)) throw Error('Expected Catalog or Neptune');
      const lanes = [];
      for (const [label, entry] of allEntries)
        lanes.push(js(label, neutral ? await neutralConsumer(entry, body, label, directory) : entry));
      if (!neutral) lanes.push(...nativeLanes);
      for (const speed of process.argv.includes('--both-speeds') ? [false, true] : [false])
        measure(lanes, body, speed, neutral ? 'bundle' : 'package');
    }
  } finally {
    if (directory) await rm(directory, { recursive: true, force: true });
  }
}
if (process.argv.includes('--with-main')) {
  await withMainBuild((dir) => compare([['main', join(dir, 'dist/ephemeris/index.js')], ...entries]));
} else await compare(entries);
