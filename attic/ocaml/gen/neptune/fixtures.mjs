import { writeFile } from 'node:fs/promises';

// Fourteen consecutive days span more than two revolutions of Triton.
// Epochs also cover the three Chebyshev joins and the body-centre solution's limits.
export async function writeNeptuneMotion({ query, rad, meanEcliptic, wrap }) {
  const anchors = [
    2378497.625, 2392500.274, 2414831.313, 2451538.629, 2488252.375, 2503000.943, 2524577.5,
  ];
  const centers = anchors.flatMap((a) => Array.from({ length: 14 }, (_, i) => a + i));
  for (const k of [-1, 0, 1]) {
    const join = 2451545 + (k * 365250 * 0.201) / 2;
    centers.push(join - 0.27, join, join + 0.42);
  }
  centers.sort((a, b) => a - b);
  const step = 0.005;
  const tdb = (tt) => {
    const g = (357.53 + 0.9856003 * (tt - 2451545)) * rad;
    return tt + (0.001658 * Math.sin(g) + 0.000014 * Math.sin(2 * g)) / 86400;
  };
  const margins = [-1, 1]
    .flatMap((sign) =>
      [0.2, 0.20025, 0.2005, 0.20075, 0.201, 0.20101].map((t) => 2451545 + sign * 365250 * t),
    )
    .sort((a, b) => a - b);
  async function rows(id, epochs) {
    const times = epochs.flatMap((t) => [t - step, t, t + step]);
    const requests = [...new Set(times)].sort((a, b) => a - b);
    const v = await query(id, requests.map(tdb), 'VECTORS');
    if (v.rows.length !== requests.length) throw Error('wrong row count');
    const vectors = new Map(
      requests.map((jd, i) => {
        const row = v.rows[i];
        if (Math.abs(+row[0] - tdb(jd)) > 2e-8) throw Error('wrong vector TT ' + jd + ' ' + row[0]);
        return [jd, meanEcliptic(jd, row.slice(2, 5).map(Number))];
      }),
    );
    const data = epochs.map((t, i) => {
      const [left, c, right] = times.slice(3 * i, 3 * i + 3).map((jd) => vectors.get(jd));
      return [t, ...c, (wrap(right[0] - left[0] + 180) - 180) / (times[3 * i + 2] - times[3 * i])];
    });
    return { id, sources: v.sources, rows: data };
  }
  const fixture = {
    center: '500@399',
    columns: ['jdTT', 'meanLongitude', 'meanLatitude', 'rangeAU', 'degreesPerDay'],
    body: await rows('899', centers),
    margins: await rows('8', margins),
  };
  await writeFile(
    new URL('../../test/accuracy/neptune-motion.json', import.meta.url),
    JSON.stringify(fixture, null, 2) + '\n',
  );
}
