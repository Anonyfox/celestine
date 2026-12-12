// Run with each Node version after building main and the preview. Rotate all
// implementations through each timing slot. IPC is outside the clocks.
import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { withMainBuild } from './main-build.mjs';

const main = await withMainBuild(async (temp, sha) => {
  console.log('Baseline main', sha.slice(0, 12));
  return import(pathToFileURL(join(temp, 'dist/ephemeris/index.js')).href);
});

const root = fileURLToPath(new URL('../..', import.meta.url));
const option = (name) => {
  const index = process.argv.indexOf(name);
  if (index < 0) return null;
  const value = process.argv[index + 1];
  if (!value || value.startsWith('--')) throw Error('Expected value for ' + name);
  return value;
};
const currentJs = option('--current-js');
const port = currentJs
  ? await import(pathToFileURL(resolve(currentJs)))
  : await import('celestine/ephemeris');
const currentNative = option('--current-native');
// The opam package ships the release profile. Development builds use opaque
// modules, which suppress cross-module inlining in the harmonic loops.
const nativeBuild = join(root, '.cache', 'bench-ephemeris-release');
const workerPath = 'ocaml/bench/ephemeris_bench.exe';
if (!currentNative) {
  execFileSync('dune', ['build', '--profile', 'release', '--build-dir', nativeBuild, workerPath], {
    cwd: root,
  });
  console.log('Native release profile');
}
const previousNative = option('--previous-native');
const previousJs = option('--previous-js');
if (previousJs && !previousNative) throw Error('--previous-js requires --previous-native');
const previous = previousJs ? await import(pathToFileURL(resolve(previousJs))) : null;
const historicalNative = option('--historical-native');
const historicalJs = option('--historical-js');
if ((historicalJs || historicalNative) && !(historicalJs && historicalNative && previous))
  throw Error('A historical comparison requires both historical and previous JS/native pairs');
const historical = historicalJs ? await import(pathToFileURL(resolve(historicalJs))) : null;
function nativeWorker(binary) {
  const process = spawn(binary, [], { cwd: root, stdio: ['pipe', 'pipe', 'inherit'] });
  const reader = createInterface({ input: process.stdout })[Symbol.asyncIterator]();
  return { process, reader };
}
const currentWorker = nativeWorker(
  currentNative ? resolve(currentNative) : join(nativeBuild, 'default', workerPath),
);
const lanes = [
  { title: 'main', api: main },
  { title: 'rewrite', api: port },
  { title: 'native-wall', worker: currentWorker, reference: port },
];
if (previousNative)
  lanes.push({
    title: 'previous-native-wall',
    worker: nativeWorker(resolve(previousNative)),
    reference: previous ?? port,
  });
if (previous) lanes.push({ title: 'previous-JS', api: previous });
if (historical) {
  lanes.push({
    title: 'historical-native-wall',
    worker: nativeWorker(resolve(historicalNative)),
    reference: historical,
  });
  lanes.push({ title: 'historical-JS', api: historical });
}
const outside = process.argv.includes('--outside');
const dates = outside
  ? Array.from({ length: 512 }, (_, i) => {
      const d = 0.003 + 3652.5 * (Math.floor(i / 2) / 255) ** 2;
      return i % 2 ? 2524594 + d : 2378497 - d;
    })
  : Array.from({ length: 512 }, (_, i) => 2378497 + i * (146097 / 511));
const score = (p) =>
  p.longitude + p.latitude + p.distance + p.longitudeSpeed + Number(p.isRetrograde);
// Each implementation occupies every clock slot in forward and reverse order.
const width = lanes.length;
const rounds = width <= 4 ? 12 : 2 * width;
const orders = Array.from({ length: 2 * width }, (_, round) =>
  Array.from(
    { length: width },
    (_, i) => ((round % width) + (round < width ? i : width - i)) % width,
  ),
);
const median = (xs) => {
  const s = xs.toSorted((a, b) => a - b);
  return (s[(s.length - 1) >> 1] + s[s.length >> 1]) / 2;
};

function workload(api, body, includeSpeed) {
  const options = { includeSpeed };
  if (body === 'Ten' || body === 'Catalog' || body === 'Minor') {
    const bodies =
      body === 'Minor'
        ? ['Chiron', 'Ceres', 'Pallas', 'Juno', 'Vesta']
        : body === 'Ten'
          ? port.DEFAULT_BODIES.slice(0, 10)
          : Object.values(port.CelestialBody);
    if (body === 'Catalog') {
      assert.equal(bodies.length, 21);
      assert.deepEqual(new Set(Object.values(api.CelestialBody)), new Set(bodies));
      assert.deepEqual([...api.getAllPositions(dates[0], bodies, options).keys()], bodies);
    }
    return (tt) => {
      let total = 0;
      for (const p of api.getAllPositions(tt, bodies, options).values()) total += score(p);
      return total;
    };
  }
  if (body === 'Pair' && api.atTT)
    return (tt) => {
      const epoch = api.atTT(tt, options);
      return score(epoch.sun()) + score(epoch.mercury());
    };
  if (body === 'Pair')
    return (tt) =>
      score(api.getSunPosition(tt, options)) + score(api.getMercuryPosition(tt, options));
  const f = api['get' + body + 'Position'];
  return (tt) => score(f(tt, options));
}
try {
  console.log(
    process.version,
    process.platform,
    process.arch,
    'median µs/call,',
    rounds,
    'balanced rounds',
  );
  console.log('Body speed', ...lanes.map((lane) => lane.title), 'native-CPU paired-rewrite/main');
  const cases = [];
  const requested = process.argv.indexOf('--bodies');
  const bodies =
    requested >= 0
      ? process.argv[requested + 1].split(',')
      : previous
        ? process.argv.includes('--barycentric')
          ? ['Venus', 'Mars', 'Saturn', 'Ten', 'Catalog']
          : process.argv.includes('--speed-comparison')
            ? ['Mercury', 'Ten']
            : ['Mars', 'Ten', 'Catalog']
        : process.argv.includes('--speed-comparison')
          ? ['Mercury', 'Ten', 'Catalog']
          : process.argv.includes('--catalog')
            ? ['Moon', 'Mars', 'Pluto', 'Chiron', 'Pallas', 'Ten', 'Catalog']
            : ['Sun', 'Mercury', 'Pair'];
  for (const body of bodies)
    for (const speed of [false, true]) {
      const functions = lanes.map((lane) => lane.api && workload(lane.api, body, speed));
      async function sample(k, n) {
        const { worker } = lanes[k];
        if (worker) {
          worker.process.stdin.write(`${outside ? 'outside ' : ''}${body} ${speed} ${n}\n`);
          const { value } = await worker.reader.next();
          assert.ok(value, 'native worker exited');
          return value.split(' ').map(Number);
        }
        let sum = 0;
        const f = functions[k];
        const start = performance.now();
        for (let i = 0; i < n; i++) sum += f(dates[i & 511]);
        return [performance.now() - start, 0, sum];
      }
      const counts = [],
        wall = lanes.map(() => []),
        cpu = [],
        ratios = [];
      const references = new Map();
      for (const [k, lane] of lanes.entries())
        if (lane.api) references.set(lane.api, (await sample(k, 512))[2] / 512);
      for (let k = 0; k < wall.length; k++) {
        let n = 512;
        while ((await sample(k, n))[0] < 20) n *= 2;
        counts.push(n);
      }
      cases.push({
        body,
        speed,
        wall,
        cpu,
        ratios,
        run: async (r) => {
          for (const k of orders[r % orders.length]) {
            const [ms, processMs, sum] = await sample(k, counts[k]);
            assert.ok(
              Math.abs(sum / counts[k] - references.get(lanes[k].api ?? lanes[k].reference)) < 1e-7,
            );
            wall[k].push((ms * 1000) / counts[k]);
            if (lanes[k].worker === currentWorker) cpu.push((processMs * 1000) / counts[k]);
          }
          ratios.push(wall[1][r] / wall[0][r]);
        },
      });
    }
  // Calibrate every workload first. Rotate workloads as well as implementations
  // so a warm-up or a change in host load does not belong to one speed mode.
  for (let r = 0; r < rounds; r++) {
    for (let i = 0; i < cases.length; i++) await cases[(r + i) % cases.length].run(r);
  }
  for (const { body, speed, wall, cpu, ratios } of cases) {
    console.log(body, speed, ...[...wall, cpu, ratios].map((xs) => median(xs).toFixed(3)));
    if (process.argv.includes('--paired')) {
      for (const [k, lane] of lanes.entries()) {
        if (k === 1 || k === 2) continue;
        const final = wall[lane.worker ? 2 : 1];
        const relative = final.map((value, round) => value / wall[k][round]);
        const faster = relative.filter((ratio) => ratio < 1).length;
        console.log(
          'paired',
          body,
          speed,
          lane.title,
          median(relative).toFixed(4),
          faster + '/' + rounds,
        );
      }
    }
  }
} finally {
  for (const { worker } of lanes) {
    worker?.process.stdin.end();
    worker?.process.kill();
  }
}
