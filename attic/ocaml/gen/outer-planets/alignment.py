"""Measure Mercury’s longitude origin and the joint origin and drift of Jupiter and Saturn.
Compare simultaneous geometric geocentric vectors. No apparent-place fixtures
or event epochs enter the adjustment. All files come from the pinned VSOP87
distribution or the JPL de440.bsp kernel. Run with numpy and jplephem.
"""

import hashlib
import re
import sys
from pathlib import Path
import numpy as np
from jplephem.spk import SPK

directory = Path(sys.argv[1])


def source(name, digest):
    path = directory / name
    assert hashlib.sha256(path.read_bytes()).hexdigest() == digest, name
    return path


t = np.linspace(-0.2, 0.2, 8192)


def xyz(suffix, digest, cutoff):
    v = np.zeros((3, len(t)))
    for line in source("VSOP87E." + suffix, digest).read_text().splitlines():
        if line.startswith(" VSOP"):
            axis, k = map(int, re.search(r"VARIABLE (\d).*\*T\*\*(\d)", line).groups())
        else:
            a, p, w = map(float, line.split()[-3:])
            if a * 0.201**k >= cutoff:
                v[axis - 1] += a * t**k * np.cos(p + w * t)
    return v


earth = xyz(
    "ear", "d0781ee55a8215787c5d3dfc020a4c9f2ca61c1dbd8f7d67d5a96e6f7b47b5cb", 1e-8
)
eps = np.deg2rad(84381.448 / 3600)
errors = []
with SPK.open(
    str(
        source(
            "de440.bsp",
            "a4ce9bf9b3282becc9f4b2ac3cebe03a2ae7599981aabd7265fd8482fff7c4b5",
        )
    )
) as sp:
    at = lambda a, b: sp[a, b].compute(2451545.0, 365250 * t)
    for id, suffix, digest in [
        (1, "mer", "edc57deaaaab9a44f08de65446ec059d10f8317d54c8985165068cd4e2f0c69e"),
        (5, "jup", "cad69c1c50a9e0e37192cd8de2cc03d91f29fd895b57650e226326d6bda0af65"),
        (6, "sat", "e32bee854f545af10f97291a4fe185fdd0ce1bd2727b92b1455f0cd5e610b70e"),
    ]:
        x, y, _ = xyz(suffix, digest, 1e-8) - earth
        X, Y, Z = at(0, id) - at(0, 3) - at(3, 399)
        angle = np.arctan2(Y * np.cos(eps) + Z * np.sin(eps), X) - np.arctan2(y, x)
        error = np.rad2deg(np.angle(np.exp(1j * angle))) * 3600
        if id == 1:
            print("Mercury mean longitude offset, arcsec", np.mean(error))
        else:
            errors.extend(error)
print(
    "J2000 arcseconds and arcseconds per Julian century",
    np.linalg.lstsq(
        np.tile(np.column_stack([np.ones_like(t), 10 * t]), (2, 1)), errors, rcond=None
    )[0],
)
