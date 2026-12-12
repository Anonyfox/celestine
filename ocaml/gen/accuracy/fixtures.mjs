import { readFile, writeFile } from 'node:fs/promises';
const out = new URL('../../test/accuracy/', import.meta.url);
export async function writeAudit({ jd, query, rad, meanEcliptic, wrap, nutation }) {
  const targets = {
    Sun: '10',
    Moon: '301',
    Mercury: '199',
    Venus: '299',
    Mars: '499',
    Jupiter: '599',
    Saturn: '699',
    Uranus: '799',
    Neptune: '899',
    Pluto: '999',
    Chiron: '2060;',
    Ceres: '1;',
    Pallas: '2;',
    Juno: '3;',
    Vesta: '4;',
  };
  const eclipses = JSON.parse(
    await readFile(
      new URL('../../../src/events/__fixtures__/nasa-eclipses-2026-2028.json', import.meta.url),
    ),
  ).events;
  const data = {
    center: '500@399',
    columns: [
      'jd_tt',
      'mean_apparent_longitude_deg',
      'mean_apparent_latitude_deg',
      'range_au',
      'longitude_deg_day',
    ],
    bodies: {},
  };
  const tdb = (t) => {
    const g = (357.53 + 0.9856003 * (t - 2451545)) * rad;
    return t + (0.001658 * Math.sin(g) + 0.000014 * Math.sin(2 * g)) / 86400;
  };
  for (const [name, id] of Object.entries(targets)) {
    const [start, end] =
      name === 'Moon' ? [1901, 2099] : name === 'Pluto' ? [1801, 2099] : [1801, 2199];
    const centers = Array.from(
      { length: 16 },
      (_, i) =>
        jd(Math.round(start + ((end - start) * i) / 15) + '-03-01') +
        83 * Math.sin(i * 2.39996323) +
        0.371,
    );
    if (name === 'Moon' || name === 'Sun') centers.push(...eclipses.map((r) => r.jd));
    if (name === 'Pluto')
      centers.push(
        2524143.6208194215,
        ...Array.from(
          { length: 32 },
          (_, i) => jd(2100 + Math.round((99 * i) / 31) + '-04-15') + 29 * Math.sin(2.4 * i),
        ),
      );
    centers.sort((a, b) => a - b);
    const times = centers.flatMap((t) => [t - 0.005, t, t + 0.005]);
    const v = await query(id, times.map(tdb), 'VECTORS');
    // Moon_model returns geometric range. Its angular coordinates are apparent.
    const geom = name === 'Moon' ? await query(id, centers.map(tdb), 'VECTORS', 'NONE') : null;
    const obs = await query(id, centers, 'OBSERVER');
    function vector(r, t) {
      if (Math.abs(+r[0] - tdb(t)) > 2e-8) throw Error('wrong vector epoch');
      return meanEcliptic(t, r.slice(2, 5).map(Number));
    }
    const rows = centers.map((t, i) => {
      const [a, c, b] = times.slice(3 * i, 3 * i + 3).map((u, j) => vector(v.rows[3 * i + j], u));
      const q = obs.rows[i];
      if (
        Math.abs(+q[0] - t) > 2e-8 ||
        !(Math.abs(wrap(c[0] + nutation(t) - Number(q[3]) + 180) - 180) * 3600 < 0.6)
      )
        throw Error('frame mismatch ' + name);
      return [
        t,
        c[0],
        c[1],
        geom ? vector(geom.rows[i], t)[2] : c[2],
        (wrap(b[0] - a[0] + 180) - 180) / (times[3 * i + 2] - times[3 * i]),
      ];
    });
    data.bodies[name] = { id, sources: v.sources, rows };
    console.log(name, rows.length);
  }
  await writeFile(new URL('catalog.json', out), JSON.stringify(data, null, 2) + '\n');
  // Differentiate the inertial vector before rotating it. Rotating each
  // position to its own equinox would add precession to the orbital velocity.
  const centers = [
    ...new Set([
      2451545,
      2448724.5,
      2440587.5,
      2459580.5,
      ...data.bodies.Moon.rows.map((r) => r[0]),
    ]),
  ].sort((a, b) => a - b);
  const h = 0.001,
    times = centers.flatMap((t) => [t - h, t, t + h]);
  const v = await query('301', times.map(tdb), 'VECTORS', 'NONE');
  const cross = ([x, y, z], [a, b, c]) => [y * c - z * b, z * a - x * c, x * b - y * a];
  const orbit = centers.map((tt, i) => {
    const positions = [0, 1, 2].map((j) => {
      const row = v.rows[3 * i + j];
      if (Math.abs(+row[0] - tdb(times[3 * i + j])) > 2e-8) throw Error('wrong orbital epoch');
      const [l, b, r] = meanEcliptic(tt, row.slice(2, 5).map(Number));
      return [
        Math.cos(l * rad) * Math.cos(b * rad),
        Math.sin(l * rad) * Math.cos(b * rad),
        Math.sin(b * rad),
      ].map((x) => x * r * 149597870.7);
    });
    const [a, r, b] = positions,
      velocity = a.map((x, j) => (b[j] - x) / ((times[3 * i + 2] - times[3 * i]) * 86400));
    const ang = cross(r, velocity),
      norm = Math.hypot(...r);
    const ecc = cross(velocity, ang).map((x, j) => x / 403503.2355 - r[j] / norm);
    return [tt, wrap(Math.atan2(ang[0], -ang[1]) / rad), wrap(Math.atan2(-ecc[1], -ecc[0]) / rad)];
  });
  await writeFile(
    new URL('lunar-orbit.json', out),
    JSON.stringify(
      { columns: ['jd_tt', 'ascending_node_deg', 'apogee_deg'], sources: v.sources, rows: orbit },
      null,
      2,
    ) + '\n',
  );
}
