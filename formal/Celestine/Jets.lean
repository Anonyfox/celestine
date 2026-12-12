import Celestine.Packed

/-! Compare adjoining pieces through the third derivative. All patches
    within one Cartesian band have equal width, so normalized derivatives
    have the same physical conversion on the two sides. -/
namespace Celestine.Jets
open Analytic Analytic.Law Packed

structure Jet where
  p : ℤ
  v : ℤ
  a : ℤ
  j : ℤ
  deriving BEq, DecidableEq

def zero : Jet := ⟨0,0,0,0⟩

def step (c f x : ℤ) (b d : Jet) : Jet := ⟨
  c+f*x*b.p-d.p,
  f*(b.p+x*b.v)-d.v,
  f*(2*b.v+x*b.a)-d.a,
  f*(3*b.a+x*b.j)-d.j⟩

def chain (x : ℤ) (cs : List ℤ) :=
  cs.foldr (fun c z => (step c 2 x z.1 z.2,z.1)) (zero,zero)

def eval (x : ℤ) : List ℤ → Jet
  | [] => zero
  | c::cs => step c 1 x (chain x cs).1 (chain x cs).2

def Matches (p : Law) (x : ℤ) (r : Jet) : Prop :=
  p.eval x = r.p ∧ p.D.eval x = r.v ∧ p.D.D.eval x = r.a ∧ p.D.D.D.eval x = r.j

private theorem next (c f x : ℤ) (y z : Law) (b d : Jet)
    (hy : Matches y x b) (hz : Matches z x d) :
    Matches (k c+k f*day*y-z) x (step c f x b d) := by
  obtain ⟨hp,hv,ha,hj⟩ := hy
  obtain ⟨gp,gv,ga,gj⟩ := hz
  change Matches (plus (plus (k c) (times (times (k f) day) y))
    (times (k (-1)) z)) x _
  simp only [Matches,D,Law.eval,id_eq,hp,hv,ha,hj,gp,gv,ga,gj,step]
  push_cast
  constructor
  · ring
  constructor
  · ring
  constructor <;> ring

private theorem chain_matches (x : ℤ) (cs : List ℤ) :
    Matches (pair cs).1 x (chain x cs).1 ∧ Matches (pair cs).2 x (chain x cs).2 := by
  induction cs with
  | nil => simp [Matches,Analytic.pair,chain,zero,Law.eval,D]
  | cons c cs ih =>
    exact ⟨next c 2 x _ _ _ _ ih.1 ih.2,ih.1⟩

theorem eval_exact (x : ℤ) (cs : List ℤ) :
    Matches (polynomial cs) x (eval x cs) := by
  cases cs with
  | nil => simp [Matches,eval,polynomial,cheb,zero,Law.eval,D]
  | cons c cs =>
    obtain ⟨h,g⟩ := chain_matches x cs
    have a := next c 1 x _ _ _ _ h g
    let y := (pair cs).1
    let z := (pair cs).2
    change Matches (plus (plus (k c) (times day y)) (times (k (-1)) z)) x _
    change Matches (plus (plus (k c) (times (times (k ((1:ℤ):ℝ)) day) y)) (times (k (-1)) z)) x
      (eval x (c::cs)) at a
    simpa [Matches,D,Law.eval] using a

def differences (b d : Jet) : Jet :=
  ⟨b.p-d.p,b.v-d.v,b.a-d.a,b.j-d.j⟩

def gaps (ps : Array Patch) : Option (Array Jet) := do
  let mut out := #[]
  for i in [1:ps.size] do
    let left ← ps[i-1]?
    let right ← ps[i]?
    guard (left.width == right.width && left.axes.size == 3 && right.axes.size == 3)
    for (a,b) in left.axes.zip right.axes do
      out := out.push (differences (eval (-1) b) (eval 1 a))
  return out

def stats (ps : Array Patch) : Option (Nat × List (Nat × Nat)) := do
  let xs ← gaps ps
  return (xs.size,[Jet.p,Jet.v,Jet.a,Jet.j].map fun f =>
    ((xs.filter fun x => f x != 0).size,xs.foldl (fun m x => max m (f x).natAbs) 0))

end Celestine.Jets
