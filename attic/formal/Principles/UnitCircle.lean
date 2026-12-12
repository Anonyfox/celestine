import Principles.Lagrange
import Mathlib.Analysis.SpecialFunctions.Complex.Arg

/-! A rational unit-circle projection for repeated drifts. Use the
    hemisphere facing the input, so the divisor stays away from zero.
    The energy/area statements here apply to the unperturbed conic. -/
noncomputable section
namespace Principles.Rotor
open scoped ComplexConjugate

def hemisphere (z : ℂ) := (1+z)/conj (1+z)
def project (z : ℂ) := if 0 ≤ z.re then hemisphere z else -hemisphere (-z)

private theorem away {z : ℂ} (h : 0 ≤ z.re) : 1 ≤ ‖1+z‖ := by
  apply le_trans _ (Complex.re_le_norm _)
  simp [h]

theorem quotient {z : ℂ} (h : 0 ≤ z.re) :
    let a := 1+z.re
    let t := 2*z.im/(a^2+z.im^2)
    hemisphere z = (⟨1-t*z.im,t*a⟩ : ℂ) := by
  intro a t
  have ha : 0 < a := by unfold a; linarith
  have d : 0 < a^2+z.im^2 := by positivity
  have ne : conj (1+z) ≠ 0 := norm_ne_zero_iff.mp
    (by rw [RCLike.norm_conj]; linarith [away h])
  rw [hemisphere,div_eq_iff ne]
  apply Complex.ext <;> simp only [Complex.add_re,Complex.add_im,Complex.one_re,Complex.one_im,zero_add,
    Complex.mul_re,Complex.mul_im,Complex.conj_re,Complex.conj_im] <;>
    unfold t a <;> field_simp <;> ring

private theorem right_unit {z : ℂ} (h : 0 ≤ z.re) : ‖hemisphere z‖ = 1 := by
  rw [hemisphere,norm_div,RCLike.norm_conj,div_self (by linarith [away h])]

theorem projected (z : ℂ) : ‖project z‖ = 1 := by
  unfold project; split
  · exact right_unit (by assumption)
  · rw [norm_neg]; exact right_unit (by rw [Complex.neg_re]; linarith)

private theorem right_error {z w : ℂ} (h : 0 ≤ z.re) (u : ‖w‖ = 1) :
    ‖hemisphere z-w‖ ≤ 2*‖z-w‖ := by
  have one : w*conj w = 1 := by
    rw [Complex.mul_conj,Complex.normSq_eq_norm_sq,u]; norm_num
  have ne : conj (1+z) ≠ 0 := norm_ne_zero_iff.mp
    (by rw [RCLike.norm_conj]; linarith [away h])
  have eq : 1+z-conj (1+z)*w = (z-w)-w*conj (z-w) := by
    rw [map_add,map_one,map_sub]; linear_combination -one
  rw [hemisphere,div_sub' ne,eq,norm_div,RCLike.norm_conj]
  apply (div_le_self (norm_nonneg _) (away h)).trans
  apply (norm_sub_le ..).trans
  rw [norm_mul,u,RCLike.norm_conj]; linarith

theorem error {z w : ℂ} (u : ‖w‖ = 1) : ‖project z-w‖ ≤ 2*‖z-w‖ := by
  unfold project; split
  · exact right_error (by assumption) u
  · have le := right_error (z := -z) (w := -w) (by rw [Complex.neg_re]; linarith)
      (by rw [norm_neg,u])
    rw [← norm_neg,neg_sub,sub_neg_eq_add,add_comm]
    simpa only [sub_neg_eq_add,neg_add_eq_sub,norm_sub_rev w z] using le

end Principles.Rotor

namespace Principles.Orbit
open Rotor

theorem on_orbit {μ : ℝ} {s : State} (h : s.Bound μ) (z : ℂ) :
    let p := (coefficients h.shape (mean μ s) (project z)).apply s
    (∃ t : ℝ, p = h.atDay t) ∧ ∀ i j, angular p i j = angular s i j := by
  intro p
  have n : 0 < mean μ s := (match_clock h).1.symm ▸ h.mean
  obtain ⟨u,eu⟩ := (Complex.norm_eq_one_iff _).mp (projected z)
  change turn u = project z at eu
  have r : 0 < rangeAt h.shape (project z) := by
    rw [← eu,rangeAt,(coords h.shape u).1]
    exact h.shape.positive _
  constructor
  · let t := h.shape.clock u / mean μ s
    have eq : h.shape.phase (mean μ s*t) = u := by
      unfold t
      rw [mul_div_cancel₀ _ n.ne']
      exact h.shape.monotone.injective (h.shape.solution _)
    have exactTurn : project z = turn (h.shape.phase (mean μ s*t)) := by rw [eq,eu]
    have radius : rangeAt h.shape (project z) = distance h t := by
      rw [rangeAt,exactTurn,(coords ..).1]; rfl
    refine ⟨t,?_⟩
    unfold p
    rw [shared_readout h _ r]
    have same := readout_error (t := t) h (z := project z) (δ := 0)
      (by rw [exactTurn,sub_self,norm_zero]) r
    simp only [radius,mul_zero,abs_nonpos_iff,sub_eq_zero] at same
    have pos : 0 < distance h t := h.shape.positive _
    rw [radius]
    exact congrArg₂ State.mk (funext fun i => (same i).1)
      (funext fun i => mul_left_cancel₀ pos.ne' (same i).2)
  · intro i j
    unfold p
    rw [angular_change,determinant _ _ n r,projected]
    ring

end Principles.Orbit

