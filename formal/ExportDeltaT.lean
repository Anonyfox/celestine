import Celestine.DeltaT

/-- Offline audit input. All values are exact decimal-model rationals, not
    values read from the compiled OCaml or JS. -/
def main : IO Unit := do
  for p in Celestine.DeltaT.pieces do
    let fields := [p.lo,p.hi,p.origin,p.scale,p.tilt,p.pivot] ++ p.coeff
    IO.println (String.intercalate " " (fields.map fun r => s!"{r.num}/{r.den}"))
