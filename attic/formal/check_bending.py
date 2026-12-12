# /// script
# requires-python = ">=3.11"
# dependencies = ["gmpy2==2.2.2"]
# ///
"""uv run formal/check_bending.py after building Melange.

Use the original, unrationalized law and differentiate by symmetric
difference in MPFR. Each result must round identically at two precisions
and step sizes. Distances are AU and time is measured in TT days.
"""
import json
from pathlib import Path
import subprocess

import gmpy2 as mp

ROOT = Path(__file__).resolve().parents[1]
MODULE = "./_build/default/ocaml/js/generated/node_modules/celestine/barycentric.js"


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def oracle(case, bits):
    with mp.context(precision=bits):
        r, e, dr, de = [list(map(mp.mpfr, row)) for row in case]

        def position(t):
            ray = [x + t * v for x, v in zip(r, dr)]
            earth = [x + t * v for x, v in zip(e, de)]
            q = [x + y for x, y in zip(ray, earth)]
            em = mp.sqrt(dot(earth, earth))
            qe = mp.sqrt(dot(q, q)) * em
            divisor = max(qe + dot(q, earth), qe * 1e-6 / em**2)
            k = 1.97412574336e-8 / (em * divisor)
            return [x + k * (dot(ray, ray) * y - dot(earth, ray) * x)
                    for x, y in zip(ray, earth)]

        h = mp.mpfr(2) ** -(bits // 4)
        rate = [(a - b) / (2 * h) for a, b in zip(position(h), position(-h))]
        return list(map(float, position(0) + rate))


cases = [
    [[x, y, 0.0001], [1, 0, 0], [0.003, -0.009, 0.0007], [0.0002, 0.017, -0.0001]]
    for x in [-6, -10, 4]
    for y in [0, -0.004, 0.006, -0.01, 0.03, 1, 5]
]
program = """
import { deflect } from '%s';
const vector = ([x, y, z]) => ({x, y, z});
const run = ([r,e,dr,de]) => deflect(vector(r), vector(e), [vector(dr), vector(de)])
  .flatMap(({x,y,z}) => [x,y,z]);
console.log(JSON.stringify(%s.map(run)));
""" % (MODULE, json.dumps(cases))
results = json.loads(subprocess.check_output(
    ["node", "--input-type=module", "-e", program], cwd=ROOT))
worst = [0.0, 0.0]
for case, result in zip(cases, results, strict=True):
    expected = oracle(case, 256)
    assert expected == oracle(case, 384)
    for i, (a, b) in enumerate(zip(result, expected, strict=True)):
        assert abs(a - b) < 2e-15, (case, i, a, b)
        worst[i // 3] = max(worst[i // 3], abs(a - b))
print(len(cases), "rays, max abs AU and AU/day", *worst)
