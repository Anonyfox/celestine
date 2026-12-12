// Read the private generated tables without changing the Melange output.
// Keep every dimension that determines where the evaluator reads a new row.

const dir = new URL(
  '../_build/default/ocaml/js/generated/node_modules/celestine/',
  import.meta.url,
);
const load = (name) => import(new URL(name + '.js', dir));
const { get } = await load('immutable_table');
const { decode } = await load('chebyshev');
const result = {};
const sized = (a) => [a.length, ...a];
const spectrum = (a) => [a.length, ...a.flatMap(([x, y]) => [...sized(x), ...sized(y)])];
const polar = (a) => a.flatMap((axis) => [axis.length, ...axis.flatMap(sized)]);
const band = (b) => [
  b.carrier,
  b.patches.length,
  ...b.patches.flatMap((p) => [p.length, ...p.flatMap(sized)]),
];

for (const name of ['barycentric_earth', 'mars', 'saturn', 'venus']) {
  const table = get((await load(name + '_series')).orders);
  result[name] = [
    ...spectrum(table.high),
    table.bands.length,
    ...table.bands.flatMap(band),
    ...table.exact().flatMap(spectrum),
    ...spectrum(get(table.full)),
  ];
}
result.frequencies = get((await load('barycentric_series')).frequencies);
for (const name of ['uranus', 'neptune']) {
  result[name] = polar(get((await load(name + '_series')).orders));
}
result.jupiter = polar(get((await load('jupiter_model')).table));
for (const name of ['jupiter', 'saturn', 'neptune']) {
  const outer = name === 'neptune';
  const [waves, [patches]] = get(
    outer ? (await load('neptune_model')).model : (await load('giant_model'))[name],
  );
  result[name + '_state'] = [
    ...sized(outer ? [] : waves[0][1]),
    patches.patches.length,
    ...patches.patches.flatMap(([xyz]) => sized(xyz)),
  ];
}
result.moon = get((await load('moon_model')).tables).flatMap((rows) => [
  rows.length,
  ...rows.flatMap((r) => ('w' in r ? [r.a, r.p, r.w, r.rc, r.rs] : [r.i, r.j, r.k, r.n, r.a, r.r])),
]);
result.trig = [];
for (let k = -34; k <= 28; k++) {
  const x = k * (Math.PI / 32768);
  result.trig.push(Math.sin(x), Math.cos(x));
}
// Decimal tables are compared in OCaml syntax order, including their signs.
for (const name of ['earth_series', 'mercury_series', 'pluto_history', 'pluto_future']) {
  const { longitude, latitude, radius } = await load(name);
  result['direct_' + name] = [longitude, latitude, radius].flat(Infinity);
}
const solar = await load('solar_series');
result.direct_solar_series = [
  solar.longitude,
  solar.latitude,
  solar.origin,
  solar.motion,
  solar.excursion,
  solar.amplitude,
  solar.phase,
  solar.frequency,
].flat(Infinity);
result.direct_pluto_terms = (await load('pluto_terms')).pluto.flat(Infinity);
result.direct_neptune_state_data = (await load('neptune_state_data')).waves;
result.direct_solar_displacement = (await load('solar_displacement')).orders.flat(Infinity);
const lunar = await load('moon_series');
result.direct_moon_series = [
  lunar.mean_range_km,
  lunar.longitude_law,
  lunar.elongation_law,
  lunar.solar_anomaly_law,
  lunar.lunar_anomaly_law,
  lunar.latitude_argument_law,
].flat();
result.direct_small_body_series = [];
result.direct_small_body_extensions = [];
for (const name of ['chiron', 'ceres', 'pallas', 'juno', 'vesta']) {
  const central = (await load('small_body_series'))[name];
  result.direct_small_body_series.push(
    central.start,
    central.grain,
    central.quantum,
    central.scale,
    ...central.kepler,
  );
  const edges = (await load('small_body_extensions'))[name];
  for (const [e] of edges)
    result.direct_small_body_extensions.push(e.scale, ...e.kepler, e.start, e.grain, e.quantum);
  for (const [, ellipse, limit] of edges)
    result.direct_small_body_extensions.push(...ellipse, limit);
  for (const suffix of ['', '_early', '_late']) {
    const key = name + suffix;
    const model = (await load('small_body_' + (suffix ? 'extensions' : 'series')))[key];
    const out = [model.start, model.grain, model.quantum, model.scale];
    for (let i = 0; i < model.directory.length / 2; ++i) {
      for (const row of decode(model, i)) {
        out.push(row.start_day, row.length);
        let cursor = 0;
        for (const d of model.degrees) {
          out.push(...sized(row.coefficients.slice(cursor, cursor + d + 1)));
          cursor += d + 1;
        }
        if (cursor !== row.coefficients.length) throw new Error('Unconsumed axis data');
      }
    }
    result[key] = out;
  }
}
for (const [key, values] of Object.entries(result)) {
  if (!values.every(Number.isFinite)) throw new Error('Invalid output in ' + key);
}
console.log(JSON.stringify(result));
