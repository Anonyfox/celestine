// Keep the fresh consumer free of benchmark-runner and build-tool imports.
const [entry, body, speed, round] = process.argv.slice(2);
const start = performance.now();
const api = await import(entry);
const imported = performance.now();
const options = { includeSpeed: speed === 'true' };
if (body === 'groups') {
  const groups = [
    ['series', ['Sun', 'Mercury', 'Jupiter', 'Uranus', 'Pluto']],
    ['lunar', ['Moon', 'NorthNode', 'SouthNode', 'TrueNorthNode', 'TrueSouthNode', 'Lilith', 'TrueLilith']],
    ['barycentric', ['Venus', 'Mars', 'Saturn', 'Neptune']],
    ['minor', ['Chiron', 'Ceres', 'Pallas', 'Juno', 'Vesta']],
  ];
  const n = groups.length, timings = {};
  for (let k = 0; k < n; k++) {
    const [label, bodies] = groups[(Number(round) % n + (round % (2 * n) < n ? k : n - k)) % n];
    const start = performance.now();
    const points = api.getAllPositions(2451545, bodies, options);
    timings[label] = performance.now() - start;
    if (points.size !== bodies.length || !bodies.every((body) => points.has(body)))
      throw Error('Incomplete ' + label + ' group');
  }
  console.log(JSON.stringify(timings));
} else {
  const points =
    body === 'Neptune'
      ? api.getNeptunePosition(2451545, options)
      : api.getAllPositions(2451545, Object.values(api.CelestialBody), options);
  const finished = performance.now();
  const score = (p) => p.longitude + p.latitude + p.distance + p.longitudeSpeed + Number(p.isRetrograde);
  if (body === 'Catalog' && points.size !== 21) throw Error('Expected the complete catalog');
  const checksum = body === 'Neptune' ? score(points) : [...points.values()].reduce((s, p) => s + score(p), 0);
  if (!Number.isFinite(checksum)) throw Error('Non-finite ephemeris result');
  console.log(JSON.stringify({ times: [imported - start, finished - imported, finished - start], score: checksum }));
}
