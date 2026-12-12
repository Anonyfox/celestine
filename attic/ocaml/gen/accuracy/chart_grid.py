"""Emit independent Swiss Moshier references for a deterministic chart grid.
Run via the audit runner with pyswisseph 2.10.3.2 installed (development only).
"""

import json
import swisseph as swe

rows = []
for i in range(64):
    year, month, day = 1801 + (i * 397) // 63, 1 + (7 * i) % 12, 1 + (13 * i) % 28
    hour, minute, tz = (5 * i) % 24, (17 * i) % 60, (i % 25) - 12
    latitude, longitude = ((41 * i) % 169) - 84, ((67 * i) % 359) - 179
    birth = [year, month, day, hour, minute, 17, tz, latitude, longitude]
    ut = swe.julday(year, month, day, hour + minute / 60 + 17 / 3600 - tz)
    dt = swe.deltat(ut) * 86400
    tt = ut + dt / 86400
    planets = [
        swe.calc(tt, k, swe.FLG_MOSEPH | swe.FLG_NONUT | swe.FLG_SPEED)[0]
        for k in range(10)
    ]
    eps = swe.calc(tt, swe.ECL_NUT)[0][1]
    system = b"O" if abs(latitude) >= 90 - eps else b"P"
    cusps, _ = swe.houses_ex(ut, latitude, longitude, system, swe.FLG_NONUT)
    rows.append([birth, dt, planets, cusps])
print(json.dumps(rows))
