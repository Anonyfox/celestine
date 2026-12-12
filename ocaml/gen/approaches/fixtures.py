"""Generate independent spherical-disk contact and separation references (Skyfield / DE440)."""
import hashlib
import json
from pathlib import Path
import sys

import numpy as np
from skyfield.api import load, load_file, wgs84

kernel = Path(sys.argv[1])
assert hashlib.sha256(kernel.read_bytes()).hexdigest() == "a4ce9bf9b3282becc9f4b2ac3cebe03a2ae7599981aabd7265fd8482fff7c4b5"
eph = load_file(str(kernel))
ts = load.timescale(builtin=True)


def case(name, site, bodies=("Moon", "Mars"), day=(2022, 12, 8), days=1, cadence=2):
    origin = eph["earth"]
    if site:
        origin += wgs84.latlon(*site)
    targets = [eph[b if b in ("Moon", "Sun") else b + " barycenter"] for b in bodies]
    radii = {"Moon": 1737.4, "Mars": 3389.5, "Sun": 695700., "Jupiter": 69911., "Saturn": 58232.}
    def geometry(jd):
        at = origin.at(ts.tt_jd(jd))
        a, b = [at.observe(target).apparent() for target in targets]
        sep = a.separation_from(b).degrees
        rm, rp = [np.rad2deg(np.arcsin(radius / pos.distance().km))
                  for radius, pos in zip([radii[k] for k in bodies], [a, b])]
        return sep, sep - rm - rp, sep - abs(rm - rp)
    start = float(ts.utc(*day).tt)
    grid = np.linspace(start, start + days, days * 1440 // cadence + 1)
    values = np.concatenate([geometry(chunk) for chunk in np.array_split(grid, 1 + len(grid) // 4000)], axis=1)
    events = []
    for i in np.flatnonzero((values[0][1:-1] < values[0][:-2]) & (values[0][1:-1] < values[0][2:])) + 1:
        lo, hi = grid[i-1], grid[i+1]
        for _ in range(34):
            a, b = (2*lo+hi)/3, (lo+2*hi)/3
            f, g = geometry(np.array([a,b]))[0]
            if f < g: hi = b
            else: lo = a
        t = float((lo+hi)/2)
        events.append(["closest", t, float(geometry(t)[0])])
    if bodies[0] == "Moon" and site:
        for idx, kinds in [(1, ("externalIngress","externalEgress")), (2, ("internalIngress","internalEgress"))]:
            for i in np.flatnonzero(np.signbit(values[idx][:-1]) != np.signbit(values[idx][1:])):
                lo, hi = grid[i], grid[i+1]
                for _ in range(25):
                    mid = (lo+hi)/2
                    if (geometry(mid)[idx] < 0) == (values[idx][i] < 0): lo = mid
                    else: hi = mid
                t = float((lo+hi)/2)
                events.append([kinds[int(values[idx][i]<0)], t, float(geometry(t)[0])])
    for event in events:
        instant = ts.tt_jd(event[1])
        altitude = None
        if site:
            altitude = float(origin.at(instant).observe(targets[1]).apparent().altaz()[0].degrees)
        event.extend([altitude, float(instant.ut1), bool(geometry(event[1])[1] < 0)])
    return dict(name=name, site=site, bodies=bodies, start=start, end=start+days, events=sorted(events,key=lambda e:e[1]))


cases = [case("Greenwich", (51.4779,-0.0015)), case("Sydney", (-33.87,151.21)),
         case("grazing-limb", (31.258,0)), case("below-horizon", (0,150)),
         case("geocentric", None), case("great-conjunction", None, ("Jupiter","Saturn"), (2020,12,20), 3)]
# Split at an independently determined TT just inside the external ingress.
boundary = cases[0]["events"][0][1] + 5 / 86400
for name, lo, hi in [("before-ingress", cases[0]["start"], boundary),
                     ("after-ingress", boundary, cases[0]["end"])]:
    cases.append(dict(cases[0], name=name, start=lo, end=hi,
                      events=[e for e in cases[0]["events"] if lo <= e[1] < hi]))

cases.extend([
    case("total-solar", (32.78,-96.8), ("Moon","Sun"), (2024,4,8)),
    case("annular-solar", (35.08,-106.65), ("Moon","Sun"), (2023,10,14)),
    case("triple-conjunction", None, ("Jupiter","Saturn"), (1980,12,1), 300, 30),
    case("year-of-mars", (51.4779,-0.0015), day=(2022,1,1), days=365, cadence=8),
    case("outer-planets-local", (51.4779,-0.0015), ("Jupiter","Saturn"), (2020,12,1), 45, 4)
])

if __name__ == "__main__":
    from body_centres import update
    for fixture in cases:
        if fixture["bodies"] == ["Jupiter", "Saturn"]:
            update(fixture)
    path = Path(__file__).resolve().parents[2] / "test/approaches/de440.json"
    path.write_text(json.dumps(cases, indent=2) + "\n")
