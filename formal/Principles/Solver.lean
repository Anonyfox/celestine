import Principles.Kepler

/-! Complexity of the elliptic clock in exact arithmetic. The stopping
    test uses the residual. The a priori bound also supports straight-line
    evaluation for bodies of bounded eccentricity. -/
noncomputable section
namespace Principles.Ellipse
open Set
variable (o : Ellipse)

/-- A tangent to a differentiable convex function lies below its graph.
    The second derivative need only be nonnegative. -/
private theorem support (f g h : ℝ → ℝ)
    (df : ∀ t, HasDerivAt f (g t) t) (dg : ∀ t, HasDerivAt g (h t) t)
    (pos : ∀ t, 0 ≤ h t) (u v : ℝ) :
    g u*(v-u) ≤ f v-f u := by
  have m : Monotone g := monotone_of_deriv_nonneg (fun x => (dg x).differentiableAt) fun t => by
    rw [(dg t).deriv]; apply pos
  have hc : Continuous f := continuous_iff_continuousAt.mpr fun t => (df t).continuousAt
  have hd : Differentiable ℝ f := fun t => (df t).differentiableAt
  rcases le_total u v with uv|vu
  · exact (convex_Icc u v).mul_sub_le_image_sub_of_le_deriv hc.continuousOn
      hd.differentiableOn (fun t ht => by rw [(df t).deriv]; exact m (interior_subset ht).1)
      u (left_mem_Icc.mpr uv) v (right_mem_Icc.mpr uv) uv
  · have := (convex_Icc v u).image_sub_le_mul_sub_of_deriv_le hc.continuousOn
      hd.differentiableOn (C := g u)
      (fun t ht => by rw [(df t).deriv]; exact m (interior_subset ht).2)
      v (left_mem_Icc.mpr vu) u (right_mem_Icc.mpr vu) vu
    linarith

theorem remainder (u v : ℝ) :
    |o.clock v-o.clock u-o.radius u*(v-u)| ≤ o.e/2*(v-u)^2 := by
  have aux (s : ℝ) (h : ∀ x, 0 ≤ o.e+s*o.radial x) :
      (o.e*u+s*o.radius u)*(v-u) ≤
        (o.e/2*v^2+s*o.clock v)-(o.e/2*u^2+s*o.clock u) := by
    refine support (fun t => o.e/2*t^2+s*o.clock t) (fun t => o.e*t+s*o.radius t)
      (fun t => o.e+s*o.radial t) ?_ ?_ h u v
    · intro t
      convert (((hasDerivAt_id' t).pow 2).const_mul (o.e/2)).add
        ((o.clock_rate t).const_mul s) using 1
      norm_num
      ring
    · intro t
      simpa using ((hasDerivAt_id' t).const_mul o.e).add ((o.radius_rate t).const_mul s)
  have a := aux 1 (fun t => by linarith [(abs_le.mp (o.radial_bound t)).1])
  have b := aux (-1) (fun t => by linarith [(abs_le.mp (o.radial_bound t)).2])
  rw [abs_le]
  constructor <;> linarith

def newton (m u : ℝ) := u - (o.clock u-m)/o.radius u
def solve (m : ℝ) : ℕ → ℝ
  | 0 => m-o.y
  | n+1 => o.newton m (solve m n)

theorem starter (m : ℝ) : |o.solve m 0-o.phase m| ≤ o.e := by
  have h := o.solution m
  rw [clock_form] at h
  rw [solve,show m-o.y-o.phase m = -o.radial (o.phase m) by linarith,abs_neg]
  exact o.radial_bound _

theorem quadratic (m u : ℝ) : |o.newton m u-o.phase m| ≤
    o.e/(2*(1-o.e))*|u-o.phase m|^2 := by
  let v := o.phase m
  have hx := o.positive u
  have eq : o.newton m u-v = (o.clock v-o.clock u-o.radius u*(v-u))/o.radius u := by
    unfold newton v
    rw [solution]
    field_simp
    ring
  change |o.newton m u-v| ≤ o.e/(2*(1-o.e))*|u-v|^2
  rw [eq,abs_div,abs_of_pos hx,sq_abs]
  apply (div_le_div_of_nonneg_right (o.remainder u v) hx.le).trans
  have he := o.nonneg
  apply (div_le_div_of_nonneg_left (by positivity) (sub_pos.mpr o.bound) (o.lower u)).trans_eq
  rw [div_mul_eq_div_div]
  ring

/-- Error majorant after k steps for eccentricity at most E. -/
def budget (E : ℚ) : ℕ → ℚ
  | 0 => E
  | k+1 => E/(2*(1-E))*budget E k^2

theorem steps {E : ℚ} (lo : o.e ≤ E) (hi : E < 1) (m : ℝ) (k : ℕ) :
    |o.solve m k-o.phase m| ≤ (budget E k:ℝ) := by
  induction k with
  | zero => exact (o.starter _).trans lo
  | succ k ih =>
    rw [solve,budget]
    push_cast
    apply (o.quadratic _ _).trans
    have e1 : (E:ℝ) < 1 := by exact_mod_cast hi
    have e0 := o.nonneg.trans lo
    have d : 0 < 2*(1-(E:ℝ)) := by linarith
    have d' : 0 < 2*(1-o.e) := by linarith
    have cmp : o.e/(2*(1-o.e)) ≤ (E:ℝ)/(2*(1-E)) :=
      (div_le_div_of_nonneg_right lo d'.le).trans (div_le_div_of_nonneg_left e0 d (by linarith))
    exact mul_le_mul cmp
      (pow_le_pow_left₀ (abs_nonneg _) ih _) (sq_nonneg _) (by positivity)

theorem three_steps (m : ℝ) (h : o.e ≤ 1/16) : |o.solve m 3-o.phase m| ≤ 2/10^20 := by
  have bound : budget (1/16) 3 ≤ 2/10^20 := by decide +kernel
  exact (o.steps (E := 1/16) (by simpa using h) (by norm_num) m 3).trans (by
    have f := (Rat.cast_le (K := ℝ)).mpr bound
    push_cast at f
    exact f)

theorem four_steps (m : ℝ) (h : o.e ≤ 1/4) : |o.solve m 4-o.phase m| ≤ 1/10^20 := by
  have bound : budget (1/4) 4 ≤ 1/10^20 := by decide +kernel
  exact (o.steps (E := 1/4) (by simpa using h) (by norm_num) m 4).trans (by
    have f := (Rat.cast_le (K := ℝ)).mpr bound
    push_cast at f
    exact f)

theorem five_steps (m : ℝ) (h : o.e ≤ 1/2) : |o.solve m 5-o.phase m| ≤ 1/10^18 := by
  have bound : budget (1/2) 5 ≤ 1/10^18 := by decide +kernel
  exact (o.steps (E := 1/2) (by simpa using h) (by norm_num) m 5).trans (by
    have f := (Rat.cast_le (K := ℝ)).mpr bound
    push_cast at f
    exact f)

end Principles.Ellipse
