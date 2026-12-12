import Celestine.Certificate

/-! Run the integer side of certified_join on decoded coefficient rows.
    Each input row is one scalar join, as two width/coefficient lists. -/
open Celestine.Analytic

def parse (row : String) : IO (Int × List Int) := do
  let ns ← (row.splitOn " ").mapM fun token =>
    match token.toInt? with
    | some n => pure n
    | none => throw <| IO.userError s!"bad integer {token}"
  match ns with
  | w::a::cs =>
    if w ≤ 0 then throw <| IO.userError "nonpositive patch width"
    return (w,a::cs)
  | _ => throw <| IO.userError "missing patch"

def main : IO Unit := do
  let input ← IO.getStdin
  let mut count := 0
  repeat
    let row ← input.getLine
    if row.isEmpty then break
    let [l,r] := row.trim.splitOn "|" |
      throw <| IO.userError "expected two patches"
    let (m,p) ← parse l
    let (n,q) ← parse r
    let a := endpoint 1 p
    let b := endpoint (-1) q
    if a.value != b.value || a.slope*n != b.slope*m then
      throw <| IO.userError s!"mismatch at row {count+1}"
    match q with
    | c::d::tail =>
      if recover m n a tail != (c,d) then throw <| IO.userError "restoration failed"
    | _ => throw <| IO.userError "degree below one"
    count := count+1
  if count == 0 then throw <| IO.userError "no joins supplied"
  IO.println s!"{count} scalar joins checked"
