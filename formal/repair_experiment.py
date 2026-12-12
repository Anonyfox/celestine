"""Offline rational C1 projection. No fixture or production files are written.
Run at repository root with uv run --with numpy formal/repair_experiment.py
"""

import csv
import hashlib
import json
import re
import subprocess
from fractions import Fraction as Q
from urllib.parse import urlencode

import numpy as np
from joins import ROOT, SOURCE, endpoint, segments
from numpy.polynomial import chebyshev as cheb

IDS = {"chiron": 2060, "ceres": 1, "pallas": 2, "juno": 3, "vesta": 4}
CACHE = ROOT / ".cache/analytic-joins"


def vectors(body, dates):
    """Geometric heliocentric J2000 ecliptic vectors, AU and AU/TDB day.
    Use the same numerical JD as the geometric fit (TDB ≈ TT).
    """
    CACHE.mkdir(parents=True, exist_ok=True)
    result = []
    for i in range(0, len(dates), 60):
        ts = dates[i : i + 60]
        params = {
            "COMMAND": f"{IDS[body]};",
            "CENTER": "500@10",
            "EPHEM_TYPE": "VECTORS",
            "TLIST": "\n".join(f"{d:.9f}" for d in ts),
            "TLIST_TYPE": "JD",
            "TIME_TYPE": "TDB",
            "VEC_CORR": "NONE",
            "REF_PLANE": "ECLIPTIC",
            "REF_SYSTEM": "ICRF",
            "VEC_TABLE": "2",
            "OUT_UNITS": "AU-D",
            "CSV_FORMAT": "YES",
            "OBJ_DATA": "NO",
        }
        url = "https://ssd.jpl.nasa.gov/api/horizons.api?format=json&" + urlencode(
            {k: f"'{v}'" for k, v in params.items()}
        )
        file = CACHE / hashlib.sha256(url.encode()).hexdigest()
        if not file.exists():
            raw = subprocess.check_output(
                ["curl", "-fsSL", "--retry", "2", "--max-time", "60", url]
            )
            if b"$$SOE" not in raw:
                raise ValueError(raw[-500:])
            file.write_bytes(raw)
        raw = json.loads(file.read_text())["result"].split("$$SOE")[1].split("$$EOE")[0]
        rows = list(csv.reader(raw.strip().splitlines()))
        assert len(rows) == len(ts)
        for t, row in zip(ts, rows, strict=True):
            assert abs(float(row[0]) - t) < 1e-8
            result.append(list(map(float, row[2:8])))
    return np.array(result)


def project(coeff, days, left, right):
    """Projection.lean, with normalized derivatives converted to per-day."""
    a, b = endpoint(coeff, -1, days)
    c, d = endpoint(coeff, 1, days)
    l, u = left[0] - a, left[1] - b
    r, v = right[0] - c, right[1] - d
    out = list(coeff)
    for parity, p, slope in [
        (0, (l + r) / 2, (v - u) * days / 4),
        (1, (r - l) / 2, (v + u) * days / 4),
    ]:
        indices = range(parity, len(coeff), 2)
        n = len(indices)
        m = sum(i * i for i in indices)
        f = sum(i**4 for i in indices)
        det = n * f - m * m
        assert det > 0
        for i in indices:
            out[i] += (p * f - slope * m + i * i * (slope * n - p * m)) / det
    assert endpoint(out, -1, days) == left and endpoint(out, 1, days) == right
    return out


def repaired(rows):
    for axis in range(3):
        left = [endpoint(c[axis], -1, w) for _, w, c, *_ in rows]
        right = [endpoint(c[axis], 1, w) for _, w, c, *_ in rows]
        for j in range(len(rows) - 1):
            right[j] = left[j + 1] = tuple(
                Q(x + y) / 2 for x, y in zip(right[j], left[j + 1])
            )
        yield [
            project(c[axis], w, tuple(map(Q, l)), tuple(map(Q, r)))
            for (_, w, c, *_), l, r in zip(rows, left, right, strict=True)
        ]


def value(c, fraction, q, scale):
    return (
        np.array([cheb.chebval(2 * fraction - 1, np.array(col, float)) for col in c])
        * float(q)
        / [float(scale), float(scale), 1]
    )


def experiment(name, source):
    rows = list(segments(source))
    updated = list(repaired(rows))
    dates, old, new = [], [], []
    for j, (start, width, coeff, q, scale) in enumerate(rows):
        for fraction in (0.008, 0.417, 0.992, 1.0):
            dates.append(float(start) + float(width) * fraction)

            old.append(value(coeff, fraction, q, scale))
            new.append(value([axis[j] for axis in updated], fraction, q, scale))
    dates = np.array(dates)
    ref = vectors(name, dates)
    x, y, z = ref[:, :3].T
    target = np.stack(
        [
            np.arctan2(y, x),
            np.arctan2(z, np.hypot(x, y)),
            np.linalg.norm(ref[:, :3], axis=1),
        ],
        axis=1,
    )
    params = [
        float(v) for v in re.search(r"kepler = \[\|([^|]+)", source)[1].split(";")
    ]
    import sys

    sys.path.insert(0, str(ROOT / "scripts/chiron"))
    from kep import kepler_xyz

    x, y, z = kepler_xyz(params, dates).T
    base = np.stack(
        [
            np.arctan2(y, x),
            np.arctan2(z, np.hypot(x, y)),
            np.sqrt(x * x + y * y + z * z),
        ],
        axis=1,
    )
    errors = base + np.array([old, new]) - target
    errors[:, :, 0] = (errors[:, :, 0] + np.pi) % (2 * np.pi) - np.pi
    errors *= [180 * 3600 / np.pi, 180 * 3600 / np.pi, 149597870.7]
    print(name, len(dates), np.max(abs(errors), axis=1).round(5), flush=True)
    return errors


if __name__ == "__main__":
    errors = np.concatenate(
        [
            experiment(name, source)
            for name, source in re.findall(
                r"let (\w+) = \{(.*?)\|packed\}", SOURCE, re.DOTALL
            )
            if name in IDS
        ],
        axis=1,
    )
    print("maxima and RMS, old then projected, arcsec arcsec km")
    print(abs(errors).max(axis=1), np.sqrt(np.mean(errors**2, axis=1)))
