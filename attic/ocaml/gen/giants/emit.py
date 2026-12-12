import numpy as np, sys, math
from pathlib import Path

C = Path(".cache/giant-passes")
sys.path.insert(0, "ocaml/gen")
from packed import encode


def generate(id, name):
    d = np.load(C / f"model-{id}.npz")
    p = d["p"]
    n, degree, _ = p.shape
    # Quantize the states, preserving exact C1 patch joins in integer arithmetic.
    q = 1e-9
    v = np.rint(p / q).astype(np.int64)
    k = np.arange(degree)
    sign = np.where(k % 2, -1, 1)
    for left, right in zip(v, v[1:]):
        for a, b in zip(left.T, right.T):
            diff = int(k**2 @ a + (sign * k**2) @ b)
            while diff:
                j = min(degree - 1, math.isqrt(abs(diff)))
                delta = 1 if diff > 0 else -1
                b[j] -= delta * sign[j]
                diff -= delta * j * j
            b[0] += sum(a) - sign @ b
            assert k**2 @ a == -(sign * k**2) @ b and sum(a) == sign @ b
    w = d["w"]
    cs = d["c"].reshape(-1, 2, 3).transpose(0, 2, 1).reshape(-1, 6)
    vals = [n, degree, len(w)]
    for wi, row in zip(w, cs):
        vals.extend([round(wi * 1e8), *map(int, np.rint(row * 1e11))])
    # OrbitKernel.join: the first two modes of each later segment are
    # determined by the two integer endpoint constraints on every axis.
    assert degree == 19 and np.max(np.abs(v)) < 2**35
    vals.extend(map(int, v[0].flat))
    vals.extend(map(int, v[1:, 2:].flat))
    return f"let {name} = {{packed|" + encode(vals) + "|packed}\n"


Path("ocaml/lib/giant_state_data.ml").write_text(
    "(* Geometric states generated from DE440 and Horizons planet centres. *)\n"
    + generate(599, "jupiter")
    + generate(699, "saturn")
)
