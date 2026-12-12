"""Resolve the Earth and Moon with one additional relative state.
Use the same propagation equations and the same Horizons time grid.
"""

import numpy as np
from orbit_test import DAYS, GROUPS, NAMES, coupled, error, inputs, reference

# GM in km³/s² from JPL's gm_de440.tpc. Only the ratio enters the split.
EARTH = 398600.43550702266
MOON = 4902.80011845755
FRACTION = MOON / (EARTH + MOON)
PAIR = ("Earth", "Moon")


def resolve():
    mass, seeds = inputs()
    gm = np.asarray(mass, dtype=float)
    start = np.asarray(seeds, dtype=float).reshape(-1, 6)
    # The vector reader needs an interval. Keep only the epoch row.
    earth, moon = reference(np.array([0, 4]), PAIR)[0]
    relative = moon - earth
    barycentre = start[3].copy()
    mass_pair = gm[3]
    start[3] = barycentre - FRACTION * relative
    gm[3] = (1 - FRACTION) * mass_pair
    return np.append(gm, FRACTION * mass_pair), np.vstack(
        (start, barycentre + (1 - FRACTION) * relative)
    )


def systems(states):
    # Reconstitute the original 26 heliocentric comparison targets.
    p = states[:, :-1].copy()
    p[:, 2] += FRACTION * (states[:, -1] - p[:, 2])
    return p


# GGM02C, JPL D-32296. Fixed J2000 pole in ecliptic axes.
J2_R2 = 1.082626335439e-3 * (6378.1363 / 149597870.7) ** 2
OBLIQUITY = np.radians(84381.448 / 3600)
POLE = np.array([0, np.sin(OBLIQUITY), np.cos(OBLIQUITY)])


def earth_shape(mass, i, j, p, distances, weights, lunar=0):
    """Figure.jet with opposite forces for the Earth and Moon."""
    earth, moon = 3, len(mass) - 1
    pair = np.flatnonzero((i == earth) & (j == moon)).item()
    q, w = distances[:, pair], weights[:, pair]
    r, bracket = np.empty((2, len(w), 3))
    h, w2, w3, inv7, radial = np.empty((5, len(w)))

    def add(k, acc):
        def conv(a, b):
            return a[: k + 1] @ b[k::-1]

        r[k] = p[k, moon] - p[k, earth]
        h[k] = POLE @ r[k]
        w2[k] = conv(w, w)
        w3[k] = conv(w, w2)
        inv7[k] = conv(q, w3)
        radial[k] = 5 * J2_R2 * conv(h, h) - (J2_R2 + lunar) * q[k]
        bracket[k] = conv(radial, r) - 2 * J2_R2 * conv(h, q) * POLE
        field = 1.5 * conv(inv7, bracket)
        acc[moon] += mass[earth] * field
        acc[earth] -= mass[moon] * field

    return add


def compare(figure=None, solar=True):
    gm, start = resolve()
    t = np.arange(-DAYS, DAYS, 4)
    solved = coupled(gm, start, t, 20, 2, solar, figure)
    refined = coupled(gm, start, t, 22, 1, solar, figure)
    ref = reference(t)
    observed = reference(t, PAIR)
    group = systems(solved)
    a, v = error(group, ref)
    b, w = error(systems(refined), group)
    results = {}
    for label, selection in [
        *GROUPS.items(),
        *zip(NAMES, range(len(NAMES)), strict=True),
    ]:
        results[label] = tuple(float(col[:, selection].max()) for col in (a, v, b, w))
    for label, state, better, target in [
        ("Earth heliocentric", solved[:, 2], refined[:, 2], observed[:, 0]),
        ("Moon heliocentric", solved[:, -1], refined[:, -1], observed[:, 1]),
        (
            "Moon geocentric",
            solved[:, -1] - solved[:, 2],
            refined[:, -1] - refined[:, 2],
            observed[:, 1] - observed[:, 0],
        ),
    ]:
        results[label] = tuple(
            float(col.max()) for col in (*error(state, target), *error(better, state))
        )
    return results


def validate(label, results, moon_limit, planet_limit):
    """Regression limits on this grid only, in arcseconds and m/s."""
    print(label)
    print(
        "Direction (arcsec), velocity (m/s), then step/order differences in the same units"
    )
    for name, row in results.items():
        print(f"{name:<19}", *(f"{value:.9g}" for value in row))
        assert np.isfinite(row).all(), name
    for name, limits in {
        "planetary systems": (*planet_limit, 3e-6, 8e-7),
        "five small bodies": (0.0035, 0.00031, 1e-6, 1e-7),
        "other perturbers": (0.0005, 4e-5, 1e-6, 1e-7),
        "earth-moon": (0.0003, 4e-5, 1e-6, 1e-7),
        "Moon geocentric": (*moon_limit, 0.002, 1e-5),
    }.items():
        assert np.all(np.array(results[name]) < limits), (
            label,
            name,
            results[name],
            limits,
        )


if __name__ == "__main__":
    validate("Resolved pair", compare(), (111, 0.56), (0.0027, 0.00076))
    validate("Earth J2", compare(earth_shape), (21.5, 0.106), (0.0027, 0.00076))
