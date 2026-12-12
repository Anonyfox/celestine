"""Cross-check the Lean model, both runtime conversions and Earth rotation in seconds.
Run after lake build in formal/, the preview build, and the fixture_reader build.
Pass --iers /path/to/finals2000A.all for additional daily Bulletin B observations.
"""
import argparse
import bisect
import datetime
import hashlib
import json
import math
import re
from fractions import Fraction as Q
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
SEC = 86400
ORIGIN = 2451545
YEAR = Q(1461, 4)
options = argparse.ArgumentParser(description=__doc__)
options.add_argument('--main', type=Path, default=ROOT/'dist/time/index.js', help='built main Time entry')
options.add_argument('--iers', type=Path)
args = options.parse_args()

def run(argv, data=None, cwd=ROOT):
    return subprocess.run(argv, cwd=cwd, input=data, text=True, capture_output=True,
                          check=True).stdout.splitlines()

pieces = [list(map(Q, line.split())) for line in
          run(['lake','env','lean','--run','ExportDeltaT.lean'], cwd=ROOT/'formal')]
ends = [p[1] for p in pieces]

# Verify the generated binary64 ordinates and the search index against
# the formal specification. Checking bracket endpoints certifies the
# index for every real year in each ceil(year-first) bucket.
data = (ROOT/'_build/default/ocaml/lib/time_knots_data.ml').read_text()
def table(name):
    raw = re.search(rf'let {name} = \[\|(.*?)\|\]',data,re.S)[1]
    return [Q(float(t)) for t in raw.replace(';',' ').split()]

linear = [p for p in pieces if 1800 <= p[0] < Q('2026.75')]
years = [p[0] for p in linear] + [linear[-1][1]]
ideal = [p[6] for p in linear] + [sum(linear[-1][6:])]
steps = table('steps')
fixture = ROOT / 'ocaml/test/time/affine-knots.tsv'
assert [(y, d*10**8) for y,d in zip(years,ideal,strict=True)] == [
    tuple(map(Q, line.split())) for line in fixture.read_text().splitlines() if not line.startswith('#')]
assert len(steps) == 2*(len(years)-1)
ys, ds = [1800.], [13.75612436]
for dy,dd in zip(steps[::2],steps[1::2],strict=True):
    ys.append(ys[-1]+float(dy))
    ds.append(ds[-1]+float(dd))
grid = Q(1,2**31)
for y, d, decoded_year, decoded_seconds in zip(years,ideal,ys,ds,strict=True):
    assert Q(decoded_year) == y and abs(Q(decoded_seconds)-d) <= Q(1,10**12)
    epoch = ORIGIN + (decoded_year-2000)*365.25
    assert Q(epoch + (decoded_seconds/SEC-2**-32)) == Q(epoch) + ((d/SEC)//grid)*grid
    assert math.floor(decoded_seconds * 2**31 / SEC) == (d/SEC)//grid
for name,y,d in [('first_tt', years[0], ideal[0]), ('last_tt', years[-1], ideal[-1])]:
    emitted = Q(float(re.search(rf'let {name} = ([^\s]+)', data)[1]))
    assert emitted == ORIGIN + (y-2000)*YEAR + ((d/SEC)//grid)*grid
buckets = []
for upper in range(1,len(years)-1):
    while len(buckets) < 228 and (upper == len(years)-2 or 1800.125+len(buckets) <= ys[upper+1]):
        buckets.append(upper)
bucket_origin = years[0] + Q(1,8)
assert len(buckets) == math.ceil(years[-1]-bucket_origin)+1
# The eighth-year shift leaves lookup edges away from both sets of knots.
# Include the proven decimal-year rounding error in both ownership checks.
shifted_years = [y+d/(YEAR*SEC) for y,d in zip(years,ideal,strict=True)]
for i,u in enumerate(buckets):
    assert 1 <= u < len(years)-1
    for axis in (years,shifted_years):
        lo,hi = bucket_origin+i-1-Q(2,10**12),bucket_origin+i+Q(2,10**12)
        assert axis[u-1] <= max(axis[0],lo) and min(axis[-1],hi) <= axis[u+1]

def delta(jd):
    year = 2000 + (jd - ORIGIN)/YEAR
    index = bisect.bisect_right(ends, year)
    lo, hi, origin, scale, tilt, pivot, *coeff = pieces[min(index,len(pieces)-1)]
    assert lo <= year <= hi
    x = (year-origin)/scale
    v = Q(0)
    for c in reversed(coeff):
        v = v*x + c
    return v + tilt*(year-pivot)

def jd(year):
    return ORIGIN + (year-2000)*YEAR

# The checked affine inverse supplies an exact UT oracle for TT instants
# within the fitted table, including instants on its shifted boundaries.
tt_knots = [jd(year) + d/SEC for year,d in zip(years,ideal,strict=True)]
def exact_fitted_ut(tt):
    i = min(bisect.bisect_right(tt_knots, tt)-1, len(linear)-1)
    w = (tt-tt_knots[i]) / (tt_knots[i+1]-tt_knots[i])
    return tt - (ideal[i] + w*(ideal[i+1]-ideal[i]))/SEC

def near(center):
    t = float(center)
    yield t
    for direction in [-1,1]:
        a = t
        for _ in range(32):
            a = math.nextafter(a, direction*math.inf)
            yield a
        for s in [0.01,1,60,3600,43200,86400]:
            yield t+direction*s/SEC

probes = set()
for k in ends[:-1]:
    ut = jd(k)
    for center in [ut, ut+delta(ut)/SEC]:
        probes.update(near(center))
# Exercise both sides of each interior annual lookup bucket, including
# non-knot bucket edges. A wrong candidate segment changes the rational oracle.
for year in range(1800,2028):
    probes.update(near(jd(year)))
    probes.update(near(jd(year + Q(1,8))))
# Hit the difficult binary64 cases deliberately. On one JD exponent bin,
# adding delta changes its rounded day increment at half an ULP. Isolate
# representative such thresholds, including both tie parities, on each
# side of each knot. Add neighboring representable UT and TT values.
ordinary_count = len(probes)
for k in ends[:-1]:
    for direction in [-1,1]:
        left, right = sorted([float(jd(k)), float(jd(k))+direction])
        a,b = delta(Q(left)),delta(Q(right))
        spacing = Q(math.ulp(left))*SEC
        n0 = math.ceil(min(a,b)/spacing-Q(1,2))
        n1 = math.floor(max(a,b)/spacing-Q(1,2))
        for n in {n0,n0+1,(n0+n1)//2,n1-1,n1}:
            if not n0 <= n <= n1:
                continue
            target = (n+Q(1,2))*spacing
            lo,hi = left,right
            while True:
                mid = lo + (hi-lo)*0.5
                if mid == lo or mid == hi:
                    break
                if (delta(Q(mid)) < target) == (a < b):
                    lo = mid
                else:
                    hi = mid
            for center in [lo,hi,float(Q(lo)+target/SEC)]:
                probes.add(center)
                for side in [-math.inf,math.inf]:
                    x = center
                    for _ in range(4):
                        x = math.nextafter(x,side)
                        probes.add(x)
print('probes: ordinary, additional rounding thresholds',ordinary_count,len(probes)-ordinary_count)
probes = sorted(probes)
groups = {'1657–1799': [], '1800–1899': [], '1900–1954': [], '1955–2026': []}
for name in ['historic_deltat.data','deltat.data']:
    doc = json.loads((ROOT/'src/time/__fixtures__/delta-t'/f'{name}.json').read_text())
    for y, seconds in doc['rows']:
        key = list(groups)[bisect.bisect_right([1800,1900,1955], y)]
        groups[key].append((float(jd(y)), seconds))
if args.iers:
    raw = args.iers.read_bytes()
    print('Bulletin B input SHA-256', hashlib.sha256(raw).hexdigest())
    # Since Jan 2017 TAI-UTC = 37 s. Stop at 2026-11-01, fixing this audit
    # period independently of the publisher's rolling file.
    fresh = groups['Bulletin B after model endpoint'] = []
    daily = groups['Bulletin B non-monthly 2017 through endpoint'] = []
    for line in raw.decode('ascii').splitlines():
        field = line[154:165].strip()  # final Bulletin B UT1-UTC, seconds
        if not field:
            continue
        mjd = int(float(line[7:15]))
        day = datetime.date(1858,11,17) + datetime.timedelta(days=mjd)
        if datetime.date(2017,1,1) <= day <= datetime.date(2026,11,1):
            t = mjd+2400000.5
            if t > jd(Q('2026.75')):
                fresh.append((t,69.184-float(field)))
            elif day.day != 1:
                daily.append((t,69.184-float(field)))
    assert fresh and daily

dates = sorted(set(probes).union(t for rows in groups.values() for t,_ in rows))
wire = ''.join(f'{t!r}\n' for t in dates)
js = """
import fs from 'node:fs';
const m = await import(process.argv[1]);
for (const jd of fs.readFileSync(0,'utf8').trim().split(/\\s+/).map(Number)) {
  console.log([m.deltaTAt(jd),m.toTT(jd),m.toUT(jd),m.toUT(m.toTT(jd)),m.toTT(m.toUT(jd))].join(' '));
}
"""
targets = {
    'main': ['node','--input-type=module','-e',js,args.main.resolve().as_uri()],
    'rewrite': ['node','--input-type=module','-e',js,'./ocaml/js/dist/time.js'],
    'native': [str(ROOT/'_build/default/ocaml/test/fixture_reader.exe'),'scales'],
}
observations = {}
for name, argv in targets.items():
    rows = {t: list(map(float,line.split())) for t,line in zip(dates,run(argv,wire),strict=True)}
    observations[name] = rows
    maxs = [0.0]*5
    for t in probes:
        offset, tt, ut, ut_cycle, tt_cycle = rows[t]
        tq, uq = Q(t), Q(ut)
        d = delta(tq)
        errors = [abs(Q(offset)-d), abs((Q(tt)-tq)*SEC-d),
                  abs((uq-tq)*SEC+delta(uq)), abs(ut_cycle-t)*SEC, abs(tt_cycle-t)*SEC]
        maxs = [max(old,float(e)) for old,e in zip(maxs,errors)]
    print(name,len(probes),'max seconds: model vs rational, forward vs rational, inverse residual vs rational, UT cycle, TT cycle',maxs)
    assert maxs[0] < 4e-9 and max(maxs[1:]) < 0.00004025
    fitted = [(rows[t][2],exact_fitted_ut(Q(t))) for t in probes
              if tt_knots[0] <= Q(t) <= tt_knots[-1]]
    worst = max(abs(Q(ut)-exact)*SEC for ut,exact in fitted)
    non_nearest = sum(abs(Q(ut)-exact) > abs(Q(float(exact))-exact) for ut,exact in fitted)
    other_ties = sum(ut != float(exact) for ut,exact in fitted) - non_nearest
    print(name,'fitted inverse: probes/max seconds/non-nearest/other equal ties',
          len(fitted),float(worst),non_nearest,other_ties)
    assert worst <= Q(20121,10**9)
    if name in ('native', 'rewrite'):
        assert non_nearest == 0, f'{name} missed a nearer UT on {non_nearest} audit inputs'
    for key, obs in groups.items():
        err = [rows[t][0]-v for t,v in obs]
        print(name,key,'rows/max/RMS',len(err),max(map(abs,err)),math.sqrt(sum(e*e for e in err)/len(err)))
print('rewrite/native maximum conversion difference, seconds',
      max(abs(x-y)*SEC for t in probes for x,y in zip(observations['rewrite'][t][1:],observations['native'][t][1:])))

# Show one observed collision and one skipped TT grid point for diagnosis.
r = observations['rewrite']
for kind,predicate in [('collision',lambda a,b:b==a),
                       ('skipped TT',lambda a,b:b-a>math.ulp(a))]:
    for t in probes:
        nxt = math.nextafter(t,math.inf)
        if nxt in r and predicate(r[t][1],r[nxt][1]):
            print(kind,'UT inputs',t,nxt,'TT outputs',r[t][1],r[nxt][1])
            break
    else:
        raise AssertionError('missing rounding witness: '+kind)

mismatches = [t for t in probes if observations['rewrite'][t][1:] != observations['native'][t][1:]]
print('cross-target timestamp mismatches',len(mismatches))
assert not mismatches, f'native and JS disagree at {mismatches[:8]}'
