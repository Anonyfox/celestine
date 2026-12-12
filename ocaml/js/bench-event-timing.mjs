import { execFileSync, spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import assert from 'node:assert/strict';
import * as now from 'celestine/events';
import {readFileSync} from 'node:fs';
import { localDayToUT, zoneFromTZif } from 'celestine/time';
import { withMainBuild } from './main-build.mjs';
const root = fileURLToPath(new URL('../..', import.meta.url));
execFileSync('dune', ['build', 'ocaml/bench/event_bench.exe'], { cwd: root });
// Optional positional arguments are a saved rewrite ESM entry and native worker.
const intervals = process.argv.includes('--intervals');
const pinned = intervals && zoneFromTZif(readFileSync(join(root,"ocaml/test/zoneinfo/Europe/Berlin")));
const [oldJs, oldNative] = process.argv.slice(2).filter((x) => x !== '--intervals');
if (intervals && oldJs) throw Error('Interval comparisons take no previous-worker arguments');
if (Boolean(oldJs) !== Boolean(oldNative))
  throw Error('Expected both previous JS and native paths');
const previous = oldJs ? await import(pathToFileURL(resolve(oldJs))) : null;
const workers = [
  join(root, '_build/default/ocaml/bench/event_bench.exe'),
  ...(oldNative ? [resolve(oldNative)] : []),
].map((bin) => {
  const child = spawn(bin, {cwd: root});
  return { child, reader: createInterface({ input: child.stdout })[Symbol.asyncIterator]() };
});
const start = 2460310.5,
  end = start + 180,
  w = { start, end };
const qs = ['Mercury', 'Mars', 'Saturn'].flatMap((moving) =>
  [15, 95, 220, 345].flatMap((longitude) =>
    [0, 90, 180].map((aspect) => ({ moving, target: { longitude }, aspect, orb: 2 })),
  ),
);
const sum = (n, p) => n + p.exact.length;
try {
  await withMainBuild(async (dir, sha) => {
    const main = await import(pathToFileURL(join(dir, 'dist/events/index.js')));
    console.log(
      process.version,
      process.arch,
      sha.slice(0, 12),
      'median ms/call, main / rewrite / native' +
        (previous ? ' / previous JS / previous native' : ''),
    );
    for (const [key, old, current] of intervals
      ? [
          [
            'civil',
            () => main.localDayToUT({ year: 2026, month: 3, day: 29 }, 'Europe/Berlin').hours,
            () => localDayToUT({ year: 2026, month: 3, day: 29 }, 'Europe/Berlin').hours,
          ],
          ['civil-pinned',()=>main.localDayToUT({year:2026,month:3,day:29},'Europe/Berlin').hours,
            ()=>localDayToUT({year:2026,month:3,day:29},pinned).hours],
          [
            'ascendant',
            () => main.findAscendantSigns(start, start + 1, 52.52, 13.405).length,
            (api) => api.findAscendantSigns(start, start + 1, 52.52, 13.405).length,
          ],
          [
            'signs',
            () =>
              main.getSignsDuring(start, start + 30).reduce((n, r) => n + r.ingresses.length, 0),
            (api) =>
              api.getSignsDuring(start, start + 30).reduce((n, r) => n + r.ingresses.length, 0),
          ],
          ...[30, 365].map((days) => [
            'void' + days,
            () => main.findVoidOfCourseMoon(start, start + days).length,
            (api) => api.findVoidOfCourseMoon(start, start + days).length,
          ]),
        ]
      : [
          [
            'station',
            () => main.findStations('Mercury', start, end).length,
            (api) => api.findStations('Mercury', start, end).length,
          ],
          [
            'moving',
            () => main.findAspectTimes('Moon', 'Sun', start, end, { angles: [90] }).length,
            (api) => api.findAspectTimes({ moving: 'Moon', target: 'Sun', aspect: 90 }, w).length,
          ],
          [
            'calendar',
            () =>
              qs.reduce(
                (s, q) =>
                  s +
                  main
                    .findTransitPasses(q.moving, q.target.longitude, q.aspect, q.orb, start, end)
                    .reduce((n, p) => n + p.exactJDs.length, 0),
                0,
              ),
            (api) => api.findAspectPasses(qs, w).reduce(sum, 0),
          ],
        ]) {
      const lanes = [
          old,
          () => current(now),
          null,
          ...(previous ? [() => current(previous), null] : []),
        ],
        expected = old(),
        samples = lanes.map(() => []),
        counts = [];
      async function trial(k, n) {
        if (k === 2 || k === 4) {
          const { child: worker, reader } = workers[k === 2 ? 0 : 1];
          worker.stdin.write(key + ' ' + n + '\n');
          return (await reader.next()).value.split(' ').map(Number);
        }
        let count = 0,
          t = performance.now();
        for (let i = 0; i < n; i++) count += lanes[k]();
        return [performance.now() - t, count];
      }
      for (let k = 0; k < lanes.length; k++) {
        let n = 1;
        while ((await trial(k, n))[0] < 12) n *= 2;
        counts[k] = n;
      }
      for (const order of previous
        ? Array.from({ length: 10 }, (_, i) =>
            Array.from({ length: 5 }, (_, j) => (i + (i < 5 ? j : 5 - j)) % 5),
          )
        : [
            [0, 1, 2],
            [2, 1, 0],
            [1, 2, 0],
            [0, 2, 1],
            [2, 0, 1],
            [1, 0, 2],
          ])
        for (const k of order) {
          const [ms, n] = await trial(k, counts[k]);
          if (key.startsWith('civil')) assert.ok(Math.abs(n / counts[k] - expected) < 1e-7);
          else assert.equal(n, counts[k] * expected);
          samples[k].push(ms / counts[k]);
        }
      console.log(
        key,
        expected,
        ...samples.map((a) => {
          a.sort((x, y) => x - y);
          return ((a[a.length / 2 - 1] + a[a.length / 2]) / 2).toFixed(intervals ? 6 : 3);
        }),
      );
    }
  });
} finally {
  for (const { child } of workers) {
    child.stdin.end();
    child.kill();
  }
}
