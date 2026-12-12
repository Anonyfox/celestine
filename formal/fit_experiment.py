"""Constrained central fit from cached or fetched Horizons vectors. No output to the runtime tree.
From root run uv run --with numpy --with scipy formal/fit_experiment.py
Horizons responses are cached by URL. The independent small-body audit
sample is never used to set coefficients, splits or stopping thresholds.
"""

import re
import shutil
import subprocess
import sys
from pathlib import Path

import numpy as np
from joins import ROOT, SOURCE, segments
from numpy.polynomial import chebyshev as C
from repair_experiment import IDS, vectors
from scipy.interpolate import CubicHermiteSpline

sys.path.insert(0, str(ROOT / "ocaml/gen/small_bodies"))
sys.path.insert(0, str(ROOT / "ocaml/gen"))
import itertools

from pack_small_bodies import pack_columns
from vectors import states


def spherical(r, v):
    x, y, z = r.T
    dx, dy, dz = v.T
    m = np.hypot(x, y)
    dm = (x * dx + y * dy) / m
    d = np.hypot(m, z)
    return (
        np.stack([np.arctan2(y, x), np.arctan2(z, m), d], axis=1),
        np.stack(
            [(x * dy - y * dx) / m**2, (m * dz - z * dm) / d**2, (m * dm + z * dz) / d],
            axis=1,
        ),
    )


def base(params, jd):
    """Elements.atDay with the implicit Kepler tangent, radians and AU per day."""
    a, e, i, node, p, m, n, de, di, dn, dp, da = params
    da, de, di, dn, dp = np.array([da, de, di, dn, dp]) / 36525
    d = jd - 2451545
    a, e, i, node, p, m = (
        a + da * d,
        e + de * d,
        i + di * d,
        node + dn * d,
        p + dp * d,
        m + n * d,
    )
    E = m.copy()
    for _ in range(20):
        delta = (m + e * np.sin(E) - E) / (1 - e * np.cos(E))
        E += delta
        if np.max(abs(delta)) < 1e-12:
            break
    c, s = np.cos(E), np.sin(E)
    dE = (n + de * s) / (1 - e * c)
    b = np.sqrt(1 - e * e)
    x, y = c - e, b * s
    dx, dy = -s * dE - de, b * c * dE - e * de * s / b
    cp, sp = np.cos(p), np.sin(p)
    u, v = cp * x - sp * y, sp * x + cp * y
    du, dv = cp * dx - sp * dy - dp * v, sp * dx + cp * dy + dp * u
    ci, si = np.cos(i), np.sin(i)
    xyz = np.stack([u, ci * v, si * v], axis=1)
    vel = np.stack([du, ci * dv - di * si * v, si * dv + di * ci * v], axis=1)
    pos, rate = spherical(xyz, vel)
    pos[:, 0] += node
    rate[:, 0] += dn
    rate[:, 2] = da * pos[:, 2] + a * rate[:, 2]
    pos[:, 2] *= a
    return pos, rate


def residual(params, jd, r, v):
    a, b = spherical(r, v)
    p, q = base(params, jd)
    delta = a - p
    delta[:, 0] = (delta[:, 0] + np.pi) % (2 * np.pi) - np.pi
    return delta, b - q


def constrain(c, ends):
    """Parity projection, then exact lattice closure in the four lowest modes."""
    k = np.arange(len(c))
    H = np.stack([(-1) ** k, np.ones_like(k), (-1) ** (k + 1) * k * k, k * k])
    l, r, u, v = ends - H @ c
    for parity, value, slope in [
        (0, (l + r) / 2, (v - u) / 2),
        (1, (r - l) / 2, (v + u) / 2),
    ]:
        indices = k[parity::2]
        n, m, f = len(indices), sum(indices**2), sum(indices**4)
        c[indices] += (
            (value * f - slope * m) + indices[:, None] ** 2 * (slope * n - value * m)
        ) / (n * f - m * m)
    result = np.zeros_like(c, dtype=np.int64)
    for parity in [0, 1]:
        debt = np.zeros(3)
        for j in reversed(k[4 + parity :: 2]):
            result[j] = np.rint(c[j] + debt / (j * j))
            debt += (c[j] - result[j]) * (j * j)
    l, r, u, v = ends - H @ result
    result[2] = (v - u) // 8
    result[3] = (u + v - r + l) // 16
    result[0] = (l + r) // 2 - result[2]
    result[1] = (r - l) // 2 - result[3]
    assert np.array_equal(H @ result, ends)
    return result


def fit(name, params, scale, degree, quantum, tolerance, count):
    data = states(name, 2378488.5, 2524604.5)
    times = data[:, 0]
    orbit = CubicHermiteSpline(times, data[:, 1:4], data[:, 4:7])
    factors = np.array([scale, scale, 1]) / quantum

    def model(t):
        p, v = residual(params, t, orbit(t), orbit(t, 1))
        return p * factors, v * factors

    lo, hi = 2378492.5, 2524598.5
    bounds = np.linspace(lo, hi, 1 + count)
    x = np.cos(np.pi * np.arange(2 * degree + 1) / (2 * degree))
    train, velocity = model(times)
    for _ in range(12):
        widths = np.diff(bounds)
        narrow = np.minimum(np.r_[widths[0], widths], np.r_[widths, widths[-1]])
        p, v = model(bounds)
        y = 16 * np.rint(p / 16).astype(np.int64)
        rates = 16 * np.rint(v * narrow[:, None] / 32).astype(np.int64)
        coeff = []
        split = []
        peak = np.zeros((2, 3))
        for j, (t, w) in enumerate(zip(bounds, widths)):
            c = C.chebfit(x, model(t + (1 + x) * w / 2)[0], degree)
            ends = np.stack(
                [
                    y[j],
                    y[j + 1],
                    rates[j] * round(w / narrow[j]),
                    rates[j + 1] * round(w / narrow[j + 1]),
                ]
            )
            z = constrain(c, ends)
            coeff.append(z)
            region = slice(*np.searchsorted(times, [t, t + w]))
            err = C.chebval(2 * (times[region] - t) / w - 1, z).T - train[region]
            dv = (
                C.chebval(2 * (times[region] - t) / w - 1, C.chebder(z)).T * 2 / w
                - velocity[region]
            )
            peak = np.maximum(peak, abs(np.stack([err, dv])).max(axis=1) / factors)
            if abs(err).max() * quantum > tolerance:
                split.append(t + w / 2)
        if not split:
            return bounds, np.array(coeff), factors, times, peak
        bounds = np.sort(np.r_[bounds, split])
    raise ValueError("failed to reach tolerance")


def pack(bounds, coeff, *, epoch=0, grain=1, quantum=1, scale=1):
    ints = []
    previous = None
    widths = np.diff(bounds)
    unit = min(widths)
    for width, c in zip(widths, coeff, strict=True):
        assert width % unit == 0
        ints.append(round(width / unit))
        for k, axis in enumerate(c.T.tolist()):
            start = sum(axis[::2]) - sum(axis[1::2])
            ints.extend(
                [axis[0] if previous is None else start - previous[k], *axis[1:]]
            )
        previous = c.sum(axis=0).tolist()
    degrees = [coeff.shape[1] - 1] * 3
    count, offsets, rice, data = pack_columns(
        [2 * i if i >= 0 else -2 * i - 1 for i in ints], degrees
    )
    # Decode the packed stream through the independent reader before checking.
    source = (
        f'start = {epoch}; grain = {grain}; quantum = {quantum}; scale = {scale}; '
        f'count = {count}; rice = "{rice}"; '
        + "degrees = [|"
        + ";".join(map(str, degrees))
        + "|]; "
        + "directory = [|"
        + ";".join(map(str, offsets))
        + "|]; "
        + "data = {packed|"
        + data
        + "|packed}"
    )
    return source, data


def payload(bounds, coeff):
    source, data = pack(bounds, coeff)
    widths = np.diff(bounds)
    decoded = list(segments(source))
    assert np.array_equal([row[2] for row in decoded], coeff.transpose(0, 2, 1))
    assert np.array_equal([row[1] for row in decoded], widths / min(widths))

    def entry(row, axis):
        return " ".join(map(str, [row[1], *row[2][axis]]))

    joins = [
        entry(a, i) + "|" + entry(b, i)
        for a, b in itertools.pairwise(decoded)
        for i in range(3)
    ]
    return len(data), joins


def compact_length(bounds, coeff):
    """Rice bit count with the six redundant columns omitted inside each
    block. Counts final word padding. No directories or headers included.
    Restoration is checked by Lean after standard packing and decoding.
    """
    widths = np.diff(bounds)
    rows = np.column_stack(
        (
            np.rint(widths / min(widths)).astype(np.int64),
            coeff.transpose(0, 2, 1).reshape(len(coeff), -1),
        )
    )
    codes = np.where(rows < 0, -2 * rows - 1, 2 * rows)
    lengths = np.zeros(len(rows), dtype=np.int64)
    for i, c in enumerate(codes.T):
        active = slice(None, None, 8 if i and (i - 1) % coeff.shape[1] < 2 else 1)
        options = [k + 1 + (c[active] >> k) for k in range(19)]
        lengths[active] += min(options, key=np.sum)
    return sum(
        2 * ((sum(lengths[i : i + 8]) + 12) // 13) for i in range(0, len(rows), 8)
    )


def check(name, source, degree=14, quantum=2e-7, tolerance=5e-6):
    rows = list(segments(source))
    params = [
        float(v) for v in re.search(r"kepler = \[\|([^|]+)", source)[1].split(";")
    ]

    # Compare against a common starting mesh. Require no increase in the
    # six separate training maxima, the degree or the packed payload size.
    def candidate(n, deg, q):
        b, c, f, t, peak = fit(name, params, float(rows[0][4]), deg, q, tolerance, n)
        length, joins = payload(b, c)
        return length, peak, b, c, f, t, joins

    initial = 16 if name == "chiron" else 128
    winner = candidate(initial, degree, quantum)
    ceiling = winner[1]
    if "--search" in sys.argv:
        # The 146106-day span is divisible by 9. These grids have exact
        # binary endpoints after dyadic subdivision, including at the join.
        for count in [72, 96, 128, 144]:
            for deg in [10, 12, 14]:
                n = count // 8 if name == "chiron" else count
                option = candidate(n, deg, quantum)
                if option[0] < winner[0] and np.all(option[1] <= ceiling):
                    winner = option
    length, _, bounds, coeff, factors, train, joins = winner
    if "--certificate" in sys.argv:
        directory = ROOT / "formal/.lake/candidate"
        directory.mkdir(parents=True, exist_ok=True)
        record, _ = pack(
            bounds, coeff, epoch=bounds[0], grain=min(np.diff(bounds)),
            quantum=quantum, scale=float(rows[0][4]),
        )
        (directory / (name + ".txt")).write_text(record)
    degree = coeff.shape[1] - 1
    dates = np.array(
        [
            float(t) + float(w) * q
            for t, w, *_ in rows
            for q in (0.037191, 0.381966011, 0.946083)
        ]
    )
    refs = vectors(name, dates)
    keep = (dates < bounds[-1]) & ~np.isin(dates, train)
    ts = dates[keep]
    p, v = residual(params, ts, refs[keep, :3], refs[keep, 3:])

    def error(edges, cs, units):
        result = []
        for t in ts:
            j = np.searchsorted(edges, t) - 1
            w = edges[j + 1] - edges[j]
            x = 2 * (t - edges[j]) / w - 1
            result.append(
                [[C.chebval(x, c), C.chebval(x, C.chebder(c)) * 2 / w] for c in cs[j]]
            )
        return (
            np.array(result) / units[None, :, None] - np.stack([p, v], axis=2)
        ) * np.array([180 * 3600 / np.pi, 180 * 3600 / np.pi, 149597870.7])[
            None, :, None
        ]

    old = error(
        [float(r[0]) for r in rows] + [float(rows[-1][0] + rows[-1][1])],
        [r[2] for r in rows],
        np.array([float(rows[0][4])] * 2 + [1]) / float(rows[0][3]),
    )
    # Check every integer join in physical time before assessing the holdout.
    widths = np.diff(bounds)
    k = np.arange(degree + 1)
    assert np.array_equal(coeff[:-1].sum(axis=1), ((-1) ** k) @ coeff[1:])
    assert np.array_equal(
        (k * k @ coeff[:-1]) * widths[1:, None],
        (((-1) ** (k + 1) * k * k) @ coeff[1:]) * widths[:-1, None],
    )
    new = error(bounds, coeff.transpose(0, 2, 1), factors)
    sizes = [len(source.split("{packed|")[1]), length, compact_length(bounds, coeff)]
    print(
        name,
        len(ts),
        len(coeff),
        sizes,
        abs(old).max(axis=0).round(6),
        abs(new).max(axis=0).round(6),
        flush=True,
    )
    return np.stack([old, new]), sizes, joins


if __name__ == "__main__":
    runs = [
        check(name, source)
        for name, source in re.findall(
            r"let (\w+) = \{(.*?)\|packed\}", SOURCE, re.DOTALL
        )
        if name in IDS and (not set(sys.argv[1:]).intersection(IDS) or name in sys.argv)
    ]
    errors = np.concatenate([r[0] for r in runs], axis=1)
    print(errors.shape, np.sum([r[1] for r in runs], axis=0))
    print(abs(errors).max(axis=1), np.sqrt(np.mean(errors**2, axis=1)))

    lake = shutil.which("lake") or Path.home() / ".elan/bin/lake"
    subprocess.run(
        [lake, "env", "lean", "--run", "Certify.lean"],
        cwd=ROOT / "formal",
        input="".join(row + "\n" for run in runs for row in run[2]),
        text=True,
        check=True,
    )
