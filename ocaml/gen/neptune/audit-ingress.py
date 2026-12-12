"""Re-query the 2093 Neptune ingress in the catalog and event fixture conventions.
Run with: uv run --with pyerfa --with numpy ocaml/gen/neptune/audit-ingress.py
"""

import json, subprocess
from pathlib import Path
from urllib.parse import urlencode
import numpy as np
import erfa

ROOT = Path(__file__).resolve().parents[3]
REF = 2485583.217121562


def node(code, values):
    return json.loads(
        subprocess.check_output(
            ["node", "--input-type=module", "-e", code, json.dumps(values)],
            cwd=ROOT,
            text=True,
        )
    )


actual = node(
    """
import {findSignIngresses} from './ocaml/js/dist/events.js';
import {getNeptunePosition} from './ocaml/js/dist/ephemeris.js';
const ref=JSON.parse(process.argv[1]),[h]=findSignIngresses('Neptune',ref-.2,ref+.2);
console.log(JSON.stringify({tt:h.jd,angle:h.target,ref:getNeptunePosition(ref).longitude}));
""",
    REF,
)


def q(kind, ts):
    # Timeline sorted because Horizons sorts TLIST before returning results.
    vector = kind == "VECTORS"
    times = ts.copy()
    if vector:
        g = np.deg2rad(357.53 + 0.9856003 * (ts - 2451545.0))
        times = ts + (0.001658 * np.sin(g) + 0.000014 * np.sin(2 * g)) / 86400
    p = dict(
        COMMAND="899",
        CENTER="500@399",
        EPHEM_TYPE="VECTORS" if vector else "OBSERVER",
        TLIST_TYPE="JD",
        TLIST="\n".join(f"{t:.10f}" for t in times),
        CSV_FORMAT="YES",
        REF_SYSTEM="ICRF",
        TIME_TYPE="TDB" if vector else "TT",
    )
    if vector:
        p.update(REF_PLANE="FRAME", VEC_CORR="LT+S", OUT_UNITS="AU-D", VEC_TABLE="1")
    else:
        p.update(
            QUANTITIES="45" if kind == "Q45" else "31",
            ANG_FORMAT="DEG",
            APPARENT="AIRLESS",
            EXTRA_PREC="YES",
        )
    url = "https://ssd.jpl.nasa.gov/api/horizons.api?" + urlencode(
        {"format": "json", **{k: "'" + v + "'" for k, v in p.items()}}
    )
    block = json.loads(subprocess.check_output(["curl", "-fsSL", "--retry", "3", url]))[
        "result"
    ]
    rows = [
        l.split(",")
        for l in block.split("$$SOE")[1].split("$$EOE")[0].strip().splitlines()
    ]
    assert (
        np.max(np.abs(np.array([float(r[0]) for r in rows]) - times)) < 2e-8
        if vector
        else len(rows) == len(times)
    )
    d = ts - 2451545.0
    zero = np.full_like(d, 2451545.0)
    if kind == "OBSERVER":
        return np.array([float(r[3]) for r in rows]) - np.rad2deg(
            erfa.nut00a(zero, d)[0]
        )
    if kind == "Q45":
        rd = np.deg2rad([[float(r[3]), float(r[4])] for r in rows])
        xyz = erfa.s2c(rd[:, 0], rd[:, 1])
    else:
        xyz = np.array([[float(v) for v in r[2:5]] for r in rows])
    x, y, z = np.einsum("tij,tj->ti", erfa.pmat76(zero, d), xyz).T
    e = erfa.obl80(zero, d)
    return np.rad2deg(np.arctan2(np.cos(e) * y + np.sin(e) * z, x)) % 360


def wrap(x):
    return (x + 180) % 360 - 180


ts = np.sort(
    np.array(
        [REF + q / 86400 for q in [-360.0, -150.0, 0.0, 150.0, 360.0]] + [actual["tt"]]
    )
)
roots = {}
for name, kind in [
    ("Catalog IAU 1976/80 mean LT+S", "VECTORS"),
    ("Q45 apparent ICRF in catalog mean frame", "Q45"),
    ("Q31 minus IAU 2000A nutation", "OBSERVER"),
]:
    vals = wrap(q(kind, ts) - actual["angle"])
    lo = next(i for i in range(len(ts) - 1) if vals[i] * vals[i + 1] <= 0)
    root = ts[lo] + (ts[lo + 1] - ts[lo]) * vals[lo] / (vals[lo] - vals[lo + 1])
    roots[name] = root
    print(
        name,
        "TT",
        f"{root:.10f}",
        "seconds after event fixture",
        f"{(root - REF) * 86400:.3f}",
        "residual at rewrite epoch arcsec",
        f"{vals[np.where(ts == actual['tt'])[0][0]] * 3600:.6f}",
    )
target = node(
    """
import {toUT} from './ocaml/js/dist/time.js';import {targetDate} from './ocaml/js/dist/progressions.js';
const times=JSON.parse(process.argv[1]),birth=toUT(times[0])-10;
console.log(JSON.stringify(times.map(tt=>targetDate('Secondary',birth,toUT(tt)))));
""",
    [REF, actual["tt"], *roots.values()],
)
for i, (name, root) in enumerate(roots.items()):
    print(
        "Rewrite minus",
        name,
        f"{(actual['tt'] - root) * 86400:+.3f} symbolic seconds, {target[1] - target[2 + i]:+.6f} secondary target days",
    )
