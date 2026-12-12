import { readFile, writeFile } from 'node:fs/promises';

export async function writeDiagnostics({ query, rad, meanEcliptic }) {
  const events = JSON.parse(
    await readFile(
      new URL('../../../src/events/__fixtures__/horizons-events.json', import.meta.url),
    ),
  );
  const tdb = (tt) => {
    const g = rad * (357.53 + 0.9856003 * (tt - 2451545));
    return tt + (0.001658 * Math.sin(g) + 0.000014 * Math.sin(2 * g)) / 86400;
  };
  function rowAt(row, t) {
    if (!row || Math.abs(Number(row[0]) - t) > 2e-8) throw Error('Unexpected Horizons epoch');
    return row;
  }
  const epochs = [2408207.2398623982, 2446782.7127802996, 2495026.7541705235];
  const geometry = {};
  for (const [body, id] of Object.entries({ Earth: '399', Venus: '299', Mars: '499' })) {
    const { rows, sources } = await query(id, epochs.map(tdb), 'VECTORS', 'NONE', '500@10');
    geometry[body] = {
      id,
      sources,
      rows: epochs.map((t, i) => [
        t,
        ...meanEcliptic(t, rowAt(rows[i], tdb(t)).slice(2, 5).map(Number)),
      ]),
    };
  }
  const rates = [];
  for (const nutation of [false, true]) {
    const centers = events
      .filter((r) => r.kind === 'ingress' && r.body === 'Venus')
      .map((r) => {
        const [a, b] = nutation ? r.bracket : r.bracketMean;
        return (a + b) / 2;
      })
      .sort((a, b) => a - b);
    const h = 0.025;
    const offsets = [-2, -1, 1, 2];
    const times = centers.flatMap((t) => offsets.map((k) => t + k * h));
    const { rows } = await query(
      '299',
      nutation ? times : times.map(tdb),
      nutation ? 'OBSERVER' : 'VECTORS',
    );
    for (const [i, t] of centers.entries()) {
      const l = offsets.map((k, j) => {
        const u = t + k * h,
          row = rowAt(rows[4 * i + j], nutation ? u : tdb(u));
        return nutation ? Number(row[3]) : meanEcliptic(u, row.slice(2, 5).map(Number))[0];
      });
      const arc = (a, b) => ((a - b + 540) % 360) - 180;
      rates.push([t, nutation, (8 * arc(l[2], l[1]) - arc(l[3], l[0])) / (12 * h)]);
    }
  }
  if (!rates.every((r) => Number.isFinite(r[2]))) throw Error('Nonfinite rate');
  await writeFile(
    new URL('../../test/accuracy/barycentric.json', import.meta.url),
    JSON.stringify({ geometry, venusIngressRates: rates }, null, 2) + '\n',
  );
}
