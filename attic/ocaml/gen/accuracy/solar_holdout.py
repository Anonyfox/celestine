"""Score a built solar ephemeris on one independent TT epoch per stratum.

uv run --with skyfield==1.54 --with pyerfa python solar_holdout.py de440.bsp dist/ephemeris.js [previous/ephemeris.js]
"""

import hashlib
import json
from pathlib import Path
import subprocess
import sys

import erfa
import numpy as np
from skyfield.api import load, load_file

kernel = Path(sys.argv[1])
with kernel.open("rb") as stream:
    assert (
        hashlib.file_digest(stream, "sha256").hexdigest()
        == "a4ce9bf9b3282becc9f4b2ac3cebe03a2ae7599981aabd7265fd8482fff7c4b5"
    )
n = 4096
rng = np.random.default_rng(20261211)
jd = 2378497 + (2524594 - 2378497) * (np.arange(n) + rng.random(n)) / n
t = load.timescale().tt_jd(jd)
e = load_file(str(kernel))
xyz = e["earth"].at(t).observe(e["sun"]).apparent().position.au.T
# Use the repository catalogue's IAU 1976/1980 mean-of-date rotation.
eq = np.einsum("tij,tj->ti", erfa.pmat76(2451545.0, jd - 2451545), xyz)
eps = erfa.obl80(2451545.0, jd - 2451545)
x, y, z = eq.T
y, z = y * np.cos(eps) + z * np.sin(eps), z * np.cos(eps) - y * np.sin(eps)
reference = np.degrees(np.array([np.arctan2(y, x), np.arctan2(z, np.hypot(x, y))])).T
read = """
import {readFileSync} from 'node:fs';
const {getSunPosition} = await import(process.argv[1]);
console.log(JSON.stringify(JSON.parse(readFileSync(0)).map(jd => {
  const {longitude, latitude} = getSunPosition(jd);
  return [longitude, latitude];
})));
"""


def difference(a, b):
    return ((a - b + 180) % 360 - 180) * 3600


first = None
for path in sys.argv[2:]:
    raw = subprocess.check_output(
        ["node", "--input-type=module", "-e", read, Path(path).resolve().as_uri()],
        input=json.dumps(jd.tolist()),
        text=True,
    )
    values = np.array(json.loads(raw))
    delta = difference(values, reference)
    print(
        path,
        "max arcsec (longitude, latitude)",
        np.max(abs(delta), axis=0),
        "RMS",
        np.sqrt((delta**2).mean(axis=0)),
    )
    if first is None:
        first = values
    else:
        print(
            "maximum implementation difference, arcsec",
            np.max(abs(difference(first, values)), axis=0),
        )
