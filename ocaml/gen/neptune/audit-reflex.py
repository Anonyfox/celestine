"""Measure the fixed-frame Neptune-centre reflex motion alone, in kilometres.

Fit alternating geometric Horizons vectors and report errors on the interleaved
holdout. This diagnostic uses no apparent position or ingress fixtures.
"""
import hashlib
import json
import subprocess
from urllib.parse import urlencode

import numpy as np

parameters = dict(
    COMMAND="899", CENTER="500@8", EPHEM_TYPE="VECTORS",
    START_TIME="JD2378502.436", STOP_TIME="JD2524588.375", STEP_SIZE="2800",
    TIME_TYPE="TDB", REF_PLANE="FRAME", REF_SYSTEM="ICRF", VEC_CORR="NONE",
    OUT_UNITS="KM-S", VEC_TABLE="1", CSV_FORMAT="YES",
)
url = "https://ssd.jpl.nasa.gov/api/horizons.api?" + urlencode(
    {"format": "json", **{k: "'" + v + "'" for k, v in parameters.items()}}
)
result = json.loads(subprocess.check_output(["curl", "-fsSL", "--retry", "3", url]))["result"]
lines = result.split("$$SOE")[1].split("$$EOE")[0].strip().splitlines()
rows = np.array([[float(line.split(",")[i]) for i in [0, 2, 3, 4]] for line in lines])
if rows.shape != (2801, 4) or not np.all(np.diff(rows[:, 0]) > 0):
    raise ValueError("Unexpected Neptune-system vector series")
if hashlib.sha256(rows.astype("<f8").tobytes()).hexdigest() != (
    "2cb461d1f5da83b10371ff2b2e6255bc19150db7702cf1a8eee858479818bd3c"
):
    raise ValueError("The reference vectors changed; review the new Horizons solution")
t = (rows[:, 0] - 2451545) / 365250
orbit = 2 * np.pi * 365250 / 5.87685421025
node = 2 * np.pi / 0.685
for count in [1, 3]:
    arguments = [t * (orbit + k * node) for k in range(count)]
    basis = np.column_stack([f(x) for x in arguments for f in [np.cos, np.sin]])
    coefficients = np.linalg.lstsq(basis[::2], rows[::2, 1:], rcond=None)[0]
    residual = basis[1::2] @ coefficients - rows[1::2, 1:]
    print(f"{count} frequencies, {len(residual)} held out, max km {np.linalg.norm(residual, axis=1).max():.4f}")
