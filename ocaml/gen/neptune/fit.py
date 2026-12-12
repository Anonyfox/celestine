"""Fit a barycentric Neptune-centre state on geometry only.
Run: uv run --with numpy==2.5.5 ocaml/gen/neptune/fit.py
"""

import argparse, hashlib, json, math, re, subprocess, sys
from pathlib import Path
from urllib.parse import urlencode
import numpy as np
from numpy.polynomial import chebyshev as cheb

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "ocaml/gen"))
from packed import encode

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument(
    "--earth", type=Path, default=ROOT / ".cache/mercury-sextiles/VSOP87E.ear"
)
parser.add_argument(
    "--output", type=Path, default=ROOT / "ocaml/lib/neptune_state_data.ml"
)
parser.add_argument(
    "--cache", type=Path, default=ROOT / ".cache/neptune-refit/centre.npy"
)
args = parser.parse_args()
earth = args.earth
if (
    hashlib.sha256(earth.read_bytes()).hexdigest()
    != "d0781ee55a8215787c5d3dfc020a4c9f2ca61c1dbd8f7d67d5a96e6f7b47b5cb"
):
    raise ValueError("Expected the pinned VSOP87E Earth source")
if not args.cache.exists():
    params = dict(
        COMMAND="899",
        CENTER="500@399",
        EPHEM_TYPE="VECTORS",
        START_TIME="JD2378501.375",
        STOP_TIME="JD2524588.375",
        STEP_SIZE="2400",
        TIME_TYPE="TDB",
        REF_PLANE="FRAME",
        REF_SYSTEM="ICRF",
        VEC_CORR="NONE",
        OUT_UNITS="KM-S",
        VEC_TABLE="1",
        CSV_FORMAT="YES",
    )
    url = "https://ssd.jpl.nasa.gov/api/horizons.api?" + urlencode(
        {"format": "json", **{k: "'" + v + "'" for k, v in params.items()}}
    )
    block = json.loads(subprocess.check_output(["curl", "-fsSL", "--retry", "3", url]))[
        "result"
    ]
    lines = block.split("$$SOE")[1].split("$$EOE")[0].strip().splitlines()
    training = np.array([[float(l.split(",")[i]) for i in [0, 2, 3, 4]] for l in lines])
    args.cache.parent.mkdir(parents=True, exist_ok=True)
    np.save(args.cache, training)
training = np.load(args.cache, allow_pickle=False)
if (
    hashlib.sha256(training.astype("<f8").tobytes()).hexdigest()
    != "1756a439dfe91e17053f4315180262b42b122bd310f820124c2bdd5507fd8d73"
):
    raise ValueError("Horizons training geometry changed; review the new solution")
span = 0.201
nseg = 8
degree = 18
dates = training[:, 0]
t = (dates - 2451545) / 365250
x0, y, z = training[:, 1:].T / 149597870.7
e = np.deg2rad(84381.448 / 3600)
ref = np.column_stack(
    [x0, y * np.cos(e) + z * np.sin(e), z * np.cos(e) - y * np.sin(e)]
)
for line in earth.read_text().splitlines():
    if line.startswith(" VSOP"):
        axis, order = map(int, re.search(r"VARIABLE (\d).*\*T\*\*(\d)", line).groups())
        continue
    a, p, w = map(float, line.split()[-3:])
    if a * 0.201**order >= 1e-8:
        ref[:, axis - 1] += t**order * a * np.cos(p + w * t)
u = t / span * nseg + nseg
# Restrict the joint least squares fit to the null space of C0/C1 conditions.
n = degree + 1
A = np.zeros((len(t), n * nseg))
E = []
for i in range(nseg):
    select = (u >= 2 * i) & (u < 2 * (i + 1))
    A[select, i * n : (i + 1) * n] = cheb.chebvander(u[select] - 2 * i - 1, degree)
    if i:
        j = np.arange(n)
        sgn = (-1.0) ** j
        for left, right in [(np.ones(n), sgn), (j * j, -sgn * j * j)]:
            row = np.zeros(n * nseg)
            row[(i - 1) * n : i * n] = left
            row[i * n : (i + 1) * n] = -right
            E.append(row)
if E:
    Z = np.linalg.svd(np.array(E), full_matrices=True)[2][len(E) :].T
else:
    Z = np.eye(n)
# Geocentric training vectors are translated using the truncated VSOP Earth
# model. Its dominant annual residual belongs in this observer-relative fit.
jupiter, neptune = 529.6909650946, 38.1330356378
triton = 2 * np.pi * 365250 / 5.87685421025
# The centre traces a tilted orbit whose node precesses in about 685 years.
# Rotating that orbit into the fixed frame gives three Fourier components.
node = 2 * np.pi / 0.685
freqs = [
    2 * jupiter - 3 * neptune,
    triton, triton + node, triton + 2 * node,
    6283.0758499914,
    2 * jupiter - neptune,
]
H = np.array([v for w in freqs for v in [np.cos(w * t), np.sin(w * t)]]).T
sol = np.linalg.lstsq(np.column_stack([A @ Z, H]), ref, rcond=None)[0]
segments = (Z @ sol[: -len(freqs) * 2]).reshape(nseg, n, 3)
pert = sol[-len(freqs) * 2 :].reshape(-1, 2, 3)
quant = 1e-8
# Rounding would reintroduce a tiny jump. In the integer Chebyshev basis
# endpoint values have weights ±1 and derivatives have weights ±j².
# Fix the derivative with a handful of unit changes, then the constant.
integer = np.rint(segments / quant).astype(np.int64)
j = np.arange(n, dtype=np.int64)
sign = np.where(j % 2, -1, 1)
for left, right in zip(integer, integer[1:]):
    for a, b in zip(left.T, right.T):
        diff = int((j * j) @ a + (sign * j * j) @ b)
        while diff:
            k = min(degree, math.isqrt(abs(diff)))
            step = 1 if diff > 0 else -1
            b[k] -= step * sign[k]
            diff -= step * k * k
        b[0] += a.sum() - sign @ b
        assert a.sum() == sign @ b and (j * j) @ a == (-sign * j * j) @ b
out = [int(v) for seg in integer for row in seg for v in row]
# Fourier coefficients use the common VSOP87E state evaluator's 1e-11 AU units.
waves = [
    v
    for w, cs in zip(freqs, pert)
    for v in [f"{w:.12g}", *[f"{int(np.rint(q * 1e11))}." for q in cs.T.flatten()]]
]
source = '[@@@ocamlformat "disable"]\n(* Generated by ocaml/gen/neptune/fit.py from geometric Horizons Neptune-centre states. *)\n'
source += f"let count = {nseg}\nlet degree = {degree}\nlet waves = [|" + "; ".join(waves) + "|]\n"
source += "let patches = {packed|" + encode(out) + "|packed}\n"
args.output.write_text(source)
