"""Generate progression reference positions and geometric angles using Swiss Moshier."""

import json
from pathlib import Path
import swisseph as swe

rows = []
for birth, years, lat, lon in [
    (2415020.5, 33.25, 48, 10),
    (2451545.0, -4.5, -35, 142),
    (2460388.5, 0.125, 0, 0),
]:

    def positions(u):
        flags = swe.FLG_MOSEPH | swe.FLG_NONUT | swe.FLG_SPEED
        return [swe.calc_ut(u, k, flags)[0] for k in range(10)]

    def angles(u):
        return swe.houses_ex(u, lat, lon, b"E", swe.FLG_NONUT)[1][:2]

    natal = positions(birth)
    arc = (positions(birth + years)[0][0] - natal[0][0]) % 360
    for m, rate in [
        ("Secondary", 1),
        ("Minor", 27.321582),
        ("Tertiary", 12),
        ("SolarArc", 1),
    ]:
        u = birth + years * rate
        sky = positions(u)
        rows.append(
            dict(
                method=m,
                birth=birth,
                target=birth + years * 365.25,
                latitude=lat,
                longitude=lon,
                rates=[(sky[0] if m == "SolarArc" else p)[3] for p in sky],
                symbolic=u,
                angles=angles(u),
                rotated=[(v + arc) % 360 for v in angles(birth)],
                positions=(
                    [(p[0] + arc) % 360 for p in natal]
                    if m == "SolarArc"
                    else [p[0] for p in sky]
                ),
            )
        )
Path(__file__).with_name("swiss.json").write_text(json.dumps(rows, indent=2) + "\n")
