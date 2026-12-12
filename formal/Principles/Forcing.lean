import Principles.Skip
/-! Remove the unknown orbital orientation from the phase bound.
    In units of the instantaneous speed scale, eccentricity responds
    to at most twice the perturbing acceleration, even near e = 1. -/
noncomputable section
namespace Principles.Orbit
open Transport

def radial (s : State) : Vec := fun i => s.p i/length s.p

variable {μ : ℝ} {s : State} (h : s.Bound μ)
include h
theorem radial_unit :
    dot (radial s) (radial s) = 1 ∧ dot (radial s) (Z μ s) = Y μ s := by
  have hr := h.separated
  constructor
  · have eq : dot (radial s) (radial s) = dot s.p s.p / length s.p^2 := by
      rw [dot,dot,Finset.sum_div]
      apply Finset.sum_congr rfl
      intro i _
      unfold radial; field_simp
    rw [eq,← length_sq,div_self (by positivity)]
  · rw [dot,Y,dot,Finset.mul_sum,Finset.sum_div]
    apply Finset.sum_congr rfl
    intro i _
    unfold radial Z; field_simp

theorem radial_dot (f : Vec) : dot (radial s) f = dot s.p f / length s.p := by
  have := h.separated
  rw [dot,dot,Finset.sum_div]
  apply Finset.sum_congr rfl
  intro i _
  unfold radial; field_simp

theorem radial_le (f : Vec) : |dot (radial s) f| ≤ length f := by
  have one : length (radial s) = 1 := by rw [length,(radial_unit h).1,Real.sqrt_one]
  simpa only [one,one_mul] using cauchy (radial s) f

theorem Rpos : 0 < R μ s := by rw [(match_clock h).2.1]; exact h.shape.initial

omit h in
private theorem disk (r y a b : ℝ) (hr : 0 < r)
    (le : (1-r)^2+y^2 ≤ 1) :
    (b*r)^2*1 + 2*(b*r)*(2*a-b*y/r)*y + (2*a-b*y/r)^2*(1-(1-r)^2)
      ≤ 4*(a^2+b^2) := by
  have pos := mul_nonneg (show 0 ≤ b^2*(2+r)/r by positivity)
    (sub_nonneg.mpr le)
  have diff : 4*(a^2+b^2) -
      ((b*r)^2*1 + 2*(b*r)*(2*a-b*y/r)*y + (2*a-b*y/r)^2*(1-(1-r)^2)) =
      4*(a*(1-r)+b*y)^2+b^2*(2+r)/r*(1-((1-r)^2+y^2)) := by
    field_simp; ring
  linarith [sq_nonneg (a*(1-r)+b*y)]

/-- Dual norm of the exact 2 × 3 force map. Discarding the
    covariance of the two rows would introduce a spurious 1/R. -/
theorem eccentricity_force (f : Vec) :
    dx μ s f^2+dy μ s f^2 ≤ (2*(length f/σ μ s))^2 := by
  apply project
  intro a b unit
  let c := b*R μ s
  let d := 2*a-b*Y μ s/R μ s
  let j := fun i => c*radial s i+d*Z μ s i
  have size : length j ≤ 2 := by
    rw [← sq_le_sq₀ (show 0 ≤ length j from Real.sqrt_nonneg _) (by norm_num),length_sq]
    unfold j c d
    rw [gram,(radial_unit h).1,(radial_unit h).2,show dot (Z μ s) (Z μ s) =
      1-(1-R μ s)^2 by change _ = 1-X μ s^2; linarith [(axes h).1]]
    have one : (1-R μ s)^2+Y μ s^2 ≤ 1 := by
      change X μ s^2+Y μ s^2 ≤ 1
      rw [shape_norm h]; nlinarith [h.shape.bound,h.shape.nonneg]
    apply (disk (R μ s) (Y μ s) a b (Rpos h) one).trans
    rw [unit]; norm_num
  have hj : dot j f = c*dot (radial s) f+d*dot (Z μ s) f := by
    rw [dot,dot,dot,Finset.mul_sum,Finset.mul_sum,← Finset.sum_add_distrib]
    apply Finset.sum_congr rfl
    intro i _
    unfold j; ring
  have hz : dot (Z μ s) f = σ μ s*length s.p*dot s.v f/μ := by
    rw [dot,dot,Finset.mul_sum,Finset.sum_div]
    apply Finset.sum_congr rfl
    intro i _
    unfold Z; ring
  have hp := positive h
  have hr := h.separated
  have hm := h.mass
  have eq : a*dx μ s f+b*dy μ s f = dot j f/σ μ s := by
    rw [hj,hz,radial_dot h]
    unfold c d dx dy k R
    field_simp; ring
  rw [eq,abs_div,abs_of_pos hp,← mul_div_assoc]
  exact div_le_div_of_nonneg_right ((cauchy j f).trans
    (mul_le_mul_of_nonneg_right size (Real.sqrt_nonneg _))) hp.le

end Principles.Orbit

