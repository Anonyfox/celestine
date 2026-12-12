"""Generate a geometric reference for every true Placidus frame in the Swiss grid.
uv run --with mpmath==1.3.0 python ocaml/test/houses/placidus_transit_reference.py
"""
import json
from pathlib import Path

import mpmath as mp

mp.mp.dps = 90
folder = Path(__file__).parent
grid = json.loads((folder / "cusps.json").read_text())


def intermediate_cusps(armc, latitude, obliquity):
    # Promote the exact same binary64 inputs used by the package.
    t, p, e = (mp.radians(mp.mpf(v)) for v in (armc, latitude, obliquity))
    mc = mp.atan2(mp.sin(t), mp.cos(e) * mp.cos(t))
    out = []
    for house in [11, 12, 2, 3]:
        lo, hi = mc, mc + mp.pi
        for _ in range(220):
            lon = (lo + hi) / 2
            # Rotate this ecliptic point into equatorial Cartesian coordinates.
            x, y, z = mp.cos(lon), mp.cos(e) * mp.sin(lon), mp.sin(e) * mp.sin(lon)
            # Sidereal angle still to rotate before this point transits.
            until_transit = mp.atan2(y * mp.cos(t) - x * mp.sin(t),
                                     x * mp.cos(t) + y * mp.sin(t))
            # At the geometric horizon, the point's dot product with zenith is zero.
            rise_to_transit = mp.acos(-mp.tan(p) * z / mp.hypot(x, y))
            if house in (11, 12):
                target = (house - 10) * rise_to_transit / 3
            else:
                target = mp.pi - (4 - house) * (mp.pi - rise_to_transit) / 3
            if until_transit < target:
                lo = lon
            else:
                hi = lon
        out.append(mp.degrees((lo + hi) / 2) % 360)
    return out


if __name__ == "__main__":
    rows = [[t, p, list(map(float, intermediate_cusps(t, p, grid["obliquity"])))]
            for t, p, system, *_ in grid["rows"]
            if system == "placidus" and abs(p) < 90 - grid["obliquity"]]
    (folder / "placidus-transits.json").write_text(json.dumps(
        dict(obliquity=grid["obliquity"], houses=[11, 12, 2, 3], rows=rows), indent=2) + "\n")
