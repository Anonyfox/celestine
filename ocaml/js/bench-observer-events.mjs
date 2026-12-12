import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import { createInterface } from 'node:readline';
import { join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { size } from './size-event-timing.mjs';
import { withMainBuild } from './main-build.mjs';
import { mainSky, referenceEvents } from './bench-observer-reference.mjs';

const [mode, beforePath, finalPath, binary, ...history] = process.argv.slice(2);
if (!['warm', 'moonrise', 'cold', 'size', 'accuracy'].includes(mode) || !beforePath || !finalPath || (['warm', 'moonrise', 'cold'].includes(mode) && !binary))
  throw Error('Expected warm|moonrise|cold|size|accuracy PREVIOUS_DIST FINAL_DIST [RELEASE_WORKER [HISTORICAL_DIST HISTORICAL_WORKER] ...]');
const old = resolve(beforePath), current = resolve(finalPath);
const start = 2460310.5;
const site = { latitude: 51.4779, longitude: -0.0015, elevation: 46 };
const queries = [['Sun', 'sunrise'], ['Moon', 'moonrise'], ['Sun', 'civil'], ['Moon', 'meridian']];
const median = (data) => {
  const values = data.toSorted((a, b) => a - b);
  return (values[(values.length - 1) >> 1] + values[values.length >> 1]) / 2;
};
const now = () => performance.now();
const identity = tt => tt;
const eventTime = event => event.jd;
const stats = (events, getTime = identity) => {
  let sum = 0;
  for (const event of events) sum += getTime(event) - start;
  return [events.length, sum];
};
const order = (round, n) => Array.from({ length: n }, (_, j) => (round + (round % (2 * n) < n ? j : n - j)) % n);

if (mode === 'accuracy') {
  const { cases } = JSON.parse(await readFile(new URL('../test/horizon/de440-events.json', import.meta.url), 'utf8'));
  const api = await import(pathToFileURL(join(current, 'events.js')));
  console.log('case events maxTTSeconds maxUTSeconds');
  for (const c of cases) {
    const result = c.type === 'altitude'
      ? api.findAltitudeCrossings(c.body, c.observer, c.startTT, c.endTT, c.horizon)
      : { events: api.findMeridianPassages(c.body, c.observer, c.startTT, c.endTT) };
    if (c.type === 'altitude') assert.equal(result.initial, c.initial);
    assert.deepEqual(result.events.map(e => e.kind), c.events.map(e => e.kind), c.id);
    const errors = ['jd', 'jdUT'].map(k => Math.max(0, ...result.events.map((e, i) => Math.abs(e[k] - c.events[i][k]) * 86400)));
    console.log(c.id, c.events.length, ...errors.map(seconds => seconds.toFixed(5)));
  }
  const { observeBody } = await import(pathToFileURL(join(current, 'ephemeris.js')));
  const bodies = ['Sun', 'Moon', 'Mercury', 'Venus', 'Mars', 'Jupiter', 'Saturn', 'Uranus', 'Neptune', 'Pluto', 'Chiron', 'Ceres', 'Pallas', 'Juno', 'Vesta'];
  let total = 0, maximum = 0;
  for (const body of bodies) for (const horizon of [-6, 'meridian']) {
    const stop = start + 2;
    const expected = referenceEvents(observeBody, body, site, start, stop, horizon, 288);
    const found = horizon === 'meridian' ? api.findMeridianPassages(body, site, start, stop)
      : api.findAltitudeCrossings(body, site, start, stop, horizon).events;
    assert.ok(expected.length > 0, body);
    assert.equal(found.length, expected.length, body);
    for (const [i, tt] of expected.entries()) {
      const kind = horizon === 'meridian'
        ? (Math.abs(observeBody(body, tt, site).hourAngle) < 90 ? 'upper' : 'lower')
        : (observeBody(body, tt + 1 / 1440, site).altitude > observeBody(body, tt - 1 / 1440, site).altitude ? 'rise' : 'set');
      assert.equal(found[i].kind, kind, body);
      const error = Math.abs(found[i].jd - tt) * 86400;
      assert.ok(error < 0.02, body + ' ' + horizon + ' ' + error);
      maximum = Math.max(maximum, error);
      total++;
    }
  }
  console.log('public-trajectory', bodies.length, 'bodies', total, 'events, max seconds', maximum.toFixed(5));
} else if (mode === 'size') {
  const previous = await import(pathToFileURL(join(old, 'events.js')));
  const previousNames = Object.keys(previous).join(', ');
  await withMainBuild(async (dir, sha) => {
    console.log('build entry min gzip');
    for (const [label, path, names] of [
      ['main-' + sha.slice(0, 12), join(dir, 'dist/events/index.js'), ['*']],
      ['previous', join(old, 'events.js'), ['*', 'findStations', 'findAspectTimes', 'findAspectPasses']],
      ['final', join(current, 'events.js'), ['previous-exports', '*', 'findStations', 'findAspectTimes', 'findAspectPasses', 'findAltitudeCrossings', 'findMeridianPassages']],
    ]) for (const name of names) console.log(label, name, ...await size(name === 'previous-exports' ? previousNames : name, path));
  });
} else if (mode === 'cold') {
  const worker = fileURLToPath(new URL('./cold-observer-worker.mjs', import.meta.url));
  for (const [body, horizon] of queries) {
    const rows = [[], []];
    for (let r = 0; r < 16; r++) for (const i of order(r, 2)) {
      const t = now();
      const raw = i === 0
        ? execFileSync(process.execPath, [worker, pathToFileURL(join(current, 'events.js')).href, body, horizon], { encoding: 'utf8' })
        : execFileSync(resolve(binary), [], { input: body + ' ' + horizon + ' 1 1\n', encoding: 'utf8' });
      const total = now() - t, fields = raw.trim().split(' ').map(Number);
      assert.ok(fields.every(Number.isFinite));
      rows[i].push(i === 0 ? [...fields, total] : [0, fields[0], fields[0], fields[1], fields[2], total]);
    }
    const [first] = rows[0];
    for (const samples of rows) for (const sample of samples) {
      assert.equal(sample[3], first[3]);
      assert.ok(Math.abs(sample[4] - first[4]) < 1e-6);
    }
    for (const [i, samples] of rows.entries()) {
      console.log(body, horizon, i === 0 ? 'JS' : 'native', ...[0, 1, 2, 5].map(k => median(samples.map(row => row[k])).toFixed(3)), samples[0][3]);
    }
  }
} else {
  const events = await import(pathToFileURL(join(current, 'events.js')));
  const previous = await import(pathToFileURL(join(old, 'ephemeris.js')));
  await withMainBuild(async (dir, sha) => {
    const sky = await mainSky(dir);
    if (history.length % 2) throw Error('Expected historical dist and native worker pairs');
    const builds = [events];
    const binaries = [binary];
    for (let i = 0; i < history.length; i += 2) {
      builds.push(await import(pathToFileURL(resolve(history[i], 'events.js'))));
      binaries.push(history[i + 1]);
    }
    const workers = binaries.map(path => {
      const child = spawn(resolve(path), [], {stdio: ['pipe', 'pipe', 'inherit']});
      return { child, reader: createInterface({input: child.stdout})[Symbol.asyncIterator]() };
    });
    const laneCount = 2 + builds.length + workers.length;
    const rounds = 2 * laneCount;
    console.log('Node', process.version, 'main', sha, 'milliseconds per search;', rounds, 'balanced rounds');
    const windows = mode === 'moonrise' ? [366] : [1, 366];
    const searches = mode === 'moonrise' ? [['Moon', 'moonrise']] : queries;
    try {
      for (const days of windows) for (const [body, horizon] of searches) {
        const stop = start + days;
        const comparisons = [
          () => referenceEvents(sky, body, site, start, stop, horizon),
          () => referenceEvents(previous.observeBody, body, site, start, stop, horizon),
          ...builds.map(api => () => horizon === 'meridian' ? api.findMeridianPassages(body, site, start, stop)
            : api.findAltitudeCrossings(body, site, start, stop, horizon).events),
        ];
        const getTimes = comparisons.map((_, lane) => lane < 2 ? identity : eventTime);
        const results = comparisons.map((run, lane) => run().map(getTimes[lane]));
        const [mainTimes, previousTimes, result] = results;
        const [count, sum] = stats(result);
        if (mode === 'moonrise') assert.equal(count, 707);
        else assert.ok(count > 0);
        const timingErrors = [mainTimes, previousTimes].map(times => {
          assert.equal(times.length, count, days + ' ' + body + ' ' + horizon);
          return Math.max(...times.map((tt, i) => Math.abs(tt - result[i]) * 86400));
        });
        const times = Array.from({length: laneCount}, () => []);
        const references = [...results, ...results.slice(2)].map(events => stats(events));
        for (const historical of results.slice(3)) assert.equal(historical.length, count);
        async function sample(lane, n) {
          let elapsed, checkedCount, checkedSum;
          if (lane >= comparisons.length) {
            const {child, reader} = workers[lane - comparisons.length];
            child.stdin.write([body, horizon, days, n].join(' ') + '\n');
            const line = await reader.next();
            assert.ok(!line.done);
            [elapsed, checkedCount, checkedSum] = line.value.split(' ').map(Number);
          } else {
            const t = now(); let c = 0, s = 0;
            for (let i = 0; i < n; i++) {
              const [events, checksum] = stats(comparisons[lane](), getTimes[lane]);
              c += events; s += checksum;
            }
            elapsed = now() - t; checkedCount = c / n; checkedSum = s / n;
          }
          assert.equal(checkedCount, references[lane][0]);
          assert.ok(Math.abs(checkedSum - references[lane][1]) < 1e-6 * count);
          return elapsed;
        }
        const calls = [];
        for (let lane = 0; lane < laneCount; lane++) {
          let n = 1;
          while (await sample(lane, n) < 20) n *= 2;
          calls.push(n);
        }
        for (let r = 0; r < rounds; r++) for (const i of order(r, laneCount))
          times[i].push(await sample(i, calls[i]) / calls[i]);
        console.log(days, body, horizon, count, ...times.map(t => median(t).toFixed(4)),
          ...timingErrors.map(d => d.toFixed(5)));
      }
    } finally { for (const {child} of workers) child.stdin.end(); }
  });
}
