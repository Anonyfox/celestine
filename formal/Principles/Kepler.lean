import Mathlib.Analysis.Calculus.Deriv.Inverse
import Mathlib.Analysis.Calculus.MeanValue
import Mathlib.Analysis.SpecialFunctions.Trigonometric.Deriv
import Mathlib.Tactic.Linarith
import Mathlib.Tactic.FieldSimp
import Mathlib.Tactic.Ring

/-! A table-free elliptic clock in Cartesian initial coordinates.
Dimensionless distance x = r₀/a, radial momentum y = r₀·v₀/(na²).
Elapsed time m = n(t − t₀), phase u = E − E₀ in radians. No angles
describing the orientation or periapse of the orbit occur. -/
noncomputable section
namespace Principles

structure Ellipse where
  x : ℝ
  y : ℝ
  e : ℝ
  nonneg : 0 ≤ e
  bound : e < 1
  energy : (1-x)^2+y^2 = e^2

namespace Ellipse
open Real Set
variable (o : Ellipse)

def clock (u : ℝ) := u-(1-o.x)*sin u+o.y*(1-cos u)
def radius (u : ℝ) := 1-(1-o.x)*cos u+o.y*sin u
def radial (u : ℝ) := (1-o.x)*sin u+o.y*cos u

theorem clock_rate (u : ℝ) : HasDerivAt o.clock (o.radius u) u := by
  let d := hasDerivAt_id' u
  unfold clock radius
  convert (d.sub (d.sin.const_mul (1-o.x))).add ((d.cos.const_sub 1).const_mul o.y) using 1
  ring

theorem radius_rate (u : ℝ) : HasDerivAt o.radius (o.radial u) u := by
  let d := hasDerivAt_id' u
  unfold radius radial
  convert ((d.cos.const_mul (1-o.x)).const_sub 1).add (d.sin.const_mul o.y) using 1
  ring

theorem norm_identity (u : ℝ) : (1-o.radius u)^2+(o.radial u)^2 = o.e^2 := by
  unfold radius radial
  rw [← o.energy]
  linear_combination ((1-o.x)^2+o.y^2) * sin_sq_add_cos_sq u

theorem radial_bound (u : ℝ) : |o.radial u| ≤ o.e := by
  nlinarith [o.norm_identity u,sq_abs (o.radial u),o.nonneg,
    abs_nonneg (o.radial u),sq_nonneg (1-o.radius u)]

theorem lower (u : ℝ) : 1-o.e ≤ o.radius u := by
  nlinarith [o.norm_identity u,sq_nonneg (o.radial u),o.nonneg]

theorem positive (u : ℝ) : 0 < o.radius u := lt_of_lt_of_le (sub_pos.mpr o.bound) (o.lower u)

theorem initial : 0 < o.x := by simpa [radius] using o.positive 0

theorem monotone : StrictMono o.clock := strictMono_of_deriv_pos fun u => by
  rw [(o.clock_rate u).deriv]
  exact o.positive _

theorem clock_form (u : ℝ) : o.clock u = u+o.y-o.radial u := by
  unfold clock radial
  ring

theorem exists_unique (m : ℝ) : ∃! u, o.clock u = m := by
  let a := m-o.y-o.e
  let b := m-o.y+o.e
  have ha : o.clock a ≤ m := by
    rw [o.clock_form]
    unfold a
    linarith [(abs_le.mp (o.radial_bound a)).1]
  have hb : m ≤ o.clock b := by
    rw [o.clock_form]
    unfold b
    linarith [(abs_le.mp (o.radial_bound b)).2]
  have hc : Continuous o.clock := continuous_iff_continuousAt.mpr fun x =>
    (o.clock_rate x).continuousAt
  obtain ⟨x,_,h⟩ := intermediate_value_Icc (show a ≤ b by
    unfold a b; linarith [o.nonneg]) hc.continuousOn ⟨ha,hb⟩
  exact ⟨x,h,fun _ k => o.monotone.injective (k.trans h.symm)⟩

def phase (m : ℝ) := (o.exists_unique m).choose

theorem solution (m : ℝ) : o.clock (o.phase m) = m := (o.exists_unique m).choose_spec.1

theorem epoch : o.phase 0 = 0 := by
  apply o.monotone.injective
  simp [o.solution,show o.clock 0 = 0 by simp [clock]]

/-- A posteriori certificate in radians for any solver or starter. -/
theorem residual (u m : ℝ) : |u-o.phase m| ≤ |o.clock u-m|/(1-o.e) := by
  have slope (a b : ℝ) (ab : a ≤ b) : (1-o.e)*(b-a) ≤ o.clock b-o.clock a :=
    (convex_Icc a b).mul_sub_le_image_sub_of_le_deriv
      (fun x _ => (o.clock_rate x).continuousAt.continuousWithinAt)
      (fun x _ => (o.clock_rate x).differentiableAt.differentiableWithinAt)
      (fun x _ => by rw [(o.clock_rate x).deriv]; exact o.lower x)
      a (left_mem_Icc.mpr ab) b (right_mem_Icc.mpr ab) ab
  rw [le_div_iff₀ (sub_pos.mpr o.bound)]
  rcases le_total u (o.phase m) with h|h
  · rw [abs_of_nonpos (sub_nonpos.mpr h)]
    linarith [slope _ _ h,o.solution m,neg_le_abs (o.clock u-m)]
  · rw [abs_of_nonneg (sub_nonneg.mpr h)]
    linarith [slope _ _ h,o.solution m,le_abs_self (o.clock u-m)]

theorem phase_rate (m : ℝ) : HasDerivAt o.phase (o.radius (o.phase m))⁻¹ m := by
  have hc : ContinuousAt o.phase m := by
    apply Metric.continuousAt_iff.mpr
    intro ε hε
    refine ⟨ε*(1-o.e),mul_pos hε (sub_pos.mpr o.bound),?_⟩
    intro x h
    rw [Real.dist_eq] at h ⊢
    exact (o.residual (o.phase x) m).trans_lt ((div_lt_iff₀ (sub_pos.mpr o.bound)).mpr
      (by rwa [o.solution]))
  exact HasDerivAt.of_local_left_inverse hc (o.clock_rate _) (o.positive _).ne'
    (Filter.Eventually.of_forall o.solution)

/-- Remove complete revolutions without changing the state. -/
theorem shift (m : ℝ) (k : ℤ) :
    o.phase (m+k*(2*π)) = o.phase m+k*(2*π) := by
  apply o.monotone.injective
  rw [o.solution]
  have h := o.solution m
  unfold clock at *
  rw [sin_add_int_mul_two_pi,cos_add_int_mul_two_pi]
  linarith

end Ellipse
end Principles
