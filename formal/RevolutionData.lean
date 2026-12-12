import Epoch

/-! Rational witnesses for all non-solar members of the J2000 test set.
    No observation at a later time is used. Each proposed inequality
    is checked in the kernel. -/
namespace Full
open Principles
abbrev Id := Fin 26
def seeds : Id → Seed := ![Epoch.body1,Epoch.body2,Epoch.body3,Epoch.body4,Epoch.body5,Epoch.body6,Epoch.body7,Epoch.body8,Epoch.body9,Epoch.body10,Epoch.body11,Epoch.body12,Epoch.body13,Epoch.body14,Epoch.body15,Epoch.body16,Epoch.body17,Epoch.body18,Epoch.body19,Epoch.body20,Epoch.body21,Epoch.body22,Epoch.body23,Epoch.body24,Epoch.body25,Epoch.body26]
def central := Epoch.body10.gm -- massless test particle
def mass (i : Id) := (seeds i).gm-central

structure Box where
  l : ℚ
  r : ℚ
  v : ℚ
  lo : ℚ
  hi : ℚ
  e : ℚ
  f : ℚ
  floor : ℚ

def horizon : ℚ := 176
def early : ℚ := 120
def speedLow (b : Box) := b.lo+b.v*b.f*horizon
def speedHigh (b : Box) := b.hi-b.v*b.f*horizon
def ecc (b : Box) := b.e-2*(b.f/b.lo)*horizon-1/10^10
def valid (b : Box) := decide (0 < b.l ∧ 0 < b.lo ∧ 0 < b.hi ∧ 0 ≤ b.f ∧
  0 ≤ b.v ∧ b.e < 1 ∧ 1+b.e ≤ b.v^2*(1-b.e))

def eligible (p : Seed) (b : Box) :=
  let v := scalar p.v p.v
  let r := scalar p.p p.p
  check p (ecc b) && decide (0 < speedHigh b ∧
    (speedLow b^2+v)^2*r ≤ (2*p.gm)^2 ∧ (2*p.gm)^2 ≤ (speedHigh b^2+v)^2*r ∧
    b.l*b.hi^2 < p.gm*(1-b.e) ∧ p.gm*(1+b.e) < b.r*b.lo^2)

def gap (x y : Box) :=
  max (if 4 < min x.l y.l then 1 else 1/50) (max (x.l-y.r) (y.l-x.r))
def extra (x : Box) (m : ℚ) := x.f+m/x.l^2

def base (p : Seed) (x : Box) := p.gm/x.r-x.hi^2-x.r*x.f
def low (x : Box) := max x.l x.floor
def high (p : Seed) (x : Box) := p.gm/low x-x.lo^2+x.r*x.f
def floorOK (p : Seed) (x : Box) := decide (0 < low x ∧ (low x ≤ x.l ∨
  low x^2 ≤ scalar p.p p.p-2*|scalar p.p p.v| * horizon+min 0 (base p x)*horizon^2))

def radial (r k a d z h : ℚ) :=
  let w := r*(1-k*h^2/2)-|z| * h
  decide (k*h^2 < 2 ∧ 0 < w ∧ r*(d+a*h^2/2)^2 < w^2)

def late (p q : Seed) (x y : Box) (s d : ℚ) :=
  let a := scalar p.p p.p-scalar q.p q.p
  let b := 2*(scalar p.p p.v-scalar q.p q.v)*s
  let c := base p x-high q y
  let w := b+min 0 c*horizon
  decide (d*(x.r+y.r) < a+w*early ∧ d*(x.r+y.r) < a+w*horizon)

def route (p q : Seed) (x y : Box) (d : ℚ) :=
  let k := central/(min (low x) (low y))^3
  let a := extra x (p.gm-central)+extra y (q.gm-central)
  let r := scalar (p.p-q.p) (p.p-q.p)
  let j := scalar (p.p-q.p) (p.v-q.v)
  let s : ℚ := if j ≤ 0 then 1 else -1
  decide (d^2 < r) && (radial r k a d j horizon ||
    (radial r k a d j early && radial r k a d 0 horizon &&
      (late p q x y s d || late q p y x s d)))

def pass (p q : Seed) (x y : Box) :=
  let d := gap x y
  decide (0 < d) && (decide (x.l-y.r ≥ d) || decide (y.l-x.r ≥ d) || route p q x y d)

def charge (m : ℚ) (x y : Box) :=
  let d := gap x y
  min (|m| / d^2+|m| / y.l^2) (|m| * (1/(d*y.l^2)+1/(d^2*y.l))*x.r)

-- inner/outer AU, |v|/σ, σ band (AU/day), e, disturbance (AU/day²), optional inner floor (AU)
def boxes : Id → Box := ![
  ⟨0.307, 0.467, 1.26, 0.027644, 0.027652, 0.2059, 15.6/10^9, 0⟩,
  ⟨0.717, 0.729, 1.03, 0.020222, 0.02023, 0.0072, 20/10^9, 0⟩,
  ⟨0.982, 1.018, 1.04, 0.017198, 0.017207, 0.0172, 22/10^9, 0⟩,
  ⟨1.379, 1.669, 1.12, 0.01393, 0.013942, 0.0941, 28/10^9, 0⟩,
  ⟨4.943, 5.464, 1.07, 0.007542, 0.007547, 0.0493, 10/10^9, 0⟩,
  ⟨8.998, 10.169, 1.08, 0.00555, 0.005566, 0.0582, 39/10^9, 0⟩,
  ⟨18.3, 20.16, 1.07, 0.003919, 0.003927, 0.0463, 20/10^9, 0⟩,
  ⟨29.633, 30.569, 1.03, 0.003132, 0.003139, 0.0133, 18/10^9, 0⟩,
  ⟨29.321, 49.338, 1.31, 0.002737, 0.002753, 0.249, 33/10^9, 0⟩,
  ⟨8.134, 19.271, 1.52, 0.004622, 0.004706, 0.3912, 155/10^9, 0⟩,
  ⟨2.534, 3.001, 1.1, 0.010326, 0.010358, 0.0812, 80/10^9, 0⟩,
  ⟨2.108, 3.445, 1.29, 0.010299, 0.010364, 0.2345, 140/10^9, 0⟩,
  ⟨1.955, 3.39, 1.33, 0.0105, 0.010562, 0.2629, 130/10^9, 0⟩,
  ⟨2.14, 2.584, 1.12, 0.011183, 0.011205, 0.0917, 52/10^9, 0⟩,
  ⟨1.823, 2.952, 1.29, 0.011119, 0.011157, 0.233, 80/10^9, 0⟩,
  ⟨2.726, 3.556, 1.15, 0.009677, 0.009743, 0.1253, 160/10^9, 0⟩,
  ⟨2.134, 3.157, 1.23, 0.010559, 0.010601, 0.1894, 95/10^9, 12/5⟩,
  ⟨2.491, 3.354, 1.17, 0.010041, 0.010091, 0.1425, 120/10^9, 0⟩,
  ⟨2.362, 3.952, 1.29, 0.009631, 0.009766, 0.2386, 295/10^9, 0⟩,
  ⟨2.755, 3.447, 1.13, 0.009744, 0.009799, 0.1059, 136/10^9, 0⟩,
  ⟨3.012, 3.865, 1.13, 0.009233, 0.009333, 0.1132, 250/10^9, 0⟩,
  ⟨3.143, 3.838, 1.1, 0.009165, 0.009259, 0.0892, 240/10^9, 0⟩,
  ⟨2.301, 3.24, 1.2, 0.010316, 0.010361, 0.1651, 105/10^9, 0⟩,
  ⟨3.135, 3.82, 1.1, 0.009183, 0.009275, 0.0886, 235/10^9, 0⟩,
  ⟨2.535, 3.819, 1.23, 0.00961, 0.009713, 0.1917, 235/10^9, 0⟩,
  ⟨2.58, 3.554, 1.18, 0.009794, 0.009861, 0.1519, 160/10^9, 0⟩]

def budget (i : Id) := ∑ j ∈ Finset.univ.erase i, charge (mass j) (boxes i) (boxes j)
def bodyOK (i : Id) := decide (0 ≤ mass i) && valid (boxes i) && eligible (seeds i) (boxes i)
def pairOK (i j : Id) := decide (i = j) || pass (seeds i) (seeds j) (boxes i) (boxes j)
def totalOK (i : Id) := decide (budget i ≤ (boxes i).f)

def swing (m : ℚ) (x y : Box) :=
  m*x.r^2/(y.l^2*gap x y)+m*x.r^2/(2*y.l^3)
def variation (m : ℚ) (x y : Box) :=
  let D := min y.l (gap x y)
  min ((charge m x y+2*m*x.r/y.l^3)*(y.v*y.hi))
    (m*((1/(y.l^2*D^2)+2/(y.l^3*D))*x.r^2*(y.v*y.hi)))
def spread (i : Id) := ∑ j ∈ Finset.univ.erase i, swing (mass j) (boxes i) (boxes j)
def motion (i : Id) := ∑ j ∈ Finset.univ.erase i, variation (mass j) (boxes i) (boxes j)

set_option maxHeartbeats 2000000
set_option maxRecDepth 8192

theorem bodies : ∀ i, bodyOK i = true := by decide +kernel
theorem floors : ∀ i, floorOK (seeds i) (boxes i) = true := by decide +kernel
theorem pairs : ∀ i j, pairOK i j = true := by decide +kernel
theorem totals : ∀ i, totalOK i = true := by decide +kernel
theorem mercury_swing : spread 0 ≤ 282/10^11 := by decide +kernel
theorem mercury_motion : motion 0 ≤ 206/10^12 := by decide +kernel
end Full
