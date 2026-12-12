"""Generate finite Lean proofs for the five refits from their packed bytes."""

from itertools import pairwise

from coefficients import HERE, model, run, units
from joins import segments


def early(cs, x, width, q, scale):
    a = b = da = db = 0.0
    for c in reversed(cs[1:]):
        da, db = 2 * (a + x * da) - db, da
        a, b = 2 * x * a - b + c * q, a
    return (x * a - b + cs[0] * q) / scale, (a + x * da - db) * (
        2 / float(width)
    ) / scale


def summary(rows):
    gaps = []
    for left, right in pairwise(rows):
        for j in range(3):
            values = [
                early(p[2][j], x, p[1], float(p[3]), float(p[4]) if j < 2 else 1)
                for p, x in ((left, 1), (right, -1))
            ]
            gaps.append(tuple(a != b for a, b in zip(*values, strict=True)))
    return (len(gaps), *map(sum, zip(*gaps)))


def generate():
    yield "import Celestine.FitMachine\nopen Celestine.Packed Celestine.FitMachine\nnamespace Candidate"
    for name in ("chiron", "ceres", "pallas", "juno", "vesta"):
        source = (HERE / ".lake/candidate" / f"{name}.txt").read_text()
        yield model(name, source, True)
        stats = summary(list(segments(source)))
        print(name, stats, flush=True)
        yield f"theorem {name}_endpoints : check {name} {units(source)} = some {stats} := by native_decide"
    yield "end Candidate"


if __name__ == "__main__":
    run(generate(), "Candidate.lean")
