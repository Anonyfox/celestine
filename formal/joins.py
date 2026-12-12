"""Audit exact value and slope mismatches in packed small-body Chebyshev fits.

Run from any directory with Python 3. No OCaml or JS evaluation. Longitude and
latitude differences are in arcseconds, radial differences in km, slopes per day.
"""

import itertools
import re
from fractions import Fraction as Q
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = "\n".join(
    (ROOT / f"ocaml/lib/small_body_{name}.ml").read_text()
    for name in ("series", "extensions")
)


def block(data, rice, offset):
    word = available = 0

    def bits(n):
        nonlocal word, available, offset
        while available < n:
            a, b = [ord(c) - 35 - (ord(c) >= 92) for c in data[offset : offset + 2]]
            word |= (a + 91 * b) << available
            available += 13
            offset += 2
        value = word & ((1 << n) - 1)
        word >>= n
        available -= n
        return value

    def integer(col):
        k = ord(rice[col]) - 65
        v = bits(k)
        while bits(1) == 0:
            v += 1 << k
        return (v >> 1) ^ -(v & 1)

    return integer


def segments(source):
    def field(name):
        return re.search(r"\b" + name + r" = ([^;]+);", source)[1]

    def array(name):
        return list(map(int, re.search(name + r" = \[\|([^|]+)", source)[1].split(";")))

    directory = array("directory")
    data = source.split("{packed|")[1].split("|packed}")[0]
    rice = field("rice").strip('"')
    grain = Q(field("grain"))
    for i, offset in enumerate(directory[1::2]):
        read = block(data, rice, offset)
        day = Q(field("start")) + directory[2 * i] * grain
        previous = [0] * 3
        for row in range(min(8, int(field("count")) - 8 * i)):
            length = read(0) * grain
            coeff = []
            j = 1
            for axis, degree in enumerate(array("degrees")):
                first = read(j if row else len(rice) - 3 + axis)
                cs = [read(j + k) for k in range(1, degree + 1)]
                if row:
                    first += previous[axis] + sum(cs[::2]) - sum(cs[1::2])
                previous[axis] = first + sum(cs)
                coeff.append([first] + cs)
                j += degree + 1
            yield day, length, coeff, Q(field("quantum")), Q(field("scale"))
            day += length


def endpoint(c, sign, length):
    return (
        sum(a * sign**n for n, a in enumerate(c)),
        sum(a * n * n * sign ** (n + 1) for n, a in enumerate(c)) * 2 / length,
    )


def audit(name, source):
    rows = list(segments(source))
    print(name, len(rows) - 1, "joins")
    for axis, label in enumerate(["lon", "lat", "range"]):
        differences = []
        for (start, width, left, quantum, scale), (
            day,
            length,
            right,
            _,
            _,
        ) in itertools.pairwise(rows):
            assert start + width == day
            a, b = endpoint(left[axis], 1, width)
            c, d = endpoint(right[axis], -1, length)
            differences.append((c - a, d - b, day))
        unit = 149597870.7 if axis == 2 else 206264.80624709636 / float(scale)
        for i, kind in enumerate(["value", "rate"]):
            worst = max(differences, key=lambda x: abs(x[i]))
            print(
                label,
                kind,
                sum(x[i] != 0 for x in differences),
                f"max abs {abs(float(worst[i] * quantum) * unit):.9g}",
                "JD",
                float(worst[2]),
            )


if __name__ == "__main__":
    for name, source in re.findall(r"let (\w+) = \{(.*?)\|packed\}", SOURCE, re.DOTALL):
        audit(name, source)
