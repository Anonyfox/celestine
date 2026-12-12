# /// script
# requires-python = ">=3.11"
# dependencies = ["gmpy2==2.2.2"]
# ///
"""uv run formal/check_harmonics.py [--write]. Products are test-only.

The analytic oracle uses MPFR and sums powers in ascending order. The
interval audit instead follows the OCaml operation graph, with exact
rational bounds rounded *outward* to a 110-bit fractional grid.
"""

import argparse
import math
import json
import re
from fractions import Fraction as Q
from pathlib import Path

import gmpy2 as mp

ROOT = Path(__file__).resolve().parents[1]
LIB = ROOT / "ocaml/lib"
FIXTURE = ROOT / "ocaml/test/harmonic_accuracy/oracle.ml"
UNIT = Q(1, 2**53)
TINY = Q(1, 2**100)
EPS = Q(35, 10**16)
GRID = 2**110


def up(v):
    return Q(math.ceil(v * GRID), GRID)


def noise(m):
    return up(m * UNIT + TINY)


# Each pair contains an ideal magnitude and an absolute arithmetic error.
def plus(a, b):
    x, e = a
    y, f = b
    return up(x + y), up(e + f + noise(x + y + e + f))


def times(a, b):
    x, e = a
    y, f = b
    delta = (x + e) * f + e * y
    return up(x * y), up(delta + noise((x + e) * (y + f)))


def divided(a, d):
    x, e = a
    return up(x / d), up(e / d + noise((x + e) / d))


def axis_bounds(orders, full, selected_mean):
    tau = (Q(1, 2), 0)
    value = rate = (Q(0), Q(0))
    mean = (abs(Q(selected_mean)), 0) if not full else (Q(0), 0)
    for i in reversed(range(len(orders))):
        subtotal = slope = (Q(0), Q(0))
        for j, (af, bf, cf) in enumerate(orders[i]):
            a, b, c = [(abs(Q(v)), 0) for v in (af, bf, cf)]
            phase = plus(b, times(c, tau))
            assert sum(phase) <= 1048576, "phase outside the proved kernel"
            trig = (1, up(EPS + phase[1]))
            subtotal = plus(subtotal, times(a, trig))
            if full or (i == 0 and j < 6):
                slope = plus(slope, times(times(a, c), trig))
        rate = plus(plus(times(rate, tau), value) if full else mean, slope)
        value = plus(times(value, tau), subtotal)
    return divided(value, Q(10**8))[1], divided(rate, Q(36525000000000))[1]


def read_axes(path):
    text = path.read_text()
    axes = {}
    for name, body in re.findall(r"let (\w+) = \[\|(.*?)^\|\]", text, re.S | re.M):
        orders = []
        for order in re.findall(r"\[\|(.*?)\|\]", body, re.S):
            values = [float(t.strip()) for t in order.split(";") if t.strip()]
            assert len(values) % 3 == 0
            orders.append(list(zip(*[iter(values)] * 3)))
        assert orders
        axes[name] = orders
    return axes


def sync_words():
    kernel = (LIB / "harmonics.ml").read_text()
    proof = (ROOT / "formal/Celestine/HarmonicPolynomial.lean").read_text()
    phase = (ROOT / "formal/Celestine/HarmonicPhase.lean").read_text()
    reduction = (ROOT / "formal/Celestine/HarmonicReduction.lean").read_text()
    # Read the decimal constants from the operations that use them. The
    # actual dyadics, including 1/pi, must match the Lean specification.
    multiple = kernel.split("multiple x =", 1)[1].split("let[", 1)[0]
    remainder = kernel.split("remainder x n =", 1)[1].split("let[", 1)[0]
    reciprocal, shift, second_shift = re.findall(r"\d+\.\d*", multiple)
    hi, lo = re.findall(r"\d+\.\d*(?:e-\d+)?", remainder)
    for lean, label, value in [
        (phase, "high", hi),
        (phase, "low", lo),
        (reduction, "invPi", reciprocal),
        (reduction, "magic", shift),
    ]:
        rational = re.search(r"def " + label + r" : ℝ := ([0-9 /]+)", lean)[1]
        assert Q(rational.replace(" ", "")) == Q(float(value))
    assert shift == second_shift
    for parity, name in enumerate(("cos", "sin")):
        body = (
            kernel.split(name + "_poly", 1)[1]
            .split("let z2", 1)[0]
            .split("lo +.", 1)[0]
        )
        words = re.findall(r"(?<![A-Za-z0-9])(-?\d+\.\d+(?:e-\d+)?)", body)
        modeled = proof.split(name + "Words : List ℚ := [", 1)[1].split("]", 1)[0]
        coeff = [Q(float(x)) for x in words]
        assert coeff == [Q(x.strip().strip("()")) for x in modeled.split(",")]
        residual = [
            (coeff[i] if i < len(coeff) else 0)
            - Q((-1) ** i, math.factorial(2 * i + parity))
            for i in range(12)
        ]
        controls = [
            sum(
                residual[i] * Q(5, 2) ** i * Q(math.comb(j, i), math.comb(11, i))
                for i in range(j + 1)
            )
            for j in range(12)
        ]
        modeled = proof.split(name + "Controls : List ℚ := [", 1)[1].split("]", 1)[0]
        assert controls == [Q(x.strip().strip("()")) for x in modeled.split(",")]


def analytic(orders, t, selected_mean):
    x = mp.mpfr(t)
    value = slope = mp.mpfr(0)
    partial = mp.mpfr(selected_mean)
    for i, terms in enumerate(orders):
        for j, (a, b, c) in enumerate(terms):
            phase = mp.mpfr(b) + mp.mpfr(c) * x
            s, co = mp.sin_cos(phase)
            v = a * co
            dv = -mp.mpfr(a) * c * s
            value += x**i * v
            slope += x**i * dv
            if i:
                slope += i * x ** (i - 1) * v
            if i == 0 and j < 6:
                partial += dv
    return [value / 10**8, slope / 36525000000000, partial / 36525000000000]


def row(values):
    return "  (" + ", ".join(float(v).hex() for v in values) + ");"


def mean_for(name, orders):
    # Vsop_planet uses the secular longitude coefficient, zero on other axes.
    return orders[1][0][0] if name == "mercury_longitude" else 0.0


def omitted_rate(orders, mean):
    limit = Q(1, 2)
    bound = Q(0)
    secular = Q(0)
    for i, terms in enumerate(orders):
        for j, (af, bf, cf) in enumerate(terms):
            a, b, c = map(Q, (af, bf, cf))
            if i == 1 and b == 0 and c == 0:
                secular += a
                continue
            if i:
                bound += i * limit ** (i - 1) * abs(a)
            if i or j >= 6:
                bound += limit**i * abs(a * c)
    return (abs(secular - Q(mean)) + bound) / 36525000000000


def fixture(axes, precision):
    with mp.context(mp.get_context(), precision=precision):
        phases = {
            0.0,
            math.nextafter(0.0, 1.0),
            -(2.0**20),
            2.0**20,
            math.nextafter(2.0**20, 0.0),
        }
        for n in (0, 1, 31, 1024, 65537, 333771):
            for frac in (0.0, 0.5):
                x = float((n + mp.mpfr(frac)) * mp.const_pi())
                for y in (math.nextafter(x, -math.inf), x, math.nextafter(x, math.inf)):
                    phases.update([y, -y])
        lines = [
            "(* Generated by formal/check_harmonics.py using MPFR. *)",
            "let phases = [|",
        ]
        for x in sorted(phases):
            lines.append(row([x, *mp.sin_cos(mp.mpfr(x))]))
        lines.append("|]")
        # Reduce in rational step units before evaluating pi. Exact quadrant
        # identities preserve the zeros at cardinal points.
        lines.append("let steps = [|")
        probes = {0.0, 0.125, -0.5, 255.999999999, 512.5, 1023.875}
        for e in (52, 53, 61, 62, 63, 1023):
            x = 2.0**e
            for neighbor in (math.nextafter(x, 0.0), x, math.nextafter(x, math.inf)):
                probes.update([neighbor, -neighbor])
        for x in sorted(probes):
            quadrant, residual = divmod(Q(x) % 1024, 256)
            residual = mp.mpfr(residual.numerator) / residual.denominator
            sn, cs = mp.sin_cos(residual * mp.const_pi() / 512)
            sn, cs = [(sn, cs), (cs, -sn), (-sn, -cs), (-cs, sn)][quadrant]
            lines.append(row([x, sn, cs]))
        lines.append("|]")
        for name, orders in axes.items():
            lines.append("let " + name + " = [|")
            for t in (
                -0.5,
                -0.38125,
                -0.125,
                -(2.0**-40),
                0.0,
                2.0**-40,
                0.026,
                0.375,
                0.5,
            ):
                lines.append(row([t, *analytic(orders, t, mean_for(name, orders))]))
            lines.append("|]")
        return "\n".join(lines) + "\n"


def frame_fixture(precision):
    # The frame theorem begins at the radian inputs actually passed to trig.
    angles = [
        (0.0, 0.0, 0.0, 0.0),
        (90.0, 0.0, 90.0, 1.0),
        (270.0, 90.0, -23.4, 100.0),
        (359.999999999, -89.9999999, 23.43928, 99.0),
        (123.4567, -27.13, 23.44, 0.00257),
        (45.0, 45.0, -45.0, 100.0),
    ]
    with mp.context(mp.get_context(), precision=precision):
        rows = []
        for lon, lat, eps, r in angles:
            l, b, e = (mp.mpfr(angle * (math.pi / 180)) for angle in [lon, lat, eps])
            x, y, z = (
                r * mp.cos(b) * mp.cos(l),
                r * mp.cos(b) * mp.sin(l),
                r * mp.sin(b),
            )
            rows.append(
                [
                    lon,
                    lat,
                    eps,
                    r,
                    float(x),
                    float(y * mp.cos(e) - z * mp.sin(e)),
                    float(y * mp.sin(e) + z * mp.cos(e)),
                ]
            )
        return json.dumps(rows, separators=(",", ":")).replace("],[", "],\n [") + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    sync_words()
    axes = read_axes(LIB / "earth_series.ml")
    axes["solar"] = read_axes(LIB / "solar_series.ml")["longitude"]
    assert set(axes) == {"longitude", "latitude", "radius", "solar"}
    axes.update(
        {"mercury_" + n: a for n, a in read_axes(LIB / "mercury_series.ml").items()}
    )
    for name, orders in axes.items():
        mean = mean_for(name, orders)
        value, rate = axis_bounds(orders, True, mean)
        _, partial = axis_bounds(orders, False, mean)
        print(
            f"{name}: |tau| ≤ 0.5; value {float(value):.5e}; full/day {float(rate):.5e}; selected/day {float(partial):.5e}; omitted/day {float(omitted_rate(orders, mean)):.5e}"
        )
    expected = fixture(axes, 256)
    assert expected == fixture(axes, 512)
    frames = frame_fixture(256)
    assert frames == frame_fixture(512)
    for path, data in [(FIXTURE, expected), (FIXTURE.with_name("frames.json"), frames)]:
        if args.write:
            path.write_text(data)
        else:
            assert path.read_text() == data


if __name__ == "__main__":
    main()
