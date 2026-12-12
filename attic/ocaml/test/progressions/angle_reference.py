"""Regenerate with uv run --with pyswisseph==2.10.3.2 python angle_reference.py."""

from functools import lru_cache
import json
import math
from pathlib import Path
import swisseph as swe

birth = 2451545.0
flags = swe.FLG_MOSEPH | swe.FLG_NONUT
rates = {"Secondary": 1, "Tertiary": 12, "Minor": 27.321582, "SolarArc": 1}


def axis_at(t, axis, lat, lon):
    _, (asc, mc, armc, *_) = swe.houses_ex(t, lat, lon, b"O", swe.FLG_NONUT)
    # Swiss orients polar house cusps by quadrant. Choose the geometric
    # intersection by its ecliptic y component, proportional to cos(ARMC).
    if math.sin(math.radians(asc)) * math.cos(math.radians(armc)) < 0:
        asc += 180
    return (
        dict(ascendant=asc, midheaven=mc, descendant=asc + 180, imumCoeli=mc + 180)[
            axis
        ]
        % 360
    )


def sun(t):
    return swe.calc_ut(t, swe.SUN, flags)[0][0]


def case(axis, policy, method, lat, lon, years, aspect=None, start_year=0):
    rate = rates[method]
    clock = 1 if policy == "solar-arc" else rate
    natal = axis_at(birth, axis, lat, lon)
    natal_sun = sun(birth)

    @lru_cache(maxsize=None)
    def angle(t):
        if policy == "solar-arc":
            return (natal + sun(t) - natal_sun) % 360
        return axis_at(t, axis, lat, lon)

    levels = (
        range(0, 360, 30)
        if aspect is None
        else sorted({(aspect[0] + s * aspect[1]) % 360 for s in [-1, 1]})
    )
    end = birth + years * clock
    begin = birth + start_year * clock
    hits = []
    steps = math.ceil((end - begin) * (2 if policy == "solar-arc" else 1440))
    for i in range(steps):
        a, b = [begin + (end - begin) * k / steps for k in (i, i + 1)]
        for level in levels:

            def residual(t):
                return (angle(t) - level + 180) % 360 - 180

            x, y = residual(a), residual(b)
            if (x < 0) == (y < 0) or abs(x - y) > 180:
                continue
            lo, hi = a, b
            while True:
                mid = (lo + hi) / 2
                if mid in (lo, hi):
                    break
                if (residual(mid) < 0) == (x < 0):
                    lo = mid
                else:
                    hi = mid
            t = min((lo, hi), key=lambda k: abs(residual(k)))
            sym = birth + (t - birth) * rate / clock
            hits.append(
                [
                    birth + (t - birth) * 365.25 / clock,
                    sym + swe.deltat(sym),
                    y < x,
                    level,
                ]
            )
    return dict(
        axis=axis,
        angleMethod=policy,
        method=method,
        latitude=lat,
        longitude=lon,
        birth=birth,
        start=birth + start_year * 365.25,
        end=birth + years * 365.25,
        aspect=aspect,
        hits=sorted(hits),
    )


rows = []
for i, axis in enumerate(["ascendant", "midheaven", "descendant", "imumCoeli"]):
    for policy in ["solar-arc", "symbolic-time"]:
        m = list(rates)[i]
        years = 85 if policy == "solar-arc" else 1.05 / rates[m]
        for aspect in [
            None,
            (165, 15)
            if policy == "symbolic-time"
            else (round(axis_at(birth, axis, [78, -78, -78, 0][i], 18)) + 45, 30),
        ]:
            rows.append(case(axis, policy, m, [78, -78, -78, 0][i], 18, years, aspect))
# Bracket the polar turning point independently on the Swiss longitude
# curve. One target is just inside the reachable arc and one just outside.
at = lambda t: axis_at(t, "ascendant", 78, 18)
guess = max((birth + i / 1440 for i in range(1440)), key=at)
a, b = guess - 1 / 1440, guess + 1 / 1440
for _ in range(55):
    l, r = a + (b - a) / 3, b - (b - a) / 3
    if at(l) < at(r):
        a = l
    else:
        b = r
peak = at((a + b) / 2)
for offset in [-0.002, 0.002]:
    rows.append(
        dict(
            case(
                "ascendant", "symbolic-time", "Secondary", 78, 18, 1, (peak + offset, 0)
            ),
            grazing=True,
        )
    )
# Independent pre-birth window straddles the natal epoch and its sign wrap.
rows.append(
    case("imumCoeli", "symbolic-time", "Minor", -69, -170, 0.02, (0, 180), -0.02)
)
Path(__file__).with_name("angle_swiss.json").write_text(
    json.dumps(rows, indent=2) + "\n"
)
