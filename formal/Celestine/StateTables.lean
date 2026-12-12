import Celestine.Spectra
import Celestine.FitMachine

/-! Reconstruction in the same arithmetic order as Giant_model and
    Chebyshev.decode. The integer join checks precede AU scaling. -/
namespace Celestine.Spectra
open Machine Packed Analytic

def recoverModes (prev row : Array ℤ) (axis : Nat) : Read (Array ℤ) := do
  let mut value := 0
  let mut slope := 0
  for k in [:row.size/3] do
    let a ← fetch prev (3*k+axis)
    let raw ← fetch row (3*k+axis)
    let b := if k%2 == 0 then raw else -raw
    value ← checked (value + (← checked (a-b)))
    let part ← checked ((k*k:ℕ)*(← checked (a+b)))
    slope ← checked (slope+part)
  return (row.set! (axis+3) slope).set! axis (← checked (value+slope))

def axes (row : Array ℤ) : Read Patch := do
  let xyz ← entries 3 fun j => do
    let column ← entries (row.size/3) fun i => fetch row (3*i+j)
    return column.toList
  return ⟨1,xyz⟩

/-- Jupiter and Saturn store the first patch in full, then only modes
    2 and above. Neptune stores every mode but no wave header. -/
def state (neptune : Bool) : Read (Values × Array Patch) := do
  let n ← if neptune then pure 8 else count
  let modes ← if neptune then pure 19 else count
  let terms ← if neptune then pure 0 else count
  guard (modes ≥ 2 && n > 0)
  let mut out : Values := #[(7*terms:ℕ)]
  for i in [:7*terms] do
    let x ← next
    out := out.push (← if i%7 == 0 then op .div x 100000000 else pure (x:ℚ))
  let q ← literal (if neptune then 1/10^8 else 1/10^9)
  let mut prev := #[]
  let mut rows := #[]
  out := out.push n
  for i in [:n] do
    let restore := !neptune && i > 0
    let mut row ← entries (3*modes) fun k => if restore && k < 6 then pure 0 else next
    if restore then
      for j in [:3] do row ← recoverModes prev row j
    rows := rows.push (← axes row)
    prev := row
    out := out.push row.size
    for v in row do out := out.push (← op .mul v q)
  return (out,rows)

def smallWords (model : Model) (units : FitMachine.Units) : Option Values := do
  let rows ← decode model
  let epoch ← round64 units.start
  let grain ← round64 units.grain
  let q ← round64 units.quantum
  let scale ← round64 units.scale
  let mut out := #[epoch,grain,q,scale]
  let mut date := epoch
  for i in [:rows.size] do
    if i%8 == 0 then
      let offset ← execute .mul (← model.offsets[2*(i/8)]?) grain
      date ← execute .add epoch offset
    let p ← rows[i]?
    let width ← execute .mul p.width grain
    out := (out.push date).push width
    for cs in p.axes do
      out := out.push cs.length
      for k in cs do out := out.push (← execute .mul k q)
    date ← execute .add date width
  return out

end Celestine.Spectra
