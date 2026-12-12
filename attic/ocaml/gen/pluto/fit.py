"""Regenerate Pluto’s heliocentric orbital coefficients from a local DE440 kernel.

uv run --with numpy --with jplephem ocaml/gen/pluto/fit.py
Pass --output DIRECTORY to generate into a separate directory for comparison.
Requires .cache/mercury-sextiles/de440.bsp (or --kernel PATH).
"""

import argparse
import hashlib
import re
from pathlib import Path

import numpy as np
from jplephem.spk import SPK
from numpy.polynomial import chebyshev as cheb

ROOT = Path(__file__).resolve().parents[3]
LIB = ROOT / "ocaml/lib"
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument(
    "--kernel", type=Path, default=ROOT / ".cache/mercury-sextiles/de440.bsp"
)
parser.add_argument("--output", type=Path, default=LIB)
args = parser.parse_args()
with args.kernel.open("rb") as f:
    if (
        hashlib.file_digest(f, "sha256").hexdigest()
        != "a4ce9bf9b3282becc9f4b2ac3cebe03a2ae7599981aabd7265fd8482fff7c4b5"
    ):
        raise ValueError("Expected the original JPL DE440 kernel")
kernel = SPK.open(str(args.kernel))
terms = np.array(
    [
        list(map(int, row.split(",")))
        for row in re.findall(
            r"^  \[([-0-9, ]+)\],",
            (ROOT / "src/ephemeris/planets/pluto.ts").read_text(),
            re.M,
        )
    ]
)
assert terms.shape == (43, 9)
scales = np.array([1e6, 1e6, 1e7])
base = np.array([[238.958116, -3.908239, 40.7241346], [144.96, 0, 0]])
header = '[@@@ocamlformat "disable"]\n(* Generated with ocaml/gen/pluto/fit.py from heliocentric DE440 vectors. *)\n'


def design(dates):
    t = (dates - 2451545) / 36525
    angles = np.deg2rad(
        np.array([34.35 + 3034.9057 * t, 50.08 + 1222.1138 * t, 238.96 + 144.96 * t]).T
        @ terms[:, :3].T
    )
    return np.column_stack(
        [
            np.ones(len(t)),
            t,
            np.stack([np.sin(angles), np.cos(angles)], axis=-1).reshape(len(t), -1),
        ]
    )


def residual(dates):
    x, y, z = (kernel[0, 9].compute(dates) - kernel[0, 10].compute(dates)) / 149597870.7
    eps = np.deg2rad(84381.448 / 3600)
    y, z = np.cos(eps) * y + np.sin(eps) * z, -np.sin(eps) * y + np.cos(eps) * z
    true = np.column_stack(
        [
            np.rad2deg(np.arctan2(y, x)),
            np.rad2deg(np.arctan2(z, np.hypot(x, y))),
            np.sqrt(x * x + y * y + z * z),
        ]
    )
    coef = terms[:, 3:].reshape(-1, 3, 2).transpose(0, 2, 1).reshape(-1, 3) / scales
    r = true - design(dates) @ np.vstack([base, coef])
    r[:, 0] = (r[:, 0] + 180) % 360 - 180
    return r


# Fit only the origin, longitude rate and the four largest Pluto-only
# harmonics. Use the same grid for every coordinate. No event epochs enter.
dates = np.linspace(2409542.0, 2488069.0, 4096)
h, y = design(dates), residual(dates)
fit = np.zeros((h.shape[1], 3))
for axis in range(3):
    cols = [0] + ([1] if axis == 0 else []) + list(range(2, 10))
    fit[cols, axis] = np.linalg.lstsq(h[:, cols], y[:, axis], rcond=None)[0]
base += fit[:2]
base[0, :2] = np.round(base[0, :2], 6)
base[0, 2], base[1, 0] = np.round([base[0, 2], base[1, 0]], 7)
terms[:, 3:] += (
    np.rint(fit[2:] * scales)
    .astype(int)
    .reshape(-1, 2, 3)
    .transpose(0, 2, 1)
    .reshape(-1, 6)
)
dest = args.output
dest.mkdir(parents=True, exist_ok=True)
table = "".join("  (" + ", ".join(f"{v}." for v in row) + ");\n" for row in terms)
(dest / "pluto_terms.ml").write_text(header + "let pluto = [|\n" + table + "|]\n")
# Keep the four constants as literals in the hot loop's result, avoiding JS
# bindings for constants that Melange would export from the table module.
begin, end = "  (* Generated secular elements. *)", "  (* End secular elements. *)"
source = (LIB / "pluto_model.ml").read_text()
before, rest = source.split(begin)
_, after = rest.split(end)
fields = (
    f"  {{\n    lon = ({base[0, 0]} +. ({base[1, 0]} *. t) +. (!lon /. 1e6)) *. radians;\n"
    f"    lat = ({base[0, 1]} +. (!lat /. 1e6)) *. radians;\n"
    f"    r = {base[0, 2]} +. (!r /. 1e7);\n  }}"
)
(dest / "pluto_model.ml").write_text(
    before + begin + "\n" + fields + "\n" + end + after
)
for mid, half, degree, region in [
    (2393110, 16436, 40, "history"),
    (2507245, 19176, 48, "future"),
]:
    x = np.sort(cheb.chebpts1(192))
    y = residual(mid + half * x) / [0.005 / 3600, 0.005 / 3600, 1e-6]
    coeff = np.rint(cheb.chebfit(x, y, degree)).astype(int)
    source = header
    for name, col in zip(["longitude", "latitude", "radius"], coeff.T):
        source += (
            f"let {name} = [|"
            + ";".join(f"{v}." for v in np.trim_zeros(col, trim="b"))
            + "|]\n"
        )
    (dest / f"pluto_{region}.ml").write_text(source)
