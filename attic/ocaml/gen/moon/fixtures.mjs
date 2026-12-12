import { readFile, writeFile } from 'node:fs/promises';

export async function writeLondonMoon({ query, rad, meanEcliptic, wrap, nutation }) {
  const dir = new URL('../../test/natal/', import.meta.url);
  const charts = JSON.parse(await readFile(new URL('swiss.json', dir)));
  const london = charts.find((r) => r.birth[0] === 1926);
  const tt = london.ut + london.deltaT / 86400;
  // Daily samples on either side cover one synodic month, with the exact birth at index 15.
  const epochs = Array.from({ length: 31 }, (_, i) => tt + i - 15);
  const tdb = epochs.map((t) => {
    const g = (357.53 + 0.9856003 * (t - 2451545)) * rad;
    return t + (0.001658 * Math.sin(g) + 0.000014 * Math.sin(2 * g)) / 86400;
  });
  const geometric = await query('301', tdb, 'VECTORS', 'NONE');
  const apparent = await query('301', tdb, 'VECTORS');
  const observer = await query('301', epochs, 'OBSERVER');
  const rows = epochs.map((t, i) => {
    const [g, a] = [geometric, apparent].map(({ rows }) => {
      if (Math.abs(+rows[i][0] - tdb[i]) > 2e-8) throw Error('unexpected vector epoch');
      return meanEcliptic(t, rows[i].slice(2, 5).map(Number))[0];
    });
    const q = Number(observer.rows[i][3]);
    if (
      Math.abs(Number(observer.rows[i][0]) - t) > 2e-8 ||
      !(Math.abs(wrap(a + nutation(t) - q + 180) - 180) * 3600 < 0.5)
    )
      throw Error('observer cross-check failed');
    return [t, g, a, q];
  });
  await writeFile(
    new URL('moon-horizons.json', dir),
    JSON.stringify(
      {
        target: '301',
        center: '500@399',
        sources: apparent.sources,
        columns: [
          'jd_tt',
          'geometric_longitude_deg',
          'apparent_longitude_deg',
          'q31_longitude_deg',
        ],
        rows,
      },
      null,
      2,
    ) + '\n',
  );
}
