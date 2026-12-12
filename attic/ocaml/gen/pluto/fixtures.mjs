import { writeFile } from 'node:fs/promises';

export async function writeHistoricalPluto({ jd, query, rad, meanEcliptic, wrap, nutation }) {
  const birth = 2407422.951375 - 2.929461392400348 / 86400;
  const centers = [
    birth,
    ...Array.from(
      { length: 86 },
      (_, i) => jd(1800 + i + '-01-03') + 23.75 + 11 * Math.sin(i * 2.39996323),
    ),
  ].sort((a, b) => a - b);
  const step = 0.025;
  const times = centers.flatMap((t) => [t - step, t, t + step]);
  // Geocentric leading TT-to-TDB periodic terms (seconds); use TT directly
  // for the observer table and the orientation of the mean ecliptic of date.
  const tdb = times.map((t) => {
    const g = (357.53 + 0.9856003 * (t - 2451545)) * rad;
    return t + (0.001658 * Math.sin(g) + 0.000014 * Math.sin(2 * g)) / 86400;
  });
  const vectors = await query('999', tdb, 'VECTORS');
  const observer = await query('999', centers, 'OBSERVER');
  const rows = centers.map((tt, i) => {
    const pos = [0, 1, 2].map((j) => {
      const k = 3 * i + j,
        r = vectors.rows[k];
      if (Math.abs(+r[0] - tdb[k]) > 2e-8) throw Error('unexpected vector epoch');
      return meanEcliptic(times[k], r.slice(2, 5).map(Number));
    });
    const row = observer.rows[i];
    if (Math.abs(+row[0] - tt) > 2e-8) throw Error('unexpected observer epoch');
    const q = +row[3],
      delta = wrap(pos[1][0] + nutation(tt) - q + 180) - 180;
    if (!Number.isFinite(delta) || Math.abs(delta) * 3600 > 0.5)
      throw Error('observer frame mismatch ' + delta);
    const speed = (wrap(pos[2][0] - pos[0][0] + 180) - 180) / (times[3 * i + 2] - times[3 * i]);
    return [tt, ...pos[1], speed, q];
  });
  const out = new URL('../../test/natal/pluto-horizons.json', import.meta.url);
  await writeFile(
    out,
    JSON.stringify(
      {
        target: '999',
        center: '500@399',
        sources: vectors.sources,
        columns: [
          'jd_tt',
          'mean_longitude_deg',
          'latitude_deg',
          'distance_au',
          'longitude_deg_per_day',
          'q31_longitude_deg',
        ],
        rows,
      },
      null,
      2,
    ) + '\n',
  );
  console.log('Pluto historical reference', rows.length, 'epochs');
}
