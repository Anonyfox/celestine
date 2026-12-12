import RevolutionDayData

/-! Enclose the norm of the NET initial disturbing acceleration.
    The rational grid only generates proof witnesses for Gm/r³.
    Both inequalities are checked against the exact squared radii.
    No coefficient from this file is used in the propagated state. -/
noncomputable section
namespace Full.Net
open Principles
set_option maxHeartbeats 6000000
set_option maxRecDepth 8192
abbrev QVec := Fin 3 → ℚ
def δ : ℚ := 1/10^16
def weight (m : ℚ) (p : QVec) : ℚ :=
  let x := m^2/(scalar p p)^3*10^32
  (sqrtBits (x.num.toNat/x.den) 40 : ℚ)/10^16
def proxy (m : ℚ) (p : QVec) : QVec := fun k => -weight m p * p k
def encloses (m : ℚ) (p : QVec) :=
  let u := scalar p p
  let c := weight m p
  decide (0 ≤ m ∧ 0 < u ∧ u ≤ 100^2 ∧ 0 ≤ c ∧
    c^2*u^3 ≤ m^2 ∧ m^2 ≤ (c+δ)^2*u^3)
def estimate (i : Full.Id) : QVec := ∑ j ∈ Finset.univ.erase i,
  (proxy (mass j) (Day.pair i j) + proxy (mass j) (seeds j).p)
def ceiling (i : Full.Id) : ℚ := if i = 5 then 25384/10^12 else 16/10^9
def passes (i : Full.Id) := decide
  (50*100*δ ≤ ceiling i ∧ scalar (estimate i) (estimate i) ≤ (ceiling i-50*100*δ)^2)

theorem sun : ∀ i, encloses (mass i) (seeds i).p = true := by decide +kernel
theorem pair : ∀ i j, (decide (i = j) || encloses (mass j) (Day.pair i j)) = true := by
  decide +kernel
theorem upper : ∀ i, passes i = true := by decide +kernel
theorem lower : (25382/10^12+50*100*δ)^2 ≤ scalar (estimate 5) (estimate 5) := by
  decide +kernel
theorem saturn : Day.bound 5 ≤ 303/10^12 ∧ 8 ≤ (boxes 5).l ∧ (boxes 5).f ≤ 40/10^9 := by
  decide +kernel
end Full.Net
