"""Certify captured quadrants with exact rationals, independently of MPFR."""

import json
import math
import os
import re
import subprocess
from fractions import Fraction

from coefficients import ROOT, run

MODULE = (
    ROOT
    / "_build/default/ocaml/test/harmonic_accuracy/generated/ocaml/test/harmonic_accuracy/phase_grid.js"
)


def grid():
    node = os.environ.get("NODE", "node")
    script = f"import {{table}} from {json.dumps(MODULE.as_uri())}; console.log(JSON.stringify(Array.from(table())))"
    captured = json.loads(
        subprocess.check_output([node, "--input-type=module", "-e", script])
    )
    assert len(captured) == 1024
    for i, value in enumerate(captured):
        j = i % 512
        assert value == (1 if i < 512 else -1) * captured[min(j, 512 - j)]
    return captured[:257]


def generate():
    yield "import Celestine.GridCertificate\nopen Celestine.GridCertificate"
    q = ROOT / "ocaml/test/harmonic_accuracy/quadrant.ml"
    oracle = [float(s) for s in re.findall(r"(?m)^\s*([0-9.e+-]+);", q.read_text())]
    step = float.fromhex("0x1.921fb54442d18p-8")
    tables = [
        ("oracle", oracle, 58),
        ("libm", [math.sin(i * step) for i in range(257)], 200),
        ("melange", grid(), 200),
    ]
    for name, rows, bound in tables:
        assert len(rows) == 257
        fields = ";".join(f"{v.numerator}/{v.denominator}" for v in map(Fraction, rows))
        print(name, len(rows), "ordinates", flush=True)
        yield f'def {name} := "{fields}"'
        yield f"theorem {name}_check : quadrant {name} ({bound}/10^18) = true := by native_decide"
        yield f"example := quadrant_bound {name}_check"


if __name__ == "__main__":
    run(generate(), "HostGrid.lean")
