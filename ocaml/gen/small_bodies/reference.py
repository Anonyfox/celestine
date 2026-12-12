"""Generate independent apparent-place references on both sides of each join."""

import csv
import json
from pathlib import Path
import sys
from urllib.parse import urlencode

import erfa
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "accuracy"))
from rewrite_audit import fetch


def generate():
    dates = []
    for i, (edge, sign) in enumerate([(2378497.0, -1), (2524594.0, 1)]):
        offsets = [
            -31.19,
            -0.3127,
            -0.0007,
            0.0007,
            0.0109,
            0.217,
            1.719,
            7.31,
            29.399,
            91.721,
            183.331,
            366.429,
            731.779,
            1827.431,
            3654.313,
            10958.371,
            36523.431,
        ]
        dates.extend(edge + sign * x for x in offsets)
    # Off-grid holdouts across both extensions, including the outer conic joins.
    for a, b in [(2305449.5, 2378497.0), (2524594.0, 2634164.5)]:
        dates.extend(a + (b - a) * ((i + 0.381966011) / 19) for i in range(19))
    for edge in [2305449.5, 2634164.5]:
        dates.extend(edge + offset for offset in [-0.217, -0.0007, 0.0007, 0.217])
    dates = sorted(dates)
    data = {}
    for name, id in [
        ("Chiron", "2060;"),
        ("Ceres", "1;"),
        ("Pallas", "2;"),
        ("Juno", "3;"),
        ("Vesta", "4;"),
    ]:
        ts = np.array([[t - 0.005, t, t + 0.005] for t in dates]).flatten()
        xs = np.empty((len(ts), 3))
        ordered = np.argsort(ts)
        for inds in np.array_split(ordered, (len(ts) + 35) // 36):
            jd = ts[inds]
            g = np.radians(357.53 + 0.9856003 * (jd - 2451545))
            tdb = jd + (0.001658 * np.sin(g) + 0.000014 * np.sin(2 * g)) / 86400
            params = dict(
                COMMAND=id,
                CENTER="500@399",
                EPHEM_TYPE="VECTORS",
                TLIST="\n".join(f"{t:.10f}" for t in tdb),
                TIME_TYPE="TDB",
                REF_PLANE="FRAME",
                VEC_CORR="LT+S",
                VEC_TABLE="1",
                OUT_UNITS="AU-D",
                CSV_FORMAT="YES",
                OBJ_DATA="NO",
            )
            url = "https://ssd.jpl.nasa.gov/api/horizons.api?format=json&" + urlencode(
                {k: f"'{v}'" for k, v in params.items()}
            )
            raw = json.loads(fetch(url))["result"]
            rows = list(
                csv.reader(raw.split("$$SOE")[1].split("$$EOE")[0].strip().splitlines())
            )
            assert np.max(abs(np.array([float(r[0]) for r in rows]) - tdb)) < 2e-8
            xs[inds] = [[float(v) for v in row[2:5]] for row in rows]
        x, y, z = np.einsum("tij,tj->ti", erfa.pmat76(2451545, ts - 2451545), xs).T
        eps = erfa.obl80(2451545, ts - 2451545)
        y, z = y * np.cos(eps) + z * np.sin(eps), z * np.cos(eps) - y * np.sin(eps)
        lon = np.degrees(np.arctan2(y, x)) % 360
        lat = np.degrees(np.arctan2(z, np.hypot(x, y)))
        speed = ((lon[2::3] - lon[::3] + 180) % 360 - 180) / (ts[2::3] - ts[::3])
        data[name] = np.column_stack(
            [dates, lon[1::3], lat[1::3], np.linalg.norm(xs, axis=1)[1::3], speed]
        ).tolist()
    Path("ocaml/test/accuracy/small-body-boundaries.json").write_text(
        json.dumps(data, separators=(",", ":")) + "\n"
    )


if __name__ == "__main__":
    generate()
