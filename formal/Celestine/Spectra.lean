import Celestine.Machine

/-! Interpretation of the twelve variable-width streams *after* signed
    decoding. Exact integer predictors must fit in 53 bits at every step.
    Fractional scaling is rounded at the same sites as in the source.
    The flattened witness includes dimensions, so an incorrectly reshaped
    array cannot pass by producing the same sequence of scalars. -/
namespace Celestine.Spectra
open Machine Packed Analytic

abbrev Read := StateT (List ℤ) Option
abbrev Values := Array ℚ

def next : Read ℤ
  | [] => none
  | x::xs => some (x,xs)

def count : Read ℕ := do
  let k ← next
  guard (0 ≤ k && k < 2^30)
  return k.toNat

def checked (x : ℤ) : Read ℤ := do
  guard (x.natAbs < 2^53)
  return x

def op (o : Op) (a b : ℚ) : Read ℚ := liftM (execute o a b)
def literal (x : ℚ) : Read ℚ := liftM (round64 x)
def fetch {α} (xs : Array α) (i : ℕ) : Read α := liftM xs[i]?

def entries {α} (n : ℕ) (f : ℕ → Read α) : Read (Array α) := do
  let mut xs := #[]
  for i in [:n] do xs := xs.push (← f i)
  return xs

def sized (xs : Values) : Values := #[(xs.size:ℚ)] ++ xs

def complete {α} (p : Read α) (input : Option (Array ℤ)) : Option α := do
  let (out,[]) ← p (← input).toList | none
  return out

def showWords (xs : Values) : String :=
  String.intercalate " " (xs.toList.map fun q => toString q.num ++ "/" ++ toString q.den)

def agrees (data : Option Values) (words : String) : Bool :=
  (data.map showWords) == some words

theorem agrees_sound {xs : Option Values} {s : String} (ok : agrees xs s) :
    ∃ a, xs = some a ∧ showWords a = s := by
  simpa [agrees,Option.map_eq_some_iff] using ok

def dictionary : Read Values := do
  let n ← count
  let mut raw : Array ℤ := #[]
  let mut last := 0
  for i in [:n] do
    let d ← next
    if d ≥ 4*(n:ℤ) then
      last ← checked (last + (← checked (d-4*n)))
    else
      let code ← if d ≥ 0 then pure (3*(d.toNat%4)+1) else count
      let j := if d ≥ 0 then d.toNat/4 else (-1-d).toNat
      guard (code/3 < i)
      let x ← fetch raw j
      let y ← fetch raw (i-1-code/3)
      last ← checked ((← checked (x+y)) + (((code%3:ℕ):ℤ)-1))
    raw := raw.push last
  raw.mapM fun (w : ℤ) => op .div w 100000000

/-- Axis order, wave order, three consecutive scalars per wave. -/
def polar (jupiter : Bool) : Read Values := do
  let mut freq := #[]
  if jupiter then
    let mut total := 0
    for _ in [:(← count)] do
      total ← checked (total+(← next))
      freq := freq.push (← op .div total 1000000)
  let mut out := #[]
  for _ in [:3] do
    let n ← count
    out := out.push (n:ℚ)
    for _ in [:n] do
      let m ← count
      out := out.push (3*m:ℕ)
      for _ in [:m] do
        let a ← next
        out := out.push a
        if jupiter then
          let p ← next
          guard (a > 0)
          out := out.push (← op .div p (min a 100000000:ℤ))
          out := out.push (← fetch freq (← count))
        else
          for _ in [:2] do
            let code ← next
            guard (code ≥ 0)
            let v ← op .mul code (1/8)
            guard (v*8 == code)
            out := out.push (← op .div (code/8:ℤ) (10^(code.toNat%8)))
  return out

/-- Each row retains the frequency as well as four or six exact signed
    coefficients. The cursor for Earth references is independent of the
    cursor for directly encoded waves. -/
abbrev Group := Array Values
abbrev Orders := Array Group

def group (freq : Values) (tagged : Bool) (refRows : Group) (width : Nat) : Read Group := do
  let mut direct := 0
  let mut shared := 0
  let mut out := #[]
  for _ in [:(← count)] do
    let k ← next
    if tagged && k < 0 then
      let code := (-1-k).toNat
      shared := shared + code/2
      let source ← fetch refRows shared
      guard (source.size == width)
      let mut row := source
      if code%2 == 1 then
        for i in [1:width] do
          let v ← fetch source i
          guard (v.den == 1)
          row := row.set! i (← checked (v.num+(← next)))
      out := out.push row
    else
      let d := if tagged then unzig k.toNat else k
      direct := direct + (if d < 0 then (-1-d).toNat else d.toNat)
      let s : ℤ := if d < 0 then -1 else 1
      let x ← next
      let y ← next
      let z ← checked ((← next)-s*y)
      let t ← checked ((← next)+s*x)
      let mut row : Values := #[← fetch freq direct,x,y,z,t]
      if width == 7 then
        let u ← next
        let v ← next
        row := row ++ #[(u:ℚ),(v:ℚ)]
      out := out.push row
  return out

def orders (freq : Values) (source : Orders) : Read Orders := do
  let n ← count
  entries (2*n) fun i => do
    let refRows ← if source.isEmpty then pure #[] else fetch source i
    group freq (!source.isEmpty) refRows (if i%2 == 0 then 5 else 7)

def flatten (a : Orders) : Values :=
  a.foldl (fun xs rows => xs ++ sized rows.flatten) #[(a.size/2:ℕ)]

def patch (carrier : ℚ) (q : ℚ) : Read (Values × Patch) := do
  let direction ← if carrier == 0 then pure 0 else next
  guard (direction.natAbs ≤ 1)
  let n := if carrier == 0 then 1 else 2
  let axes ← entries (3*n) fun _ => do entries (← count) fun _ => next
  let degree := axes.foldl (fun m xs => max m xs.size) 0
  let mut out : Values := #[n]
  for i in [:n] do
    out := out.push (3*degree:ℕ)
    for k in [:degree] do
      let atK := fun j => (axes[j]?.bind fun xs => xs[k]?).getD 0
      let sign := if i == 0 then 0 else direction
      let x ← checked (atK (3*i)-sign*atK 1)
      let y ← checked (atK (3*i+1)+sign*atK 0)
      for v in [x,y,atK (3*i+2)] do out := out.push (← op .mul q v)
  return (out,⟨1,(axes.extract 0 3).map Array.toList⟩)

structure Bary where
  full : Orders
  result : Values
  base : Array Patch

def bary (freq : Values) (source : Orders) : Read Bary := do
  let n ← count
  let high ← orders freq #[]
  let mut full := high
  let mut out := (flatten high).push (n:ℚ)
  let mut base := #[]
  let q ← literal (2/10^14)
  for _ in [:n] do
    let c ← op .div (← next) 100000000
    let size ← count
    out := (out.push c).push size
    -- All multi-patch bands in this generation have zero carrier.
    guard (size > 0 && (if c == 0 then base.isEmpty else size == 1))
    for _ in [:size] do
      let (xs,raw) ← patch c q
      out := out ++ xs
      if c == 0 then base := base.push raw
  for _ in [:n] do
    let exact ← orders freq source
    guard (exact.size == full.size)
    out := out ++ flatten exact
    full ← entries full.size fun i => do return (← fetch full i) ++ (← fetch exact i)
  return ⟨full,out ++ flatten full,base⟩

end Celestine.Spectra
