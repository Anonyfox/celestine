"""Measure six secondary lunar returns and slow fixed-angle ingresses against JPL.

Run after building the rewrite with 'uv run --with pyerfa .../audit-returns.py'.
This development-only audit uses the geocentric Horizons observer convention
from scripts/events and independently removes IAU 2000A nutation in longitude.
"""
import json
import math
import subprocess
from pathlib import Path
from urllib.parse import urlencode

import erfa

ROOT = Path(__file__).resolve().parents[3]
JS = """
import { getMoonPosition } from './ocaml/js/dist/ephemeris.js';
import { findProgressedAspectTimes } from './ocaml/js/dist/events.js';
import { toTT } from './ocaml/js/dist/time.js';
const births=[2438761.125,2451545];
console.log(JSON.stringify(births.map(birth=>{
  const natalTT=toTT(birth), longitude=getMoonPosition(natalTT).longitude;
  const hits=findProgressedAspectTimes('Secondary',birth,
    {moving:'Moon',target:{longitude},aspect:0},{start:birth+1,end:birth+86*365.25});
  return {birth,natalTT,hits};
})));
"""
def wrap(x):
    return (x + 180) % 360 - 180

def positions(times, body="301"):
    ordered = sorted(set(times))  # Horizons returns TLIST rows chronologically.
    params = dict(COMMAND=body, CENTER="500@399", EPHEM_TYPE="OBSERVER", QUANTITIES="31",
                  TIME_TYPE="TT", TLIST_TYPE="JD", TLIST="\n".join(f"{t:.9f}" for t in ordered),
                  CSV_FORMAT="YES", EXTRA_PREC="YES", APPARENT="AIRLESS", REF_SYSTEM="ICRF")
    url = "https://ssd.jpl.nasa.gov/api/horizons.api?" + urlencode(
        {"format": "json", **{k: f"'{v}'" for k, v in params.items()}})
    data = json.loads(subprocess.check_output(
        ["curl", "-fsS", "--max-time", "50", "--retry", "2", url], text=True))
    block = data["result"].split("$$SOE")[1].split("$$EOE")[0].strip().splitlines()
    assert len(block) == len(ordered)
    by_time = {t: float(row.split(",")[3]) - math.degrees(erfa.nut00a(2451545., t-2451545.)[0])
            for t, row in zip(ordered, block)}
    return [by_time[t] for t in times]

def bisect(xs, values):
    # Local interpolation of independently queried longitudes. Coordinates are
    # seconds from the calculated event, avoiding large-JD cancellation.
    def at(x):
        return sum(y*math.prod((x-b)/(a-b) for b in xs if b!=a) for a, y in zip(xs,values))
    lo, hi = xs[0], xs[-1]
    sign = math.copysign(1, at(lo))
    assert at(lo)*at(hi)<0, "Horizons did not bracket the crossing"
    for _ in range(55):
        mid = (lo + hi) / 2
        if at(mid)*sign > 0:
            lo = mid
        else:
            hi = mid
    return (hi+lo)/2

cases = json.loads(subprocess.check_output(["node", "--input-type=module", "-e", JS], cwd=ROOT, text=True))
print("birth UT        return    age (years)    rewrite minus Horizons (symbolic s / secondary target min)")
for c in cases:
    assert len(c["hits"]) == 3
    xs = [-90., -30., 30., 90.]
    times = [c["natalTT"]] + [h["symbolicTT"]+dt/86400 for h in c["hits"] for dt in xs]
    lon = positions(times)
    for i, h in enumerate(c["hits"]):
        ys = [wrap(l-lon[0]) for l in lon[1+4*i:5+4*i]]
        err = -bisect(xs,ys)
        # Within this subsecond residual the derivative of TT vs UT changes
        # secondary error by far less than the printed 0.001 minute.
        print(f'{c["birth"]:12.3f} {i+1:8d} {(h["targetUT"]-c["birth"])/365.25:14.8f} {err:12.5f} {err*365.25/60:14.3f}')

# Preserve the original Pluto case when the ephemeris changes. Pick the worst
# stored Neptune ingress dynamically, reporting its TT to make it reproducible.
def node(source, values=None):
    return json.loads(subprocess.check_output(
        ["node", "--input-type=module", "-e", source, json.dumps(values)], cwd=ROOT, text=True))

ingresses = node("""
import {readFileSync} from 'node:fs';
import {findSignIngresses} from './ocaml/js/dist/events.js';
import {getPlutoPosition,getNeptunePosition} from './ocaml/js/dist/ephemeris.js';
const fixtures=JSON.parse(readFileSync('src/events/__fixtures__/horizons-events.json'));
console.log(JSON.stringify(['Pluto','Neptune'].map(body=>{
  const get=body==='Pluto'?getPlutoPosition:getNeptunePosition;
  const rows=fixtures.filter(r=>r.kind==='ingress'&&r.body===body).map(r=>{
    const ref=r.jdMean, hits=findSignIngresses(body,ref-0.2,ref+0.2);
    if(hits.length!==1||hits[0].target!==r.angle)throw Error('wrong crossing');
    const actual=hits[0].jd, p=get(ref);
    return {body,ref,actual,angle:r.angle,rate:p.longitudeSpeed,
      longitude:p.longitude,atRoot:get(actual).longitude};
  });
  return body==='Pluto'?rows.find(r=>r.ref===2475842.273605928):
    rows.reduce((a,b)=>Math.abs(a.actual-a.ref)>=Math.abs(b.actual-b.ref)?a:b);
})));
""")
for p in ingresses:
    ref, actual, angle = p["ref"], p["actual"], p["angle"]
    body_id = {"Pluto":"999","Neptune":"899"}[p["body"]]
    xs = [-7200.,-1800.,0.,1800.,7200.]
    lons = positions([ref+x/86400 for x in xs] + [actual],body_id)
    ys = [wrap(l-angle) for l in lons[:len(xs)]]
    coarse = ref + bisect(xs,ys)/86400
    # Confirm the interpolated root with a fresh, narrow Horizons bracket.
    # Horizons' reported longitude is quantized; the two-second samples
    # also give an observed bound independent of the wide interpolation.
    narrow = [-2.,2.]
    vals = [wrap(l-angle) for l in positions([coarse+x/86400 for x in narrow],body_id)]
    root = coarse + bisect(narrow,vals)/86400
    target = node("""
import {toUT} from './ocaml/js/dist/time.js';
import {targetDate} from './ocaml/js/dist/progressions.js';
const t=JSON.parse(process.argv[1]), birth=toUT(t[0])-10;
console.log(JSON.stringify(t.map(tt=>targetDate('Secondary',birth,toUT(tt)))));
""", [ref,actual,root])
    at_root = wrap(p["atRoot"]-angle)*3600
    print(f'{p["body"]} mean-equinox ingress at {angle:g} degrees')
    print(f'fixture TT {ref:.9f}; Horizons TT {root:.9f}; rewrite TT {actual:.9f}')
    print(f'fresh Horizons minus fixture {(root-ref)*86400:+.3f} symbolic s')
    print(f'rewrite minus fixture {(actual-ref)*86400:+.3f} symbolic s, {(target[1]-target[0]):+.6f} secondary target d')
    print(f'rewrite minus Horizons {(actual-root)*86400:+.3f} symbolic s, {(target[1]-target[2]):+.6f} secondary target d')
    print(f'position offset at fixture {wrap(p["longitude"]-lons[2])*3600:+.6f} arcsec, model rate {p["rate"]:+.8f} deg/d, Horizons rate {(ys[3]-ys[1])*24:+.8f} deg/d')
    print(f'at rewrite root: model minus requested {at_root:+.9f} arcsec; Horizons minus requested {wrap(lons[-1]-angle)*3600:+.6f} arcsec')
    print(f'fresh Horizons absolute bracket {coarse:.9f} TT ±2 s; half-width in secondary target time ~12 min')
