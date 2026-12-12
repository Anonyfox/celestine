"""Generate kernel-checked clock domains from single-epoch J2000 test states.

No fitted orbit, physical observation after the epoch, or runtime import.
The inputs are exact dyadics, including the relative coordinate subtraction.
"""

import re
import shutil
import subprocess
from collections import Counter
from fractions import Fraction
from pathlib import Path

HERE = Path(__file__).resolve().parent
SEEDS = HERE.parent / "ocaml/bench/propagation/seeds.ml"


def vector(values):
    return "![" + ",".join(map(str, values)) + "]"


def tier(mu, p, v):
    # Propose a branch. Principles.State.eligible proves its criterion.
    r2 = sum(x * x for x in p)
    v2 = sum(x * x for x in v)
    h2 = r2 * v2 - sum(x * y for x, y in zip(p, v, strict=True)) ** 2
    for degree, denominator in ((2, 16), (3, 4), (4, 2)):
        e = Fraction(1, denominator)
        if ((1 - e * e) * mu**2 + v2 * h2) ** 2 * r2 <= (2 * mu * h2) ** 2:
            return degree, e
    raise ValueError("outside the three fixed iteration domains")


def inputs():
    data = SEEDS.read_text()

    def read(field):
        raw = re.search(r"let " + field + r" = \[\|([^|]+)", data)[1]
        return [Fraction(float(x)) for x in raw.split(";")]

    mass = read("gm")
    states = read("state")
    assert len(mass) == 27 and len(states) == 6 * len(mass)
    return mass, states


def declarations():
    mass, states = inputs()
    groups = Counter()
    yield """import Principles
open Principles
namespace Epoch
noncomputable section
set_option maxHeartbeats 600000
set_option maxRecDepth 8192"""
    for i in range(1, len(mass)):
        p = [states[6 * i + j] - states[j] for j in range(3)]
        v = [states[6 * i + j] - states[j] for j in range(3, 6)]
        mu = mass[i] + mass[0]
        iterations, limit = tier(mu, p, v)
        groups[iterations] += 1
        fast, newton = {
            2: ("fast_small", "three_steps"),
            3: ("fast_low", "four_steps"),
            4: ("fast_medium", "five_steps"),
        }[iterations]
        yield f"""def body{i} : Seed := ⟨{vector(p)}, {vector(v)}, {mu}⟩
theorem test{i} : check body{i} ({limit}) = true := by decide +kernel
def orbit{i} := (check_sound _ _ test{i}).1.shape
theorem limit{i} : orbit{i}.e ≤ ({limit} : ℝ) := by
  have h := (check_sound _ _ test{i}).2
  push_cast at h
  exact h
example (m : ℝ) := orbit{i}.{fast} m limit{i}
example (m : ℝ) := orbit{i}.{newton} m limit{i}"""
    yield "end\nend Epoch"
    print("Fixed Kepler refinements at J2000", dict(sorted(groups.items())), flush=True)


if __name__ == "__main__":
    lake = shutil.which("lake") or Path.home() / ".elan/bin/lake"
    subprocess.run([lake, "build", "Principles"], cwd=HERE, check=True)
    target = HERE / ".lake/Epoch.lean"
    target.write_text("\n".join(declarations()) + "\n")
    subprocess.run([lake, "env", "lean", target], cwd=HERE, check=True)
