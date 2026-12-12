import Principles.TidalWork
import Principles.CertifiedDrift

/-! The secular part of the mean anomaly is the integral of a
    difference of mean motions. Separate endpoint changes of a
    potential from genuine time dependence of the disturbing field. -/
noncomputable section
namespace Principles.Orbit.Arc
open Real Set Transport

variable {μ a b : ℝ} {s : ℝ → State} {f : ℝ → Vec} (h : Arc μ s f a b)
  {U : ℝ → ℝ} {B : ℝ}
  (source : ∀ t ∈ uIcc a b, ∃ d,
    HasDerivAt U (dot (s t).v (f t)+d) t ∧ |d| ≤ B)
include h source

theorem balance :
    |(σ μ (s b)^2-σ μ (s a)^2)+2*(U b-U a)| ≤ 2*B*|b-a| := by
  let G := fun t => σ μ (s t)^2+2*U t
  rw [show (σ μ (s b)^2-σ μ (s a)^2)+2*(U b-U a) = G b-G a by unfold G; ring]
  apply estimate
  intro t ht
  obtain ⟨d,du,small⟩ := source t ht
  have pos := positive (h t ht).bound
  refine ⟨2*d,?_,by rw [abs_mul,abs_of_pos (by norm_num : (0:ℝ)<2)]; linarith⟩
  convert ((h t ht).scale_rate.pow 2).add (du.const_mul 2) using 1
  norm_num [k]
  field_simp
  ring

/-- Returning to the same potential cancels the endpoint term.
    A moving source can still exchange energy with the target. -/
theorem return_energy (same : U b = U a) :
    |σ μ (s b)^2-σ μ (s a)^2| ≤ 2*B*|b-a| := by
  simpa only [same,sub_self,mul_zero,add_zero] using h.balance source

theorem energy_drift :
    |σ μ (s b)^2-σ μ (s a)^2| ≤ 2*(|U b-U a|+B*|b-a|) := by
  have t := abs_sub (σ μ (s b)^2-σ μ (s a)^2+2*(U b-U a)) (2*(U b-U a))
  rw [add_sub_cancel_right,abs_mul,abs_of_pos (by norm_num : (0:ℝ)<2)] at t
  linarith [h.balance source]

omit h source in
theorem cubes {x y S : ℝ} (px : 0 < x) (py : 0 < y) (hx : x ≤ S) (hy : y ≤ S) :
    |x^3-y^3| ≤ 3*S/2*|x^2-y^2| := by
  rw [show x^3-y^3=(x^2+x*y+y^2)*(x-y) by ring,show x^2-y^2=(x+y)*(x-y) by ring,
    abs_mul,abs_mul,abs_of_pos (by positivity : 0 < x^2+x*y+y^2),
    abs_of_pos (by positivity : 0 < x+y),← mul_assoc]
  apply mul_le_mul_of_nonneg_right _ (abs_nonneg _)
  linarith [mul_le_mul_of_nonneg_right hx px.le,mul_le_mul_of_nonneg_right hy py.le,
    mul_le_mul_of_nonneg_right hx py.le,mul_le_mul_of_nonneg_right hy px.le]

variable {S W : ℝ} (scale : ∀ t ∈ uIcc a b, σ μ (s t) ≤ S)
  (swing : ∀ t ∈ uIcc a b, |U t-U a| ≤ W)
include scale swing

theorem mean_shift :
    |mean μ (s b)-mean μ (s a)| ≤ 3*S/μ*(W+B*|b-a|) := by
  have pos := (positive h.start).trans_le (scale a left_mem_uIcc)
  have mass := h.start.mass
  rw [mean,mean,← sub_div,abs_div,abs_of_pos mass]
  have e := (cubes (positive h.finish) (positive h.start) (scale b right_mem_uIcc)
    (scale a left_mem_uIcc)).trans (mul_le_mul_of_nonneg_left (h.energy_drift source)
      (by positivity))
  rw [div_mul_eq_mul_div,div_le_div_iff_of_pos_right mass]
  linarith [mul_le_mul_of_nonneg_left (swing b right_mem_uIcc) pos.le]

variable {r : Rates} (bound : ∀ t ∈ uIcc a b, r.Covers μ (s t) (f t))
  {θ : ℝ → ℝ} (rate : ∀ t ∈ uIcc a b, HasDerivAt θ (omega μ (s t)) t)
include bound rate

/-- Holds for every subarc, without replacing an actual planetary
    revolution by a closed Kepler ellipse. -/
theorem averaged_phase :
    |θ b-θ a-h.start.shape.phase (mean μ (s a)*(b-a))| ≤
      ((3*S/μ*W+2*r.shape)*|b-a|+3*S/μ*B/2*(b-a)^2)/(1-h.start.shape.e) := by
  let n := mean μ (s a)
  let F := fun t => θ t-Y μ (s t)-n*t
  have sec : |F b-F a| ≤ (3*S/μ*W+r.shape)*|b-a|+(3*S/μ*B+0)/2*(b-a)^2 := by
    apply affine
    intro t ht
    have d := h t ht
    refine ⟨mean μ (s t)-n-dy μ (s t) (f t),?_,?_⟩
    · convert ((rate t ht).sub d.shape_rates.2).sub ((hasDerivAt_id' t).const_mul n) using 1
      linarith [d.clock_rate.2]
    · have sub := uIcc_subset_uIcc_left ht
      have arc : Arc μ s f a t := fun v hv => h v (sub hv)
      have le := arc.mean_shift (B := B) (U := U) (S := S) (W := W)
        (fun u hu => source u (sub hu)) (fun u hu => scale u (sub hu))
        (fun u hu => swing u (sub hu))
      have sy := (sides (bound t ht).shape r.shape0 0).2
      simp only [right,sin_zero,cos_zero,mul_zero,mul_one,zero_add] at sy
      unfold n
      apply (abs_sub ..).trans
      linarith
  have sh := h.shape rate r.shape0 (fun t ht => (bound t ht).shape)
  have y := (sides sh (mul_nonneg r.shape0 (abs_nonneg _)) 0).2
  simp only [right,sin_zero,cos_zero,mul_zero,mul_one,zero_add] at y
  apply (h.start.shape.residual _ _).trans
  apply div_le_div_of_nonneg_right _ (sub_pos.mpr h.start.shape.bound).le
  rw [Ellipse.clock_form]
  unfold Ellipse.radial
  rw [← (match_clock h.start).2.1,← (match_clock h.start).2.2]
  unfold F n at sec
  unfold X at y
  apply abs_le.mpr
  constructor <;> linarith [(abs_le.mp sec).1,(abs_le.mp sec).2,(abs_le.mp y).1,(abs_le.mp y).2]

end Principles.Orbit.Arc
