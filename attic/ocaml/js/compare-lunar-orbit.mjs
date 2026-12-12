// Development-only comparison. Supply a Python interpreter with pyswisseph
// 2.10.3.2 installed. Neither Python nor Swiss Ephemeris ships in Celestine.
import { execFileSync } from 'node:child_process';
import { lunarOrbit, getPosition } from 'celestine/ephemeris';
const rows = JSON.parse(
  execFileSync(
    process.argv[2] ?? 'python3',
    [
      '-c',
      `
import json, math, swisseph as swe
flags = swe.FLG_MOSEPH | swe.FLG_NONUT | swe.FLG_TRUEPOS
rows = []
for i in range(2001):
    jd = 2415020.5 + 73049*i/2000 + (0.32*math.sin(2.4*i) if 0<i<2000 else 0)
    node = swe.calc(jd, swe.TRUE_NODE, flags)[0][0]
    apogee = swe.calc(jd, swe.OSCU_APOG, flags)[0][0]
    rows.append([jd, node, apogee])
print(json.dumps(rows))
`,
    ],
    { encoding: 'utf8' },
  ),
);
const angle = (a, b) => Math.abs(((a - b + 540) % 360) - 180);
for (const [name, column, body] of [
  ['ascendingNode', 1, 'TrueNorthNode'],
  ['apogee', 2, 'TrueLilith'],
]) {
  const old = [],
    current = [];
  for (const row of rows) {
    const t = row[0];
    old.push(angle(getPosition(body, t).longitude, row[column]));
    current.push(angle(lunarOrbit(t)[name], row[column]));
  }
  for (const [model, errors] of [
    ['periodic', old],
    ['osculating', current],
  ])
    console.log(
      name,
      model,
      rows.length,
      'max / RMS degrees',
      Math.max(...errors),
      Math.sqrt(errors.reduce((a, b) => a + b * b, 0) / rows.length),
    );
}
