import Principles.Solver

/-! Cubic refinement from the same trigonometric pair as Newton.
    Bounds here concern exact real arithmetic on the reduced phase. -/
noncomputable section
namespace Principles.Ellipse
open Real Set
variable (o : Ellipse)

theorem upper (t : ℝ) : o.radius t ≤ 1+o.e := by
  nlinarith [o.norm_identity t,sq_nonneg (o.radial t),o.nonneg]

theorem radius_remainder (u v : ℝ) :
    |o.radius v-o.radius u-o.radial u*(v-u)| ≤ o.e/2*(v-u)^2 := by
  have h := o.remainder (u+π/2) (v+π/2)
  rw [add_sub_add_right_eq_sub] at h
  convert h using 2
  unfold clock radius radial
  rw [sin_add_pi_div_two,sin_add_pi_div_two,cos_add_pi_div_two,cos_add_pi_div_two]
  ring

theorem cubic_remainder (u v : ℝ) :
    |o.clock v-o.clock u-o.radius u*(v-u)-o.radial u/2*(v-u)^2| ≤ o.e/2*|v-u|^3 := by
  let f := fun t => o.clock t-o.radius u*(t-u)-o.radial u/2*(t-u)^2
  let g := fun t => o.radius t-o.radius u-o.radial u*(t-u)
  have df (x : ℝ) : HasDerivAt f (g x) x := by
    let d := (hasDerivAt_id' x).sub_const u
    unfold f g
    convert ((o.clock_rate x).sub (d.const_mul (o.radius u))).sub
      ((d.pow 2).const_mul (o.radial u/2)) using 1
    norm_num
    ring
  let s := Icc (min u v) (max u v)
  have small (x : ℝ) (hx : x ∈ s) : ‖g x‖ ≤ o.e/2*|v-u|^2 := by
    rw [Real.norm_eq_abs]
    have h : |x-u| ≤ |v-u| := by
      obtain ⟨hl,hu⟩ := hx
      rcases le_total u v with a|a
      · rw [min_eq_left a] at hl
        rw [max_eq_right a] at hu
        rw [abs_of_nonneg (sub_nonneg.mpr hl),abs_of_nonneg (sub_nonneg.mpr a)]
        linarith
      · rw [min_eq_right a] at hl
        rw [max_eq_left a] at hu
        rw [abs_of_nonpos (sub_nonpos.mpr hu),abs_of_nonpos (sub_nonpos.mpr a)]
        linarith
    have hh := pow_le_pow_left₀ (abs_nonneg _) h 2
    rw [sq_abs] at hh
    exact (o.radius_remainder u x).trans
      (mul_le_mul_of_nonneg_left hh (div_nonneg o.nonneg (by norm_num)))
  have b := (convex_Icc (min u v) (max u v)).norm_image_sub_le_of_norm_hasDerivWithin_le
    (fun x _ => (df x).hasDerivWithinAt) small
    (show u ∈ s from ⟨min_le_left ..,le_max_left ..⟩)
    (show v ∈ s from ⟨min_le_right ..,le_max_right ..⟩)
  rw [Real.norm_eq_abs,Real.norm_eq_abs] at b
  rw [show o.clock v-o.clock u-o.radius u*(v-u)-o.radial u/2*(v-u)^2 =
    f v-f u by unfold f; ring, pow_succ _ 2,← mul_assoc]
  exact b

def halley (m u : ℝ) :=
  let z := m-o.clock u
  let r := o.radius u
  u+z*r/(r^2+o.radial u*z/2)

/-- A single division, eliminating the separately evaluated second
    derivative and keeping the residual small after turn reduction. -/
theorem reuse (m u : ℝ) :
    let a := (1-o.x)*sin u+o.y*cos u
    let r := 1-(1-o.x)*cos u+o.y*sin u
    let z := (m-o.y)-u+a
    o.halley m u = u+z*r/(r*r+a*z/2) := by
  intro a r z
  have h : m-o.clock u = z := by unfold z a clock; ring
  unfold halley
  rw [h]
  simp [sq,a,r,radial,radius]

private theorem ratio (D A z d E H K : ℝ) (lo : 0 ≤ E) (hi : E < 1)
    (near : |d| ≤ H) (low : 1-E ≤ D) (high : D ≤ 1+E) (slope : |A| ≤ E)
    (first : |z-D*d| ≤ E/2*d^2) (second : |z-D*d-A/2*d^2| ≤ E/2*|d|^3)
    (factor : 0 ≤ K)
    (ok : (1+E)*(E/2)+E^2/4 ≤ K*((1-E)^2-E*((1+E)*H+E/2*H^2)/2))
    (safe : 0 < (1-E)^2-E*((1+E)*H+E/2*H^2)/2) :
    |z*D/(D^2+A*z/2)-d| ≤ K*|d|^3 := by
  have dp : 0 < D := by linarith
  have hp := (abs_nonneg d).trans near
  have zz : |z| ≤ (1+E)*H+E/2*H^2 := by
    have a := abs_add_le (D*d) (z-D*d)
    rw [add_sub_cancel,abs_mul,abs_of_pos dp] at a
    have p := pow_le_pow_left₀ (abs_nonneg _) near 2
    rw [sq_abs] at p
    exact a.trans (add_le_add (mul_le_mul high near (abs_nonneg _) (by positivity))
      (first.trans (mul_le_mul_of_nonneg_left p (by positivity))))
  have lower : (1-E)^2-E*((1+E)*H+E/2*H^2)/2 ≤ D^2+A*z/2 := by
    have h := mul_le_mul slope zz (abs_nonneg _) lo
    rw [← abs_mul] at h
    linarith [neg_le_abs (A*z),pow_le_pow_left₀ (by linarith) low 2]
  have pos := safe.trans_le lower
  rw [div_sub' pos.ne',abs_div,abs_of_pos pos,div_le_iff₀ pos]
  have eq : z*D-(D^2+A*z/2)*d = D*(z-D*d-A/2*d^2)-A*d/2*(z-D*d) := by ring
  rw [eq]
  apply (abs_sub ..).trans
  rw [abs_mul,abs_of_pos dp,abs_mul,abs_div,abs_mul,abs_of_pos (by norm_num : (0:ℝ) < 2)]
  have left := mul_le_mul high second (abs_nonneg _) (by positivity)
  have right := mul_le_mul (div_le_div_of_nonneg_right
    (mul_le_mul_of_nonneg_right slope (abs_nonneg d)) (by norm_num : (0:ℝ) ≤ 2))
    first (abs_nonneg _) (by positivity)
  apply (add_le_add left right).trans
  have main := mul_le_mul_of_nonneg_right
    (ok.trans (mul_le_mul_of_nonneg_left lower factor)) (show (0:ℝ) ≤ |d|^3 by positivity)
  rw [← sq_abs d]
  linarith

theorem cubic (m u E H K : ℝ) (ecc : o.e ≤ E) (hi : E < 1)
    (near : |u-o.phase m| ≤ H) (factor : 0 ≤ K)
    (ok : (1+E)*(E/2)+E^2/4 ≤ K*((1-E)^2-E*((1+E)*H+E/2*H^2)/2))
    (safe : 0 < (1-E)^2-E*((1+E)*H+E/2*H^2)/2) :
    |o.halley m u-o.phase m| ≤ K*|u-o.phase m|^3 := by
  have a := o.remainder u (o.phase m)
  have b := o.cubic_remainder u (o.phase m)
  rw [o.solution] at a b
  rw [abs_sub_comm] at near
  have h := ratio (o.radius u) (o.radial u) (m-o.clock u) (o.phase m-u) E H K
    (o.nonneg.trans ecc) hi near (by linarith [o.lower u]) (by linarith [o.upper u])
    ((o.radial_bound u).trans ecc)
    (a.trans (mul_le_mul_of_nonneg_right (by linarith) (sq_nonneg _)))
    (b.trans (mul_le_mul_of_nonneg_right (by linarith) (by positivity))) factor ok safe
  rw [abs_sub_comm u (o.phase m)]
  unfold halley
  convert h using 2
  ring

def refine3 (m u : ℝ) := o.halley m (o.halley m (o.halley m u))

private theorem three (m u H K : ℝ) (hp : 0 ≤ H) (kp : 0 ≤ K)
    (small : K*H^3 ≤ H) (start : |u-o.phase m| ≤ H)
    (step : ∀ x, |x-o.phase m| ≤ H → |o.halley m x-o.phase m| ≤ K*|x-o.phase m|^3) :
    |o.refine3 m u-o.phase m| ≤ K*(K*(K*H^3)^3)^3 := by
  have inc {x y : ℝ} (h : x ≤ y) (a : 0 ≤ x) : K*x^3 ≤ K*y^3 :=
    mul_le_mul_of_nonneg_left (pow_le_pow_left₀ a h _) kp
  have h1 := (step _ start).trans (inc start (abs_nonneg _))
  have h2 := (step _ (h1.trans small)).trans (inc h1 (abs_nonneg _))
  have le := (inc small (by positivity)).trans small
  exact (step _ (h2.trans le)).trans (inc h2 (abs_nonneg _))

/-- Three shared sine/cosine evaluations for the solve, then evaluate
    the final state. The proof holds for every mean phase including zero. -/
theorem fast_low (m : ℝ) (h : o.e ≤ 1/4) :
    |o.refine3 m (m-o.y)-o.phase m| ≤ 35/10^24 := by
  apply (o.three m (m-o.y) (1/4) (1/3) (by norm_num) (by norm_num) (by norm_num)
    ((o.starter m).trans h) (fun u close => o.cubic m u (1/4) (1/4) (1/3) h
      (by norm_num) close (by norm_num) (by norm_num) (by norm_num))).trans
  norm_num

/-- For larger eccentricities a single initial Newton step suffices
    to enter the higher-order region. -/
theorem fast_medium (m : ℝ) (h : o.e ≤ 1/2) :
    |o.refine3 m (o.solve m 1)-o.phase m| ≤ 16/10^21 := by
  have hn : |o.solve m 1-o.phase m| ≤ 1/8 := by
    apply (o.steps (E := 1/2) (by simpa using h) (by norm_num) m 1).trans
    norm_num [budget]
  apply (o.three m (o.solve m 1) (1/8) (9/4) (by norm_num) (by norm_num) (by norm_num)
    hn (fun u close => o.cubic m u (1/2) (1/8) (9/4) h (by norm_num) close
      (by norm_num) (by norm_num) (by norm_num))).trans
  norm_num

/-- For nearly circular seeds two cubic updates suffice. -/
theorem fast_small (m : ℝ) (h : o.e ≤ 1/16) :
    |o.halley m (o.halley m (m-o.y))-o.phase m| ≤ 4/10^17 := by
  have step (x : ℝ) (near : |x-o.phase m| ≤ 1/16) :=
    o.cubic m x (1/16) (1/16) (1/25) h (by norm_num) near
      (by norm_num) (by norm_num) (by norm_num)
  have first : |m-o.y-o.phase m| ≤ 1/16 := (o.starter m).trans h
  have a := (step _ first).trans (mul_le_mul_of_nonneg_left
    (pow_le_pow_left₀ (abs_nonneg _) first 3) (by norm_num))
  apply (step _ (a.trans (by norm_num))).trans
  apply (mul_le_mul_of_nonneg_left (pow_le_pow_left₀ (abs_nonneg _) a 3)
    (by norm_num : (0:ℝ) ≤ 1/25)).trans
  norm_num

end Principles.Ellipse
