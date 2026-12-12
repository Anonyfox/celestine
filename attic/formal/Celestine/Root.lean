import Celestine.Machine

/-! A square-root certificate using only integer/rational operations.
    Compare the square of each *midpoint*, accounting for asymmetric
    spacing at powers of two. Input and output are finite magnitudes. -/
namespace Celestine.Machine
open Binary64 HarmonicReduction

def sqrtOK (x : ℚ) (w : Candidate) : Bool :=
  let step := (2:ℚ)^w.e
  let a := w.value-(if bottom w.m w.e then step/4 else step/2)
  let b := w.value+step/2
  decide (0 ≤ x ∧ 0 ≤ w.m ∧ w.m < 2^53 ∧ -1074 ≤ w.e ∧ w.e ≤ 971 ∧
    (w.e = -1074 ∨ 2^52 ≤ w.m) ∧ (a ≤ 0 ∨ a*a ≤ x) ∧ x ≤ b*b ∧
    (a*a = x ∨ b*b = x → w.m%2 = 0))

theorem sqrt_sound {x : ℚ} {w : Candidate} (h : sqrtOK x w) :
    0 ≤ x ∧ Correct (Real.sqrt x) w.value := by
  let s := (2:ℚ)^w.e
  let a := w.value-(if bottom w.m w.e then s/4 else s/2)
  let b := w.value+s/2
  simp only [sqrtOK,decide_eq_true_eq] at h
  obtain ⟨pos,hm,hu,lo,hi,normal,lower,upper,_⟩ := h
  have hc : Canonical w.m w.e := ⟨hm,hu,lo,hi,normal⟩
  have mx : (0:ℝ) ≤ x := by exact_mod_cast pos
  have low : (a:ℝ) ≤ Real.sqrt x := by
    rcases lower with v|v
    · exact (show (a:ℝ) ≤ 0 by exact_mod_cast v).trans (Real.sqrt_nonneg _)
    · have hq : (a:ℝ)*a ≤ x := by exact_mod_cast v
      nlinarith [Real.sq_sqrt mx,Real.sqrt_nonneg (x:ℝ)]
  have up : Real.sqrt x ≤ (b:ℝ) := by
    have nonneg : 0 ≤ (b:ℝ) := by
      unfold b s Candidate.value
      push_cast
      positivity
    have hq : (x:ℝ) ≤ b*b := by exact_mod_cast upper
    nlinarith [Real.sq_sqrt mx]
  unfold a s Candidate.value at low
  unfold b s Candidate.value at up
  unfold Correct Candidate.value
  rw [Rat.cast_sub,apply_ite (fun x : ℚ => (x:ℝ))] at low
  push_cast at low up ⊢
  exact ⟨pos,representable hc,nearest hc low up⟩

/-- Propose an integer significand by comparing four times the input
    with the odd square centered between consecutive integers. The
    independent midpoint check above certifies every accepted result. -/
def proposeRoot (x : ℚ) : Candidate :=
  let top := (x.num.natAbs.log2:ℤ)-x.den.log2
  let smaller := x.num.natAbs*2^(-top).toNat < x.den*2^top.toNat
  let e := if x == 0 then -1074 else max (-1074) ((top-(if smaller then 1 else 0))/2-52)
  let a := x.num.natAbs*2^(-2*e).toNat
  let b := x.den*2^(2*e).toNat
  let f := Nat.sqrt (a/b)
  let mid := (2*f+1)^2*b
  let m := if 4*a > mid ∨ (4*a = mid ∧ f%2 = 1) then f+1 else f
  if m == 2^53 then ⟨2^52,e+1⟩ else ⟨m,e⟩


def root (x : ℚ) : Option ℚ :=
  if sqrtOK x (proposeRoot x) then some (proposeRoot x).value else none

theorem root_sound {x y : ℚ} (h : root x = some y) :
    0 ≤ x ∧ Correct (Real.sqrt x) y := by
  unfold root at h
  split at h
  · rename_i ok
    cases h
    exact sqrt_sound ok
  · contradiction

end Celestine.Machine
