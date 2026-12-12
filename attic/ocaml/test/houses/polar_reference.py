"""Generate polar ascendants from the horizon/ecliptic plane intersection.
uv run --with mpmath==1.3.0 python ocaml/test/houses/polar_reference.py
"""

import json
import math
from pathlib import Path
import mpmath as mp

mp.mp.dps = 90
eps = 23.5
rows = []
for sign in [1, -1]:
    meridian = 270.0 if sign == 1 else 90.0
    for lat_ulps in [1, 16, 512]:
        lat = sign * (66.5 - lat_ulps * math.ulp(66.5))
        for ra_ulps in [-4, 0, 3]:
            ra = meridian + ra_ulps * math.ulp(meridian)
            # Exact binary64 inputs promoted to high precision. In equatorial
            # coordinates the horizon normal is zenith, the ecliptic normal
            # is (0,-sin(e),cos(e)). Their cross product lies in both planes.
            t, p, e = (mp.radians(mp.mpf(x)) for x in (ra, lat, eps))
            zx, zy, zz = mp.cos(p) * mp.cos(t), mp.cos(p) * mp.sin(t), mp.sin(p)
            x = -mp.sin(e) * zz - mp.cos(e) * zy
            y = mp.cos(e) * zx
            z = mp.sin(e) * zx
            angle = mp.degrees(mp.atan2(y * mp.cos(e) + z * mp.sin(e), x)) % 360
            rows.append([ra, lat, float(angle) % 360])
Path(__file__).with_name("polar-ascendants.json").write_text(
    json.dumps(rows, indent=2) + "\n"
)


# Bisect the original semi-arc equation at high precision, independently of
# the production half-angle solver and its derivative.
def cusps(a, l, e):
    t, p, ep = map(lambda v: mp.radians(mp.mpf(v)), (a, l, e))
    q = mp.tan(p) * mp.tan(ep)
    out = []
    for angle, n in [(30, 1), (60, 2), (120, 2), (150, 1)]:
        base = t + mp.radians(angle)
        lo, hi = -mp.pi / 6, mp.pi / 6
        for i in range(160):
            m = (hi + lo) / 2
            if 3 * m > mp.asin(q * mp.sin(base + n * m)):
                hi = m
            else:
                lo = m
        ra = base + n * m
        out.append(
            float(mp.degrees(mp.atan2(mp.sin(ra), mp.cos(ep) * mp.cos(ra))) % 360)
        )
    return out


rows = []
for l in [1, -1]:
    for gap in [math.ulp(66.5), 1e-10, 1e-5, 0.5, 20]:
        for a in range(0, 360, 30):
            for shift in [0, 1e-6]:
                lat = l * (66.5 - gap)
                ra = a + shift
                rows.append([ra, lat, cusps(ra, lat, 23.5)])
Path(__file__).with_name("polar-placidus.json").write_text(
    json.dumps(rows, separators=(",", ":")) + "\n"
)
