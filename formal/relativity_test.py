"""Numerical cross-check of Principles.PostNewtonian, including Earth J2."""

from functools import partial

import numpy as np
from binary_test import OBLIQUITY, compare, earth_shape, resolve, validate
from orbit_test import C, coefficients

# LP150Q with permanent tide, unnormalized, JPL D-32296. The
# aligned second-degree potential reduces to Figure.combine.
LUNAR = (2.033542482111609e-4 + 6 * 2.240509900845084e-5) * (1738 / 149597870.7) ** 2


# DE440 header ASUN, J2SUN, MOISUN, OMGSUN and Park et al. eq. 37–39.
SUN_RADIUS = 696000 / 149597870.7
SOLAR_J2_R2 = 2.1961391516529825e-7 * SUN_RADIUS**2
SPIN = 0.06884 * SUN_RADIUS**2 * 0.24756443290699712 / C**2


def solar_pole():
    a, d = np.radians([286.13, 63.87])
    x, y, z = np.cos(d) * np.cos(a), np.cos(d) * np.sin(a), np.sin(d)
    s, c = np.sin(OBLIQUITY), np.cos(OBLIQUITY)
    return np.array([x, y * c + z * s, z * c - y * s])


def solar_shape(mass, p, distances, weights):
    """Sun-to-body pairs, common inverse seventh power for J2 and spin."""
    z = solar_pole()
    size = len(mass) - 1
    q, w = distances[:, :size], weights[:, :size]
    h, w2, w3, inv7, radial, inv5 = np.empty((6, *q.shape))
    r, vel, bracket, axis, omega = np.empty((5, *q.shape, 3))

    def add(k, acc):
        def conv(a, b, pattern="ab,ab->b"):
            return np.einsum(pattern, a[: k + 1], b[k::-1])

        r[k] = p[k, 1:] - p[k, 0]
        vel[k] = (k + 1) * (p[k + 1, 1:] - p[k + 1, 0])
        h[k] = r[k] @ z
        w2[k] = conv(w, w)
        w3[k] = conv(w, w2)
        inv7[k] = conv(q, w3)
        radial[k] = 5 * conv(h, h) - q[k]
        bracket[k] = conv(radial, r, "ab,abc->bc") - 2 * conv(h, q)[:, None] * z
        f = 1.5 * SOLAR_J2_R2 * conv(inv7, bracket, "ab,abc->bc")
        acc[1:] += mass[0] * f
        acc[0] -= mass[1:] @ f
        inv5[k] = conv(q, inv7)
        axis[k] = 3 * conv(h, r, "ab,abc->bc") - q[k, :, None] * z
        omega[k] = mass[0] * SPIN * conv(inv5, axis, "ab,abc->bc")
        acc[1:] += 2 * np.sum(np.cross(omega[: k + 1], vel[k::-1]), axis=0)

    return add


def correction(mass, i, j, p, q, w, lunar=0, spin=False):
    """Park et al. (2021), equation 27, order reduced. No solar term
    separately. Both directions share the same distance and inverse cube."""
    n, m = q.shape
    u, speed = np.zeros((2, n, len(mass)))
    velocity, newtonian = np.empty((2, n, len(mass), 3))
    r, y = np.empty((2, n, m, 3))
    inverse = np.empty_like(q)
    r_dot_v = np.empty((2, n, m))
    projected, radial, tangent = np.empty((3, 2, n, m))
    combined = np.empty((2, n, m, 3))
    figure = earth_shape(mass, i, j, p, q, w, lunar)
    if spin:
        add_sun = solar_shape(mass, p, q, w)

    def add(k, acc):
        def conv(a, b, pattern="ab,ab->b"):
            return np.einsum(pattern, a[: k + 1], b[k::-1])

        # Potentials and Newtonian accelerations at each body. Store
        # before adding any 1PN or Earth figure term.
        inverse[k] = conv(q, w)
        np.add.at(u[k], i, mass[j] * inverse[k])
        np.add.at(u[k], j, mass[i] * inverse[k])
        newtonian[k] = acc
        velocity[k] = (k + 1) * p[k + 1]
        speed[k] = conv(velocity, velocity, "abc,abc->b")
        r[k] = p[k, i] - p[k, j]
        y[k] = velocity[k, i] - velocity[k, j]
        relative = conv(y, y, "abc,abc->b")
        for idx, body in enumerate((i, j)):
            r_dot_v[idx, k] = conv(r, velocity[: k + 1, body], "abc,abc->b")
        diff = r_dot_v[0, k] - r_dot_v[1, k]
        for idx, (dst, src, sign) in enumerate(((i, j, 1), (j, i, -1))):
            a = newtonian[: k + 1, src]
            proj = r_dot_v[1 - idx]
            projected[idx, k] = conv(proj, inverse)
            radial[idx, k] = sign * (
                4 * u[k, dst]
                + u[k, src]
                + speed[k, dst]
                - 2 * relative
                + 1.5 * conv(projected[idx], projected[idx])
            ) + 0.5 * conv(r, a, "abc,abc->b")
            tangent[idx, k] = sign * 4 * diff + proj[k]
            combined[idx, k] = (
                conv(radial[idx], r, "ab,abc->bc")
                + conv(tangent[idx], y, "ab,abc->bc")
                + 3.5 * conv(q, a, "ab,abc->bc")
            )
            np.add.at(
                acc,
                dst,
                (mass[src, None] / C**2) * conv(w, combined[idx], "ab,abc->bc"),
            )
        figure(k, acc)
        if spin:
            add_sun(k, acc)

    return add


def direct(mass, state):
    """Expanded PN.term as a full directed matrix. No Taylor coefficients,
    reverse-pair sharing or use of the compact expression in the oracle.
    """

    def dot(a, b):
        return np.sum(a * b, axis=-1)

    p, v = state[:, :3], state[:, 3:]
    r = p[:, None] - p
    d = np.linalg.norm(r, axis=-1)
    np.fill_diagonal(d, np.inf)
    potential = np.sum(mass / d, axis=1)
    field = -mass[None, :, None] * r / d[:, :, None] ** 3
    a = field.sum(axis=1)
    alpha = (
        -4 * potential[:, None]
        - potential
        + dot(v, v)[:, None]
        + 2 * dot(v, v)
        - 4 * dot(v[:, None], v)
        - 1.5 * (dot(r, v) / d) ** 2
        - 0.5 * dot(r, a)
    )
    tangent = dot(r, 4 * v[:, None] - 3 * v)
    value = (
        field * alpha[:, :, None]
        + (mass * tangent / d**3)[:, :, None] * (v[:, None] - v)
        + 3.5 * (mass / d)[:, :, None] * a
    )
    return value.sum(axis=1) / C**2


def check_pairs():
    """Exercise all 756 directed contributions away from the test orbit."""
    mass, epoch = resolve()
    rng = np.random.default_rng(42)
    for _ in range(25):
        state = epoch + rng.normal(size=epoch.shape) * np.array(
            [0.0001] * 3 + [0.00001] * 3
        )
        calculated = 2 * coefficients(mass, state, 2, False, correction)[2]
        baseline = 2 * coefficients(mass, state, 2, False, earth_shape)[2]
        np.testing.assert_allclose(
            calculated, baseline + direct(mass, state), rtol=3e-14, atol=1e-20
        )


if __name__ == "__main__":
    check_pairs()
    validate(
        "General 1PN, Earth J2",
        compare(correction, solar=False),
        (3.5, 0.017),
        (0.0049, 0.0013),
    )
    validate(
        "Add aligned Moon",
        compare(partial(correction, lunar=LUNAR), solar=False),
        (0.83, 0.0036),
        (0.0049, 0.0013),
    )
    validate(
        "Add solar J2 and spin",
        compare(partial(correction, lunar=LUNAR, spin=True), solar=False),
        (0.83, 0.0036),
        (0.0013, 0.00015),
    )
