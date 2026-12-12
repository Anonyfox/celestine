"""Check the first-principles inventory against both APIs and the Lean environment.

This checks the names, the body partition, and the kind of each declaration.
The statements in the linked Lean files define the mathematical guarantees.
It does not establish a refinement relation for OCaml or JS.
"""
from collections import Counter
import json
from pathlib import Path
import re
import subprocess

HERE = Path(__file__).resolve().parent
OCAML = HERE.parent / "ocaml"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def compare(label, mapped, public):
    extra = sorted(set(mapped) - set(public))
    missing = sorted(set(public) - set(mapped))
    require(not (extra or missing), f"{label} missing {missing}, stale {extra}")


def native():
    root = (OCAML / "lib/ephemeris.mli").read_text()
    bodies = re.findall(r"\x60(\w+)", root.split("type body =", 1)[1].split("val ", 1)[0])
    modules = re.findall(r"^module (\w+)\s*=\s*(\w+)", root, re.M)
    require(modules == [("Frames", "Frames"), ("Lunar_orbit", "Lunar_orbit")],
            "Recheck the native submodules")
    symbols = re.findall(r"^val (\w+)", root, re.M)
    for name, _ in modules:
        interface = OCAML / f"lib/{name.lower()}.mli"
        if interface.exists():
            members = re.findall(r"^val (\w+)", interface.read_text(), re.M)
        else:
            members = re.findall(r"^let (?:rec )?(\w+)", interface.with_suffix(".ml").read_text(), re.M)
        require(members, f"Empty module {name}")
        symbols.extend(f"{name}.{item}" for item in members)
    return symbols, bodies


def javascript():
    ts = (OCAML / "js/ephemeris.d.ts").read_text()
    symbols = []
    for line in ts.splitlines():
        if not line.startswith("export "):
            continue
        if line.startswith(("export type ", "export interface ")):
            continue
        fn = re.match(r"export declare function (\w+)\(", line)
        if fn:
            symbols.append(fn[1])
        elif line.startswith("export declare const "):
            symbols.extend(re.findall(r"(?:const |,\s*)(\w+)\s*:", line))
        elif line.startswith("export {"):
            for name in line.split("{")[1].split("}")[0].split(","):
                symbols.append(name.split(" as ")[-1].strip())
        else:
            raise ValueError(f"Unrecognized JS export {line}")
    epoch = ts.split("function atTT(", 1)[1].split("};", 1)[0]
    symbols.extend(f"atTT.{name}" for name in re.findall(r"^  (\w+)\(", epoch, re.M))
    pairs = re.findall(r"readonly (\w+): '(\w+)';", ts)
    require(pairs and all(a == b for a, b in pairs), "Non-identity CelestialBody declaration")
    points = re.findall(r"'(\w+)'", ts.split("type PhysicalBody =", 1)[1].split(";", 1)[0])
    return symbols, [a for a, _ in pairs], points


def inventory():
    table = (HERE / "Ephemeris.md").read_text().split("## Public calculations")[1].split("## Proof chain")[0]
    rows = [line.strip("|").split("|") for line in table.splitlines() if line.startswith("| ")][1:]
    require(rows, "Missing coverage table")
    native_names, js_names, equations, proofs = [], [], set(), set()
    for name, ml, js, formulas, theorems in rows:
        require(formulas.strip() and theorems.strip(), f"Incomplete row {name}")
        for column, names in [(ml, native_names), (js, js_names)]:
            if column.strip() != "-":
                names.extend(column.split())
        equations.update(formulas.split())
        proofs.update(theorems.split())
    for names in (native_names, js_names):
        require(all(n == 1 for n in Counter(names).values()), f"Duplicate entry {names}")
    return len(rows), native_names, js_names, sorted(equations), sorted(proofs)


def audit(formulas, proofs, tags, points):
    # The body lists are generated from the declarations. Lean verifies the
    # actual tags, physical/nonphysical partition and ordering of the defaults.
    require(all(re.fullmatch(r"\w+(?:\.\w+)*", n) for n in formulas + proofs + tags),
            "Bad Lean name")
    def quoted(names):
        return ", ".join("`Principles." + n for n in names)

    default = tags[:10] + ["NorthNode", "SouthNode", "Lilith"] + tags[10:15]
    spec = f"""import Principles
open Principles
example : (Body.defaults.map Body.tag) = {json.dumps(default)} := by decide +kernel
example : ((Body.all.filter Sum.isRight).map Body.tag).length = {len(points)} ∧
    ((Body.all.filter Sum.isRight).map Body.tag).all ({json.dumps(points)} : List String).contains :=
  by decide +kernel
example : (Body.all.map Body.tag).length = {len(tags)} ∧
    (Body.all.map Body.tag).all ({json.dumps(tags)} : List String).contains := by decide +kernel
open Lean in
run_cmd do
  let env ← getEnv
  for n in #[{quoted(formulas)}] do
    match env.find? n with
    | some (.defnInfo _) => pure ()
    | _ => throwError "Expected definition {{n}}"
  for n in #[{quoted(proofs)}] do
    match env.find? n with
    | some (.thmInfo _) => pure ()
    | _ => throwError "Expected theorem {{n}}"
"""
    subprocess.run(["lake", "env", "lean", "-DwarningAsError=true", "--stdin"],
                   input=spec, text=True, cwd=HERE, check=True)


def main():
    ml, bodies = native()
    js, tags, points = javascript()
    count, native_names, js_names, formulas, proofs = inventory()
    compare("OCaml", native_names, ml)
    compare("JS", js_names, js)
    require(tags == bodies, "Native and JS catalogue order differs")
    subprocess.run(["lake", "build", "Principles"], cwd=HERE, check=True)
    subprocess.run(["lake", "env", "lean", "AuditPrinciples.lean"], cwd=HERE, check=True)
    audit(formulas, proofs, tags, points)
    print(f"{count} rows, {len(ml)} OCaml names, {len(js)} JS names including epoch methods, "
          f"{len(tags)} bodies, {len(formulas)} definitions, {len(proofs)} theorem references")


if __name__ == "__main__":
    main()
