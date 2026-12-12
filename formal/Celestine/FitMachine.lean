import Celestine.Machine

/-! Check the exact binary64 effect of scaling before and after the
    polynomial recurrence. Input is a signed integer stream, quantum
    in scaled AU, angular scale, grain in TT days and start day. -/
namespace Celestine.FitMachine
open Machine Packed

structure Units where
  quantum : ℚ
  scale : ℚ
  grain : ℚ
  start : ℚ

structure State where
  v : ℚ
  d : ℚ
  deriving BEq, DecidableEq, Inhabited

def run (cs : List Int) (x q : ℚ) : Option State := do
  let c::rest := cs | none
  let mut a := 0
  let mut b := 0
  let mut da := 0
  let mut db := 0
  for k in rest.reverse do
    let y ← execute .mul k q
    let w ← execute .mul (2*x) a
    let v ← execute .add (← execute .sub w b) y
    let slope ← execute .sub (← execute .mul 2 (← execute .add a (← execute .mul x da))) db
    b := a
    a := v
    db := da
    da := slope
  let v ← execute .add (← execute .sub (← execute .mul x a) b) (← execute .mul c q)
  let d ← execute .sub (← execute .add a (← execute .mul x da)) db
  return ⟨v,d⟩

/-- The order matters. Normalize the slope by physical duration before
    multiplying by the common quantum. At a shared endpoint the exact
    ratio is identical even when the widths differ. -/
def convert (s : State) (width q scale : ℚ) : Option State := do
  let rate ← execute .div (← execute .mul 2 s.d) width
  let u ← execute .div q scale
  return ⟨← execute .mul s.v u,← execute .mul rate u⟩

theorem same_rate (a b : State) (w z q scale : ℚ)
    (value : a.v = b.v) (slope : a.d*z = b.d*w) (hw : 0 < w) (hz : 0 < z)
    (exactA : execute .mul 2 a.d = some (2*a.d))
    (exactB : execute .mul 2 b.d = some (2*b.d)) :
    convert a w q scale = convert b z q scale := by
  have eq : 2*a.d/w = 2*b.d/z := by
    rw [div_eq_div_iff hw.ne' hz.ne']
    linarith
  have ratios : execute .div (2*a.d) w = execute .div (2*b.d) z := by
    simp [execute,hw.ne',hz.ne',exact,eq]
  unfold convert
  rw [exactA,exactB]
  simp only [Option.bind_eq_bind,Option.bind_some,ratios,value]

def earlier (cs : List Int) (x width q scale : ℚ) : Option State := do
  let s ← run cs x q
  let rate ← execute .mul s.d (← execute .div 2 width)
  return ⟨← execute .div s.v scale,← execute .div rate scale⟩

def late (cs : List Int) (x : Int) (width q scale : ℚ) : Option State := do
  let s ← run cs x 1
  let exact := Analytic.endpoint x cs
  guard (s.v == (exact.value:ℚ) && s.d == (exact.slope:ℚ))
  convert s width q scale

/-- Directory day and query coordinate are checked separately from
    the normalized patch recurrence. Check all rows including the first
    and last day of the fitted interval. -/
def check (m : Model) (u : Units) : Option (Nat × Nat × Nat) := do
  let rows ← decode m
  guard (allJoins rows.toList)
  let grain ← round64 u.grain
  let q ← round64 u.quantum
  let scale ← round64 u.scale
  let epoch ← round64 u.start
  let mut prevEarly := #[]
  let mut prevLate := #[]
  let mut date := epoch
  let mut cnt := 0
  let mut badV := 0
  let mut badD := 0
  for i in [:rows.size] do
    if i%8 == 0 then
      let base ← execute .mul (← m.offsets[2*(i/8)]?) grain
      guard ((← execute .add epoch base) == date)
    let p ← rows[i]?
    let width ← execute .mul p.width grain
    let finish ← execute .add date width
    let x ← execute .sub (← execute .div (← execute .mul 2 (← execute .sub finish date)) width) 1
    guard (x == 1 && width > 0)
    date := finish
    let mut nextEarly := #[]
    let mut nextLate := #[]
    for j in [:3] do
      let factor := if j == 2 then 1 else scale
      let cs ← p.axes[j]?
      let a ← earlier cs (-1) width q factor
      let b ← late cs (-1) width q factor
      if i > 0 then
        let lastEarly : State ← prevEarly[j]?
        let lastLate : State ← prevLate[j]?
        if lastEarly.v != a.v then badV := badV+1
        if lastEarly.d != a.d then badD := badD+1
        guard (lastLate == b)
        cnt := cnt+1
      nextEarly := nextEarly.push (← earlier cs 1 width q factor)
      nextLate := nextLate.push (← late cs 1 width q factor)
    prevEarly := nextEarly
    prevLate := nextLate
  return (cnt,badV,badD)

end Celestine.FitMachine
