"""Replace only giant-pair minima with apparent physical-centre Horizons observations.

Run from repository root after fixtures.py. Fit squared sky separation in a local
TT window. The independent DE440 result supplies only the centre of the window.
"""

import csv
import json
from pathlib import Path
import subprocess
from urllib.parse import urlencode

import numpy as np
from numpy.polynomial import Polynomial
from skyfield.api import load

CACHE = Path(".cache/giant-passes")
CACHE.mkdir(exist_ok=True, parents=True)
PATH = Path("ocaml/test/approaches/de440.json")
ts = load.timescale(builtin=True)


def directions(body, dates, site):
    params = dict(
        COMMAND=body,
        CENTER="coord@399" if site else "500@399",
        EPHEM_TYPE="OBSERVER",
        TLIST="\n".join(f"{d:.10f}" for d in dates),
        TLIST_TYPE="JD",
        QUANTITIES="2,4" if site else "2",
        EXTRA_PREC="YES",
        ANG_FORMAT="DEG",
        APPARENT="AIRLESS",
        TIME_TYPE="TT",
        CAL_FORMAT="JD",
        CSV_FORMAT="YES",
        OBJ_DATA="NO",
    )
    if site:
        params.update(COORD_TYPE="GEODETIC", SITE_COORD=f"{site[1]},{site[0]},0")
    url = "https://ssd.jpl.nasa.gov/api/horizons.api?format=json&" + urlencode(
        {k: f"'{v}'" for k, v in params.items()}
    )
    import hashlib

    cache = CACHE / (hashlib.sha256(url.encode()).hexdigest() + ".csv")
    if not cache.exists():
        result = json.loads(
            subprocess.check_output(["curl", "-fsSL", "--retry", "3", url])
        )["result"]
        cache.write_text(result.split("$$SOE")[1].split("$$EOE")[0].strip())
    rows = list(csv.reader(cache.read_text().splitlines()))
    assert len(rows) == len(dates)
    data = np.array([[float(x) for x in row[3:] if x.strip()] for row in rows])
    ra, dec = np.deg2rad(data[:, :2].T)
    return np.array(
        [np.cos(ra) * np.cos(dec), np.sin(ra) * np.cos(dec), np.sin(dec)]
    ).T, data[:, -1]


def update(c):
    for event in c["events"]:
        # Round the seed so reruns sample the same epochs.
        seed = round(event[1] * 4) / 4
        step = 1 / 96 if c["site"] else 1 / 32
        x = np.arange(-12, 13) * step
        a, _ = directions(599, seed + x, c["site"])
        b, alt = directions(699, seed + x, c["site"])
        sep = np.rad2deg(
            np.arctan2(np.linalg.norm(np.cross(a, b), axis=1), (a * b).sum(axis=1))
        )
        fit = Polynomial.fit(x, sep**2, 8)
        minima = [
            z.real
            for z in fit.deriv().roots()
            if abs(z.imag) < 1e-8
            and abs(z.real) <= 12 * step
            and fit.deriv(2)(z.real) > 0
        ]
        offset = min(minima, key=lambda z: abs(seed + z - event[1]))
        jd = seed + offset
        event[1:5] = [
            jd,
            float(np.sqrt(fit(offset))),
            float(Polynomial.fit(x, alt, 10)(offset)) if c["site"] else None,
            float(ts.tt_jd(jd).ut1),
        ]
    c["reference"] = "JPL Horizons apparent body centres 599 and 699"


if __name__ == "__main__":
    cases = json.loads(PATH.read_text())
    for case in cases:
        if case["bodies"] == ["Jupiter", "Saturn"]:
            update(case)
    PATH.write_text(json.dumps(cases, indent=2) + "\n")
