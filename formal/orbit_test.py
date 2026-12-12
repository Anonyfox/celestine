"""Numerical cross-check of Principles only. One initial state per body. No runtime writes.

Geometric ecliptic J2000, AU and TDB days. Compare on every Horizons
four-day sample in both directions for a decade. Requires NumPy.
"""

import itertools
import sys
from pathlib import Path
from unittest.mock import patch

import numpy as np
from seed_domains import inputs, tier

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "ocaml/gen/small_bodies"))
from vectors import BODIES, states

# Same order as the J2000 states. Horizons IDs 1–9 are system barycentres.
SYSTEMS = (
    "mercury",
    "venus",
    "earth-moon",
    "mars",
    "jupiter",
    "saturn",
    "uranus",
    "neptune",
    "pluto",
)
PRIMARY = ("chiron", "ceres", "pallas", "juno", "vesta")
PERTURBERS = (7, 10, 15, 16, 31, 52, 65, 87, 88, 107, 511, 704)
NAMES = (*SYSTEMS, *PRIMARY, *(f"asteroid {n}" for n in PERTURBERS))
GROUPS = {
    "planetary systems": slice(0, 9),
    "five small bodies": slice(9, 14),
    "other perturbers": slice(14, 26),
}
DAYS = 3652.5
C = 299792458 * 86400 / 149597870700  # AU per day


def kepler(gm, p, v, t):
    count, _ = tier(gm, p, v)
    mu = float(gm)
    p, v = np.array([p, v], dtype=float)
    a = 1 / (2 / np.linalg.norm(p) - v @ v / mu)
    n = np.sqrt(mu / a**3)
    x, y = np.linalg.norm(p) / a, p @ v / (n * a**2)
    m = n * t - y
    u = m
    for j in range(count):
        sin, cos = np.sin(u), np.cos(u)
        r = 1 - (1 - x) * cos + y * sin
        slope = (1 - x) * sin + y * cos
        z = (m - u) + slope
        u = u + (z / r if j == 0 and count == 4 else z * r / (r * r + slope * z / 2))
    sin, cos = np.sin(u[:, None]), np.cos(u[:, None])
    r = 1 - (1 - x) * cos + y * sin
    pos = (1 - (1 - cos) / x) * p + (x * sin + y * (1 - cos)) * (v / n)
    vel = (-n * sin / x * p + (x * cos + y * sin) * v) / r
    return np.concatenate([pos, vel], axis=1)


def coefficients(mass, state, order, relativistic, figure=None):
    """Normalized derivatives, one convolution per unordered pair."""
    i, j = np.triu_indices(len(mass), 1)
    p = np.empty((order + 1, len(mass), 3))
    r = np.empty((order - 1, len(i), 3))
    q, w = np.empty((2, order - 1, len(i)))
    p[0], p[1] = state[:, :3], state[:, 3:]
    if relativistic:
        # The first block of pairs has i = Sun. Reverse it to get
        # Sun-to-body positions. q and w are invariant under reversal.
        sun = slice(0, len(mass) - 1)
        u = np.empty((order, len(mass) - 1, 3))
        v, combined = np.empty((2, order - 1, len(mass) - 1, 3))
        radial, dq = np.empty((2, order - 1, len(mass) - 1))
        u[0] = p[0, 1:] - p[0, 0]
    if figure is not None:
        add_figure = figure(mass, i, j, p, q, w)
    for k in range(order - 1):
        r[k] = p[k, i] - p[k, j]
        half = (k + 1) // 2
        q[k] = 2 * np.einsum("abc,abc->b", r[:half], r[: k + 1][::-1][:half])
        if k % 2 == 0:
            q[k] += np.einsum("bc,bc->b", r[half], r[half])
        if k:
            w[k] = -np.einsum(
                "a,ab,ab->b", 2 * k + np.arange(1, k + 1), q[1 : k + 1], w[:k][::-1]
            ) / (2 * k * q[0])
        else:
            w[0] = 1 / (q[0] * np.sqrt(q[0]))
        b = np.einsum("abc,ab->bc", r[: k + 1], w[k::-1])
        acc = np.zeros_like(p[0])
        np.add.at(acc, i, -mass[j, None] * b)
        np.add.at(acc, j, mass[i, None] * b)
        if relativistic:
            # Solar.jet. The last derivative of q uses p[k+1], already known.
            u[k + 1] = p[k + 1, 1:] - p[k + 1, 0]
            v[k] = (k + 1) * u[k + 1]
            dq[k] = (k + 1) * np.einsum("abc,abc->b", u[: k + 2], u[k + 1 :: -1])
            potential = mass[0] * np.einsum("ab,ab->b", q[: k + 1, sun], w[k::-1, sun])
            radial[k] = 4 * potential - np.einsum("abc,abc->b", v[: k + 1], v[k::-1])
            combined[k] = np.einsum(
                "ab,abc->bc", radial[: k + 1], u[k::-1]
            ) + 2 * np.einsum("ab,abc->bc", dq[: k + 1], v[k::-1])
            acc[1:] += (
                mass[0]
                / C**2
                * np.einsum("ab,abc->bc", w[: k + 1, sun], combined[k::-1])
            )
        if figure is not None:
            add_figure(k, acc)
        p[k + 2] = acc / ((k + 1) * (k + 2))
    return p


def coupled(mass, state, times, order, step, relativistic=False, figure=None):
    result = np.empty((len(times), len(mass) - 1, 6))
    for sign in (-1, 1):
        now, current = 0, state
        indices = np.flatnonzero(times * sign > 0)[::sign]
        for idx in indices:
            while now != times[idx]:
                dt = sign * min(step, abs(times[idx] - now))
                p = coefficients(mass, current, order, relativistic, figure)
                pos = np.polynomial.polynomial.polyval(dt, p)
                vel = np.polynomial.polynomial.polyval(
                    dt, p[1:] * np.arange(1, order + 1)[:, None, None]
                )
                current = np.concatenate([pos, vel], axis=1)
                now += dt
            result[idx] = current[1:] - current[0]
    return result


def error(actual, reference):
    p, q = actual[..., :3], reference[..., :3]
    angle = np.arctan2(np.linalg.norm(np.cross(p, q), axis=-1), (p * q).sum(axis=-1))
    velocity = np.linalg.norm(actual[..., 3:] - reference[..., 3:], axis=-1)
    return np.degrees(angle) * 3600, velocity * 149597870700 / 86400


def reference(t, names=NAMES):
    # Extend the test reader's name map for this call only. The queries
    # use uncorrected heliocentric vectors for every target, including Pluto.
    extra = {name: str(i) for i, name in enumerate(SYSTEMS, 1)}
    extra.update({f"asteroid {n}": f"{n};" for n in PERTURBERS})
    extra.update(Earth="399", Moon="301")
    with patch.dict(BODIES, extra):
        obs = np.stack(
            [states(name, t[0] + 2451545, t[-1] + 2451545) for name in names], axis=1
        )
    assert (obs[:, :, 0] == obs[:, :1, 0]).all()
    np.testing.assert_array_equal(obs[:, 0, 0] - 2451545, t)
    return obs[:, :, 1:]


def compare():
    mass, seeds = inputs()
    start = np.array(seeds, dtype=float).reshape(-1, 6)
    gm = np.array(mass, dtype=float)
    # Build the signed time grid before reading any validation state.
    t = np.arange(-DAYS, DAYS, 4)
    assert len(t) == 1827 and 0 not in t
    drifts = []
    for i in range(1, len(mass)):
        s = [seeds[6 * i + j] - seeds[j] for j in range(6)]
        drifts.append(kepler(mass[0] + mass[i], s[:3], s[3:], t))
    direct = np.stack(drifts, axis=1)
    full = coupled(gm, start, t, 18, 4)
    check = coupled(gm, start, t, 20, 2)
    solar = coupled(gm, start, t, 18, 4, True)
    refined = coupled(gm, start, t, 20, 2, True)
    fine = coupled(gm, start, t, 22, 1, True)
    # Only the following comparison uses multi-epoch reference data.
    ref = reference(t)
    print("Maximum heliocentric direction (arcsec) and velocity vector (m/s)")
    print(
        "Kepler, Newtonian, solar 1PN, Newtonian sensitivity, solar sensitivity, solar (2 d), solar sensitivity (2 vs 1 d)"
    )
    errors = [
        error(direct, ref),
        error(full, ref),
        error(solar, ref),
        error(check, full),
        error(refined, solar),
        error(refined, ref),
        error(fine, refined),
    ]

    def report(label, selection):
        print(
            f"{label:<19}",
            *(
                f"{a[selection].max():.8g} / {v[selection].max():.8g}"
                for a, v in errors
            ),
        )

    for group, cols in GROUPS.items():
        print(group)
        for days in (4, 32, 366, DAYS):
            mask = abs(t) <= days
            report(f"{days} d ({mask.sum() * len(NAMES[cols])})", (mask, cols))
    report("all targets", slice(None))
    for i, name in enumerate(NAMES):
        report(name, (slice(None), i))

    for name, (a, v) in zip(
        ("Kepler", "Newtonian", "solar 1PN"), errors[:3], strict=True
    ):
        j, i = np.unravel_index(a.argmax(), a.shape)
        print(f"{name} worst direction: {NAMES[i]}, JD {t[j] + 2451545} TDB")
        assert np.isfinite(a).all() and np.isfinite(v).all()
    # These are regression checks on this fixed experiment, not global bounds.
    primary = GROUPS["five small bodies"]
    for a, v in errors[3:5]:
        assert a[:, primary].max() < 1e-6 and v[:, primary].max() < 1e-7
    for coarse, fine in itertools.pairwise(errors[:3]):
        for before, after in zip(coarse, fine, strict=True):
            assert np.all(
                after[:, primary].max(axis=0) < before[:, primary].max(axis=0)
            )
    assert errors[2][0][:, primary].max() < 0.0035
    assert errors[2][1][:, primary].max() < 0.00031
    # Sweep every system. The coarse 4 d integration is sensitive at
    # Mercury. Use the 2 d solution for comparisons with binary_test.
    for a, v in errors[3:5]:
        assert a.max() < 0.001 and v.max() < 0.00024
    a, v = errors[5]
    assert a.max() < 1.65 and v.max() < 0.24
    assert a[:, GROUPS["other perturbers"]].max() < 0.0005
    assert errors[6][0].max() < 1e-5 and errors[6][1].max() < 1e-5


if __name__ == "__main__":
    compare()
