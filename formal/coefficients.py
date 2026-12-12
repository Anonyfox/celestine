"""Generate and run finite Lean obligations directly from the rewrite tree.

Uses the OCaml parser for floating tokens, never the built ephemeris for
expected coefficients. Generated statements go under .lake, outside source.
"""

import json
import os
import re
import shutil
import struct
import subprocess
from collections import Counter
from fractions import Fraction
from itertools import pairwise
from math import ceil, comb
from pathlib import Path

from joins import ROOT, segments

LIB = ROOT / "ocaml/lib"
HERE = ROOT / "formal"
RADIX = {
    "barycentric_frequencies": 24,
    "barycentric_earth_series": 44,
    "giant_state_data": 32,
    "jupiter_series": 32,
    "mars_series": 44,
    "moon_series": 38,
    "neptune_series": 48,
    "neptune_state_data": 32,
    "saturn_series": 44,
    "uranus_series": 48,
    "venus_series": 44,
}
RAW = re.compile(r"\{(\w+)\|(.*?)\|\1\}", re.DOTALL)


def sources():
    files = sorted(path.name for path in LIB.glob("*.ml"))
    out = subprocess.check_output(["ocamldep", "-modules", *files], cwd=LIB, text=True)
    edges = {}
    for line in out.splitlines():
        name, modules = line.split(":")
        edges[name] = {
            m.lower() + ".ml" for m in modules.split() if m.lower() + ".ml" in files
        }
    needed = set()
    todo = ["ephemeris.ml"]
    while todo:
        path = todo.pop()
        if path not in needed:
            needed.add(path)
            todo.extend(edges[path])
    return sorted(needed)


def word(x):
    return int.from_bytes(struct.pack(">d", abs(x)), "big")


def syntax(files):
    result = subprocess.run(
        ["ocamlc", "-stop-after", "parsing", "-dparsetree", *files],
        cwd=LIB,
        capture_output=True,
        check=True,
        text=True,
    )
    return result.stderr


def arithmetic_sites(tree):
    # A syntax inventory, not evidence that an operation was executed or
    # proved. Scope is the module dependency closure, including unused code.
    groups = {
        "arithmetic": ["+.", "-.", "*.", "/."],
        "host": [
            "sin",
            "cos",
            "asin",
            "acos",
            "atan",
            "atan2",
            "sqrt",
            "Float.hypot",
            "tan",
            "log",
            "exp",
        ],
        "other": [
            "abs_float",
            "Float.abs",
            "ceil",
            "floor",
            "Float.round",
            "mod_float",
            "Float.rem",
            "~-.",
            "float",
            "float_of_int",
            "int_of_float",
        ],
    }
    names = {op: group for group, ops in groups.items() for op in ops}
    counts = Counter()
    sites = ["file\tline\tcolumn\tkind\tidentifier"]
    for op, file, line, col in re.findall(
        r'Pexp_ident "([^"]+)" \(([^\[]+)\[(\d+),\d+\+(\d+)\]', tree
    ):
        if op in names:
            counts[names[op]] += 1
            sites.append("\t".join((file, line, col, names[op], op)))
    assert counts["arithmetic"] and counts["host"]
    (HERE / ".lake/Arithmetic.tsv").write_text("\n".join(sites) + "\n")
    print("Syntactic references", dict(counts), flush=True)


def literals(files):
    tree = syntax(files)
    arithmetic_sites(tree)
    rows = []
    for literal in re.findall(r"PConst_float \(([^,]+),None\)", tree):
        s = literal.lstrip("+-").replace("_", "")
        if s.startswith("0x"):
            h, p = s.split("p")
            a, _, b = h.partition(".")
            exact = int(a + b, 16) * Fraction(2) ** (int(p) - 4 * len(b))
            value = float.fromhex(s)
        else:
            exact, value = Fraction(s), float(s)
        rows.append(f"{exact.numerator} {exact.denominator} {word(value)}")
    assert tree.count("PConst_float") == len(rows) and rows
    ints = [
        int(x.replace("_", ""), 0)
        for x in re.findall(r"PConst_int \(([^,]+),None\)", tree)
    ]
    assert tree.count("PConst_int") == len(ints)
    return rows, ints


def direct(capture):
    for key in list(capture):
        if not key.startswith("direct_"):
            continue
        tree = syntax([key.removeprefix("direct_") + ".ml"])
        values = [
            Fraction(x) for x in re.findall(r"PConst_float \(([^,]+),None\)", tree)
        ]
        assert list(map(float, values)) == capture[key], key
        fields = ";".join(f"{x.numerator}/{x.denominator}" for x in values)
        yield compare(key, f'decimalWords "{fields}"', capture)


def unpack(data, base):
    # Independent high-to-low reconstruction of each variable-length word.
    pending = []
    for c in data:
        d = ord(c) - 35 - (c > "\\")
        if d < base:
            pending.append(d + 90 - base)
        else:
            z = d - base
            for v in reversed(pending):
                z = base * z + v
            pending.clear()
            yield (z >> 1) ^ -(z & 1)
    assert not pending


def array(values):
    return "#[" + ",".join(map(str, values)) + "]"


def model(name, source, continuous):
    def field(key):
        return re.search(r"\b" + key + r" = ([^;]+);", source)[1]

    def integers(key):
        return list(map(int, re.search(key + r" = \[\|([^|]+)", source)[1].split(";")))

    grain = Fraction(field("grain"))
    counts = [degree + 1 for degree in integers("degrees")]
    count = int(field("count"))
    ks = field("rice")
    data = RAW.search(source)[2]
    rows = list(segments(source))
    assert len(rows) == count
    text = ";".join(
        str(w / grain) + ":" + ",".join(" ".join(map(str, cs)) for cs in xyz)
        for _, w, xyz, *_ in rows
    )
    flag = str(continuous).lower()
    return f'''def {name} : Model := ⟨{array(integers("directory"))},{array(counts)},{count},{ks},{json.dumps(data)}⟩
theorem {name}_bytes : verify {name} "{text}" {flag} = true := by native_decide'''


def units(source):
    values = [
        Fraction(re.search(r"\b" + k + r" = ([^;]+);", source)[1])
        for k in ("quantum", "scale", "grain", "start")
    ]
    return "⟨" + ",".join(map(str, values)) + "⟩"


def compare(key, expression, capture):
    rows = list(map(Fraction, capture.pop(key)))
    words = " ".join(f"{v.numerator}/{v.denominator}" for v in rows)
    return f'theorem {key}_output : agrees ({expression}) "{words}" = true := by native_decide'


def excursion(patches, days):
    # Taylor coefficients of T_n about each endpoint. The absolute sum
    # bounds the whole interval. Lean uses recentered Clenshaw instead.
    radius = Fraction(4 * len(patches) * days, 293661)

    def term(n, k):
        if k == 0:
            return 1
        return n * 2**k * comb(n + k, 2 * k) // (n + k)

    def shift(cs, k, x):
        return sum(cs[n] * x ** (n + k) * term(n, k) for n in range(k, len(cs)))

    worst = rate = 0
    for p, q in pairwise(patches):
        for a, b in zip(p, q, strict=True):
            terms = [
                abs(shift(a, k, 1) - shift(b, k, -1)) * radius**k
                for k in range(max(len(a), len(b)))
            ]
            worst = max(worst, sum(terms))
            rate = max(
                rate,
                (
                    sum(k * v for k, v in enumerate(terms))
                    + Fraction(35, 32) * sum(terms)
                )
                / days,
            )
    return ceil(worst * 10**9), ceil(rate * 10**9)


def joins(name, expression, scalars, scale):
    # Independent endpoint derivative identities. Read the scaled JS rows
    # rather than duplicating Lean's integer recurrence or its predictors.
    data = iter(scalars)

    def row():
        return [next(data) for _ in range(next(data))]

    if scale == 2e-14:
        for _ in range(next(data)):
            row()
            row()
        assert next(data) > 0 and next(data) == 0
    else:
        row()
    patches = []
    for _ in range(next(data)):
        if scale == 2e-14:
            assert next(data) == 1
        coefficients = row()
        raw = [round(x / scale) for x in coefficients]
        assert [x * scale for x in raw] == coefficients
        patches.append([raw[k::3] for k in range(3)])

    def endpoint(cs, x, d):
        def factor(n):
            square = n * n
            return (
                1,
                square,
                square * (square - 1) // 3,
                square * (square - 1) * (square - 4) // 15,
            )[d]

        return sum(v * factor(i) * x ** (i + d) for i, v in enumerate(cs))

    stats = []
    for d in range(4):
        gaps = [
            abs(endpoint(b, -1, d) - endpoint(a, 1, d))
            for p, q in pairwise(patches)
            for a, b in zip(p, q, strict=True)
        ]
        stats.append((sum(x != 0 for x in gaps), max(gaps)))
    n = 3 * (len(patches) - 1)
    days = Fraction(1, 2 if scale == 2e-14 else 120)
    limit, rate = excursion(patches, days)
    print(
        name,
        n,
        stats,
        f"{scale * limit * 149.5978707:.7f} m, {scale * rate * 149.5978707:.7f} m/day",
        flush=True,
    )
    yield f"theorem {name}_rate : ({expression}).map (fun ps => Overlap.checkRates ps ({days}) ({rate}/10^9)) = some true := by native_decide"
    yield f"theorem {name}_displacement : ({expression}).map (fun ps => Overlap.verify ps ({days}) ({limit}/10^9)) = some true := by native_decide"
    yield f"theorem {name}_jets : ({expression}).bind Jets.stats = some ({n},{stats}) := by native_decide"


def tables(capture):
    trig = array(map(Fraction, capture.pop("trig")))
    yield f"def trig : Values := {trig}"
    yield "def frequencies := complete dictionary barycentric_frequencies_0"
    yield compare("frequencies", "frequencies", capture)
    for name in ("uranus", "neptune", "jupiter"):
        yield compare(
            name,
            f"complete (polar {str(name == 'jupiter').lower()}) {name}_series_0",
            capture,
        )
    yield compare("moon", "complete (lunar trig) moon_series_0", capture)
    for i, name in enumerate(("jupiter", "saturn", "neptune")):
        source = f"giant_state_data_{i}" if i < 2 else "neptune_state_data_0"
        yield f"def {name}_patches := complete (state {str(i == 2).lower()}) {source}"
        yield from joins(
            name + "_state",
            f"{name}_patches.map Prod.snd",
            capture[name + "_state"],
            1e-8 if i == 2 else 1e-9,
        )
        yield compare(name + "_state", f"{name}_patches.map Prod.fst", capture)
        yield f"theorem {name}_smooth : {name}_patches.map (fun p => allJoins p.2.toList) = some true := by native_decide"
    for name in ("barycentric_earth", "mars", "saturn", "venus"):
        source = (
            "pure #[]"
            if name in ("barycentric_earth", "saturn")
            else "barycentric_earth_table.map Bary.full"
        )
        yield f"def {name}_table : Option Bary := do complete (bary (← frequencies) (← {source})) {name}_series_0"
        yield from joins(name, f"{name}_table.map Bary.base", capture[name], 2e-14)
        yield compare(name, f"{name}_table.map Bary.result", capture)
    assert not capture


def generate():
    files = sources()
    rows, ints = literals(files)
    print(
        f"{len(files)} source modules, {len(rows)} floating, {len(ints)} integer literals",
        flush=True,
    )
    capture = json.loads(
        subprocess.check_output([os.environ.get("NODE", "node"), HERE / "decoded.mjs"])
    )
    print(
        sum(map(len, capture.values())) - len(capture["trig"]),
        "Melange scalars and dimensions",
        flush=True,
    )
    yield """import Celestine.OverlapRate
import Celestine.Limits
import Celestine.StateTables
import Celestine.LunarTable
namespace Celestine.Deployed
open Packed Spectra"""
    print(
        sum(len(v) for k, v in capture.items() if k.startswith("direct_")),
        "direct table scalars",
        flush=True,
    )
    yield from direct(capture)
    yield f"theorem small_ints : ({array(ints)} : Array Int).all (fun n => decide (n.natAbs < 2^30)) = true := by native_decide"
    for i in range(0, len(rows), 512):
        group = rows[i : i + 512]
        yield f'theorem words_{i} : literalsOK "{";".join(group)}" {len(group)} = true := by native_decide'
    streams = terms = patches = 0
    seen = set()
    for path in files:
        name = Path(path).stem
        text = (LIB / path).read_text()
        payloads = RAW.findall(text)
        if not payloads:
            continue
        if name in ("small_body_series", "small_body_extensions"):
            bodies = re.findall(r"let (\w+) = \{(.*?\|packed\})", text, re.DOTALL)
            assert len(bodies) == len(payloads)
            for body, source in bodies:
                yield model(body, source, name == "small_body_extensions")
                yield compare(body, f"smallWords {body} {units(source)}", capture)
                if body == "chiron":
                    assert [
                        Fraction(re.search(r"\b" + k + r" = ([^;]+);", source)[1])
                        for k in ("start", "grain", "quantum")
                    ] == [Fraction("2378496.5"), 100, Fraction("8e-6")]
                    yield """theorem chiron_boundary : Limits.boundary chiron =
  some (731,97,135,16303::Analytic.before,30870::Analytic.after) := by native_decide
example := Limits.decoded_jump chiron chiron_boundary"""
                patches += len(list(segments(source)))
            continue
        base = RADIX[name]
        seen.add(name)
        for i, (_, data) in enumerate(payloads):
            ns = list(unpack(data, base))
            expected = " ".join(map(str, ns))
            yield f"def {name}_{i} := wide {base} {json.dumps(data)}"
            yield f'theorem {name}_{i}_bytes : {name}_{i}.map numbers = some "{expected}" := by native_decide'
            streams += 1
            terms += len(ns)
    assert seen == set(RADIX)
    print(
        f"{streams} radix streams, {terms} signed entries, {patches} Chebyshev patches",
        flush=True,
    )
    yield from tables(capture)
    yield "end Celestine.Deployed"


def run(lines, filename):
    lake = shutil.which("lake") or Path.home() / ".elan/bin/lake"
    target = HERE / ".lake" / filename
    target.write_text("\n".join(lines) + "\n")
    subprocess.run([lake, "env", "lean", target], cwd=HERE, check=True)


if __name__ == "__main__":
    run(generate(), "Deployed.lean")
