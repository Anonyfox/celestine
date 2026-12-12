"""Generate C1 exterior trajectories from geometric Horizons states.

The four endpoint constraints share position and normalized slope on a lattice
of 16 coefficient quanta. Terms 0..3 then satisfy all four constraints exactly
with integer coefficients. The dyadic segment widths preserve physical
velocity on either side of every interior knot.
"""

import re, sys
from pathlib import Path
import numpy as np
from numpy.polynomial import chebyshev as C
from scipy.interpolate import CubicHermiteSpline
from scipy.optimize import least_squares
from vectors import states, ROOT, LO, HI, BODIES

sys.path.extend([str(ROOT / "ocaml/gen"), str(ROOT / "scripts/chiron")])
from pack_small_bodies import pack_columns

from kep import kepler_xyz

MU = 0.00029591220828411956


def spherical(xyz):
    x, y, z = xyz.T
    return np.column_stack(
        (np.arctan2(y, x), np.arctan2(z, np.hypot(x, y)), np.linalg.norm(xyz, axis=1))
    )


def conic(r, v):
    h = np.cross(r, v)
    ev = np.cross(v, h) / MU - r / np.linalg.norm(r)
    e = np.linalg.norm(ev)
    a = 1 / (2 / np.linalg.norm(r) - v @ v / MU)
    p = ev / e
    q = np.cross(h / np.linalg.norm(h), p)
    b = a * np.sqrt(1 - e * e)
    E = np.arctan2(r @ q / b, r @ p / a + e)
    return [e, E - e * np.sin(E), np.sqrt(MU / a**3), *(p * a), *(q * b)]


def array(values):
    return "[|" + "; ".join(map(str, values)) + "|]"


def fit(name, side, rows, params, scale):
    orbit = CubicHermiteSpline(rows[:, 0], rows[:, 1:4], rows[:, 4:7])
    # A secular ellipse per exterior arc keeps the packed residual small.
    samples = rows[:: max(1, len(rows) // 180)]
    params = least_squares(
        lambda p: (kepler_xyz(p, samples[:, 0]) - samples[:, 1:4]).ravel(),
        params,
        x_scale="jac",
    ).x

    def residual(t):
        v = spherical(orbit(t)) - spherical(kepler_xyz(params, t))
        v[:, 0] = (v[:, 0] + np.pi) % (2 * np.pi) - np.pi
        v[:, :2] *= scale
        return v

    lo, hi = rows[[0, -1], 0]
    deg = 14
    n = int(np.ceil((hi - lo) / (7200 if name == "chiron" else 1550)))
    quantum = 5e-7
    # Dyadic subdivision lets short arcs around perihelion carry more detail.
    # Shared velocities are quantized on the narrower adjacent interval.
    bounds = np.linspace(lo, hi, n + 1)
    x = np.cos(np.pi * np.arange(2 * deg + 1) / (2 * deg))
    k = np.arange(deg + 1)
    constraints = np.stack(
        [(-1.0) ** k, np.ones_like(k), (-1.0) ** (k + 1) * k * k, k * k]
    )
    inverse = np.linalg.inv(constraints[:, :4])
    projection = np.linalg.pinv(constraints)
    while True:
        widths = np.diff(bounds)
        narrow = np.minimum(np.r_[widths[0], widths], np.r_[widths, widths[-1]])
        y = 16 * np.rint(residual(bounds) / (16 * quantum))
        h = 1 / 32
        rate = 16 * np.rint(
            (residual(bounds + h) - residual(bounds - h))
            * narrow[:, None]
            / (64 * h * quantum)
        )
        segments = []
        split = []
        worst = 0.0
        for j, (t, w) in enumerate(zip(bounds, widths)):
            coeff = C.chebfit(x, residual(t + (1 + x) * w / 2), deg) / quantum
            ends = np.stack(
                [
                    y[j],
                    y[j + 1],
                    rate[j] * round(w / narrow[j]),
                    rate[j + 1] * round(w / narrow[j + 1]),
                ]
            )
            coeff += projection @ (ends - constraints @ coeff)
            c = coeff.copy()
            for parity in [0, 1]:
                debt = np.zeros(3)
                for k in reversed(range(4 + parity, deg + 1, 2)):
                    c[k] = np.rint(coeff[k] + debt / (k * k))
                    debt += (coeff[k] - c[k]) * (k * k)
            c[:4] = inverse @ (ends - constraints[:, 4:] @ c[4:])
            c = np.rint(c).astype(int)
            assert np.array_equal(constraints @ c, ends)
            tt = rows[
                np.searchsorted(rows[:, 0], t) : np.searchsorted(
                    rows[:, 0], t + w, side="right"
                ),
                0,
            ]
            err = C.chebval(2 * (tt - t) / w - 1, c).T * quantum - residual(tt)
            error = np.max(np.linalg.norm(err, axis=1))
            if error > 0.000009:
                split.append(t + w / 2)
            worst = max(worst, error)
            segments.append((round(w / min(widths)), c.T.tolist()))
        if not split:
            break
        if min(widths) < 48:
            raise ValueError((name, side, min(widths), worst))
        bounds = np.sort(np.r_[bounds, split])
    grain = min(widths)
    ints = []
    previous = None
    for length, axes in segments:
        ints.append(length)
        for k, axis in enumerate(axes):
            start = sum(axis[::2]) - sum(axis[1::2])
            ints.extend(
                [axis[0] if previous is None else start - previous[k], *axis[1:]]
            )
        previous = [sum(axis) for axis in axes]
    count, offsets, rice, data = pack_columns(
        [2 * i if i >= 0 else -2 * i - 1 for i in ints], [deg] * 3
    )
    print(name, side, len(segments), "max residual AU", worst, flush=True)
    t = lo if side == "early" else hi
    return (
        f'''let {name}_{side} = {{ 
  scale = {scale}; kepler = {array(params.tolist())}; start = {lo}; grain = {grain}; quantum = {quantum}; degrees = {array([deg] * 3)};
  directory = {array(offsets)}; count = {count}; rice = "{rice}"; data = {{packed|{data}|packed}}; decoded = None }}
''',
        array(conic(orbit(t), orbit(t, 1))),
        t,
    )


def generate():
    lines = [
        '[@@@ocamlformat "disable"]',
        "(* Generated by ocaml/gen/small_bodies/fit.py using geometric JPL Horizons states. *)",
        "open Chebyshev",
    ]
    for name in BODIES:
        source = (ROOT / f"src/precise/{name}-data.ts").read_text()
        params = np.fromstring(
            re.search(r"kepler:\s*\[([^\]]+)", source)[1].strip().rstrip(","), sep=","
        )
        scale = float(re.search(r"scale:\s*([^,]+)", source)[1])
        sides = []
        for side, a, b in [("early", LO, 2378500.5), ("late", 2524588.5, HI)]:
            model, ellipse, t = fit(name, side, states(name, a, b), params, scale)
            lines.append(model)
            sides.append(f"({name}_{side}, {ellipse}, {t})")
        lines.append("let " + name + " = " + ", ".join(sides))
    (ROOT / "ocaml/lib/small_body_extensions.ml").write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    generate()
