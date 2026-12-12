"""Cross-check the previous heliocentric Neptune orbit and Horizons target identities.
uv run --with numpy --with jplephem --with pyerfa ocaml/gen/neptune/diagnose-orbit.py
"""

import ast, hashlib, json, re, subprocess
from pathlib import Path
from urllib.parse import urlencode
import numpy as np
from jplephem.spk import SPK
import erfa

ROOT = Path(__file__).resolve().parents[3]
file = ROOT / ".cache/mercury-sextiles/de440.bsp"
with file.open("rb") as f:
    assert (
        hashlib.file_digest(f, "sha256").hexdigest()
        == "a4ce9bf9b3282becc9f4b2ac3cebe03a2ae7599981aabd7265fd8482fff7c4b5"
    )
dates = np.array([2378921.371, 2451545.0, 2485583.217121562, 2524206.0592256896])
d = dates - 2451545.0


def fetch(body):
    p = dict(
        COMMAND=str(body),
        CENTER="500@399",
        EPHEM_TYPE="VECTORS",
        TLIST_TYPE="JD",
        TLIST="\n".join(str(t) for t in dates),
        TIME_TYPE="TDB",
        REF_PLANE="FRAME",
        REF_SYSTEM="ICRF",
        VEC_CORR="NONE",
        OUT_UNITS="KM-S",
        VEC_TABLE="1",
        CSV_FORMAT="YES",
    )
    url = "https://ssd.jpl.nasa.gov/api/horizons.api?" + urlencode(
        {"format": "json", **{k: "'" + v + "'" for k, v in p.items()}}
    )
    block = json.loads(subprocess.check_output(["curl", "-fsSL", "--retry", "3", url]))[
        "result"
    ]
    rows = block.split("$$SOE")[1].split("$$EOE")[0].strip().splitlines()
    print([line.strip() for line in block.splitlines() if "source:" in line])
    return np.array([[float(s) for s in row.split(",")[2:5]] for row in rows])


with SPK.open(str(file)) as sp:
    jde = (
        sp[0, 8].compute(2451545.0, d)
        - sp[0, 3].compute(2451545.0, d)
        - sp[3, 399].compute(2451545.0, d)
    ).T
    heliocentric = (sp[0, 8].compute(2451545.0, d) - sp[0, 10].compute(2451545.0, d)).T
a, b = fetch(8), fetch(899)
print("TT approximate (queried at TDB) JD", dates)
print("DE440 vs Horizons barycentre km", np.linalg.norm(jde - a, axis=1))
print("Horizons 899 minus 8 geocentric vector length km", np.linalg.norm(a - b, axis=1))
source = (ROOT / "src/ephemeris/planets/neptune.ts").read_text()
groups = ast.literal_eval(source.split("const vsop: Vsop = ", 1)[1].split(";", 1)[0])
t = d / 365250
old = []
for axis in groups:
    total = np.zeros_like(t)
    for k, terms in enumerate(axis):
        amplitude, phase, frequency = np.array(terms).T
        total += t**k * (np.cos(phase + t[:, None] * frequency) @ amplitude)
    old.append(total / 1e8)
# Rotate independently with the catalog's IAU 1976/80 equinox and obliquity.
zero = np.full_like(d, 2451545.0)
eq = np.einsum("tij,tj->ti", erfa.pmat76(zero, d), heliocentric)
x, y, z = eq.T
eps = erfa.obl80(zero, d)
y, z = np.cos(eps) * y + np.sin(eps) * z, np.cos(eps) * z - np.sin(eps) * y
r = np.array(
    [
        np.arctan2(y, x),
        np.arctan2(z, np.hypot(x, y)),
        np.linalg.norm(heliocentric, axis=1) / 149597870.7,
    ]
)
e = np.array(old) - r
e[0] = (e[0] + np.pi) % (2 * np.pi) - np.pi
print(
    "Previous orbital model minus DE440, longitude/latitude arcsec and km",
    e.T * [180 / np.pi * 3600, 180 / np.pi * 3600, 149597870.7],
)
