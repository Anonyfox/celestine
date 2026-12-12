"""Reproduce the two polynomials in lib/harmonics.ml with Python's decimal library.

Interpolate cos(sqrt(z)) and sin(sqrt(z))/sqrt(z) at Chebyshev
nodes on [0, (pi/2)^2]. Work at 90 decimal digits and round each coefficient
only after assembling the interpolant. The printing precision depends on the
maximum contribution of each term. The native and Melange harmonic tests
check the rounded evaluator against the platform sine and cosine.
"""
from decimal import Decimal, getcontext
from math import ceil, factorial, log10

getcontext().prec = 90
PI = Decimal("3.1415926535897932384626433832795028841971693993751058209749445923078164062862")
N = 9


def series(z, odd):
    return sum((-1) ** i * z**i / factorial(2 * i + odd) for i in range(45))


def coefficients(odd):
    # Preserve the exact cosine constant and slope at the origin.
    fixed = [Decimal(1), Decimal("-0.5")] if odd == 0 else []
    count = N - len(fixed)
    nodes = [
        (1 + series((PI * (2 * i + 1) / (2 * count)) ** 2, 0)) * PI**2 / 8
        for i in range(count)
    ]
    result = [Decimal(0)] * count
    for i, x in enumerate(nodes):
        basis = [Decimal(1)]
        for j, y in enumerate(nodes):
            if j != i:
                # Multiply the current polynomial by (z-y)/(x-y).
                basis = [
                    ((basis[k - 1] if k else 0) - (y * basis[k] if k < len(basis) else 0)) / (x - y)
                    for k in range(len(basis) + 1)
                ]
        value = (series(x, odd) - sum(c * x**k for k, c in enumerate(fixed))) / x**len(fixed)
        for k, b in enumerate(basis):
            result[k] += b * value

    for k, exact in enumerate(fixed + result):
        value = float(exact)
        digits = min(17, max(1, ceil(log10(abs(value) * 2.468**k / 5e-18))))
        yield float(format(value, f".{digits}g"))


if __name__ == "__main__":
    for name, odd in [("cos_poly", 0), ("sin_poly", 1)]:
        print(name, *coefficients(odd), sep="\n  ")
