"""Fresh apparent Chiron check across the central fit's JD 2451596.5 join.
From root, build ocaml/test/ephemeris_reader.exe and run
uv run --with pyerfa --with numpy formal/inspect_chiron.py
"""

import subprocess
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "ocaml/gen/accuracy"))
from rewrite_audit import horizons, node

center = 2451596.5582
epochs = center + np.array([-0.005, -0.001, -0.0001, 0, 0.0001, 0.001, 0.005])
lon = horizons("Chiron", "2060;", epochs)[:, 0] % 360
for j in range(3):
    print(
        "Horizons mean longitude deg/day",
        (lon[-1 - j] - lon[j]) / (epochs[-1 - j] - epochs[j]),
    )

exe = ROOT / "_build/default/ocaml/test/ephemeris_reader.exe"
requests = "".join(
    f"Chiron {jd} {speed} false\n" for jd in epochs for speed in ("false", "true")
)
rows = subprocess.check_output([exe], input=requests, text=True).splitlines()
print("TT JD, Horizons longitude, native without and with speed, native deg/day")
for jd, reference, a, b in zip(epochs, lon, rows[::2], rows[1::2], strict=True):
    print(jd, reference, a.split()[0], b.split()[0], b.split()[3])

js = node(
    "ephemeris",
    "rows.flatMap(t => [false,true].map(includeSpeed => m.getPosition('Chiron', t, {includeSpeed})))",
    epochs.tolist(),
)
native = np.array([list(map(float, row.split()[:4])) for row in rows])
melange = np.array(
    [[p["longitude"], p["latitude"], p["distance"], p["longitudeSpeed"]] for p in js]
)
print("Melange at center", js[len(js) // 2])
print("Max native/Melange differences", abs(native - melange).max(axis=0))
