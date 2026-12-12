import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { findAscendantSigns } from 'celestine/events';
import { size } from './size-event-timing.mjs';
import { withMainBuild } from './main-build.mjs';
const { cases } = JSON.parse(
  readFileSync(new URL('../../src/events/__fixtures__/ascendant-signs.json', import.meta.url)),
);
function error(fn) {
  let count = 0,
    max = 0;
  for (const c of cases) {
    const spans = fn(c.start, c.end, c.latitude, c.longitude);
    if (spans.length !== c.boundaries.length + 1) throw Error('Missing boundary');
    c.boundaries.forEach((v, i) => {
      if (v.sign !== spans[i + 1].sign) throw Error('Wrong sign');
      max = Math.max(max, 86400 * Math.abs(v.jd - spans[i + 1].start));
      count++;
    });
  }
  return { count, seconds: max };
}
await withMainBuild(async (dir, sha) => {
  const main = await import(pathToFileURL(join(dir, 'dist/events/index.js')));
  console.log(
    sha.slice(0, 12),
    'ERFA main / rewrite',
    error(main.findAscendantSigns),
    error(findAscendantSigns),
  );
  for (const [module, names] of [
    ['events', ['*', 'findAscendantSigns', 'getSignsDuring', 'findVoidOfCourseMoon']],
    ['time', ['*', 'localDayToUT', 'zoneFromTZif']],
  ])
    for (const name of names) {
      const old =
        name === 'zoneFromTZif'
          ? null
          : await size(
              name,
              join(dir, 'dist', name === 'localDayToUT' ? 'events' : module, 'index.js'),
            );
      console.log(
        module,
        name,
        'main / rewrite min and gzip bytes',
        old,
        await size(name, 'celestine/' + module),
      );
    }
});
