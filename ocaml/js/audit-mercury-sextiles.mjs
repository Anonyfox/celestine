// Reconstruct the reference independently of the library, then measure each layer.
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { getMercuryPosition, getSaturnPosition } from 'celestine/ephemeris';
import { findAspectTimes, findProgressedAspectTimes } from 'celestine/events';
import { toUT } from 'celestine/time';

const dir = new URL('../../src/events/__fixtures__/', import.meta.url);
const read = path => JSON.parse(readFileSync(new URL(path, dir)));
const wrap = x => ((x + 540) % 360) - 180;
const query = { moving: 'Mercury', target: 'Saturn', aspect: 60 };
const methods = [['Secondary', 1], ['Minor', 27.321582], ['Tertiary', 12]];

function cubic(times, values, t) {
  // Subtract a common longitude before interpolating to retain the small residual.
  return values[0] + values.reduce((sum, value, i) => sum + wrap(value - values[0]) *
    times.reduce((product, x, j) => i === j ? product : product * ((t - x) / (times[i] - x)), 1), 0);
}

export function sextiles() {
  const rows = read('horizons-events.json').filter(r => r.triplePassMoving);
  assert.equal(rows.length, 3);
  const samples = {199: new Map(), 699: new Map()};
  for (const file of readdirSync(new URL('requests/', dir))) {
    if (!file.endsWith('.json')) continue;
    const {params, rows} = read('requests/' + file);
    if (!samples[params?.COMMAND] || params.QUANTITIES !== '31' || params.TIME_TYPE !== 'TT' ||
        params.CENTER !== '500@399' || params.APPARENT !== 'AIRLESS') continue;
    params.TLIST.split(/\s+/).forEach((t, i) => samples[params.COMMAND].set(+t, +rows[i][3]));
  }
  const birth = toUT(rows[0].jd) - 10;
  return rows.map(r => {
    const [a, b] = r.bracket;
    const k = Math.round((a - r.predicted) / r.step);
    const times = [-1, 0, 1, 2].map(n => r.predicted + (n + k) * r.step);
    const series = id => {
      const values = times.map(x => samples[id].get(+x.toFixed(9)));
      assert.ok(values.every(Number.isFinite));
      return t => cubic(times, values, t);
    };
    const mercury = series(199), saturn = series(699);
    const residual = t => wrap(mercury(t) - saturn(t) - 60);
    let lo = a, hi = b;
    const sign = Math.sign(residual(lo));
    assert.equal(sign, -Math.sign(residual(hi)));
    while (true) {
      const mid = lo + (hi - lo) / 2;
      if (mid === lo || mid === hi) break;
      if (Math.sign(residual(mid)) === sign) lo = mid;
      else hi = mid;
    }
    const jd = Math.abs(residual(lo)) < Math.abs(residual(hi)) ? lo : hi;
    const m = getMercuryPosition(jd, {includeNutation: true});
    const s = getSaturnPosition(jd, {includeNutation: true});
    const events = findAspectTimes(query, {start: a - 1, end: b + 1});
    assert.equal(events.length, 1);
    const exact = events[0].jd;
    const rates = m.longitudeSpeed - s.longitudeSpeed;
    const targetSeconds = {};
    let mappingSeconds = 0;
    for (const [name, rate] of methods) {
      const age = t => birth + (toUT(t) - birth) * 365.25 / rate;
      const hits = findProgressedAspectTimes(name, birth, query, {start: age(a-1), end: age(b+1)});
      assert.equal(hits.length, 1);
      targetSeconds[name] = (hits[0].targetUT - age(jd)) * 86400;
      mappingSeconds = Math.max(mappingSeconds, Math.abs(hits[0].targetUT - age(exact)) * 86400);
    }
    // A positive timing contribution means a later crossing. A positive longitude
    // residual enters with opposite signs for the moving body and the target.
    const mercuryArcsec = wrap(m.longitude-mercury(jd))*3600;
    const saturnArcsec = wrap(s.longitude-saturn(jd))*3600;
    const minutesPerArcsec = (24 / rates) * (365.25 / 60);
    const secondaryMinutesByBody = {
      mercury: -mercuryArcsec * minutesPerArcsec,
      saturn: saturnArcsec * minutesPerArcsec,
    };
    return {jd, fixtureSeconds: (r.jd-jd)*86400,
      mercuryArcsec, saturnArcsec, secondaryMinutesByBody,
      degreesPerDay: rates, symbolicSeconds: (exact-jd)*86400,
      solverSeconds: 86400 * wrap(getMercuryPosition(exact).longitude-getSaturnPosition(exact).longitude-60)/rates,
      mappingSeconds, targetSeconds};
  });
}

async function liveLongitudes(id, times) {
  const url = new URL('https://ssd.jpl.nasa.gov/api/horizons.api');
  const params = {COMMAND:id, CENTER:'500@399', EPHEM_TYPE:'OBSERVER', QUANTITIES:'31',
    TIME_TYPE:'TT', TLIST_TYPE:'JD', TLIST:times.map(t=>t.toFixed(9)).join('\n'),
    CSV_FORMAT:'YES', EXTRA_PREC:'YES', APPARENT:'AIRLESS', REF_SYSTEM:'ICRF'};
  url.searchParams.set('format','json');
  for(const [key,value] of Object.entries(params)) url.searchParams.set(key,"'"+value+"'");
  const response = await fetch(url);
  assert.ok(response.ok, 'Horizons HTTP '+response.status);
  const {result,error} = await response.json();
  assert.ok(!error,error);
  const data = result.match(/\$\$SOE([\s\S]*?)\$\$EOE/);
  assert.ok(data, result);
  const values = data[1].trim().split('\n').map(s=>Number(s.split(',')[3]));
  assert.equal(values.length,times.length);
  assert.ok(values.every(Number.isFinite));
  return values;
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const rows = sextiles();
  if (process.argv.includes('--live')) {
    const times = rows.map(r=>r.jd);
    const mercury = await liveLongitudes('199',times), saturn = await liveLongitudes('699',times);
    rows.forEach((r,i)=>{
      r.liveResidualSeconds=wrap(mercury[i]-saturn[i]-60)*86400/r.degreesPerDay;
      // Use the live directions at the cubic epoch to cross-check interpolation.
      const options = {includeNutation: true};
      const scale = 86400 * 365.25 / (60 * r.degreesPerDay);
      r.liveSecondaryMinutesByBody = {
        mercury: -wrap(getMercuryPosition(r.jd, options).longitude - mercury[i]) * scale,
        saturn: wrap(getSaturnPosition(r.jd, options).longitude - saturn[i]) * scale,
      };
    });
  }
  console.log(JSON.stringify(rows, null, 2));
}
