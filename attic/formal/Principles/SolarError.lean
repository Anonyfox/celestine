import Principles.Sensitivity

/-! Solar error allowance over the full step, including the dependence
    on observer-independent heliocentric velocity. -/
noncomputable section
namespace Principles.Solar
open Control

def uncertainty (μ c d W E B : ℝ) :=
  ((4*(μ/d)+3*W^2)*(2*μ/d^3*E)+(4*(μ/d^2*E)+10*W*B)*(μ/d^2))/c^2

theorem difference (μ c d W E B : ℝ) (p q v u : Vec) (mass : 0 ≤ μ) (hd : 0 < d)
    (dp : d ≤ length p) (dq : d ≤ length q)
    (hv : length v ≤ W) (hu : length u ≤ W)
    (position : length (p-q) ≤ E) (velocity : length (v-u) ≤ B) :
    length (correction μ c p v-correction μ c q u) ≤ uncertainty μ c d W E B := by
  have hp := hd.trans_le dp
  have hq := hd.trans_le dq
  have hw : 0 ≤ W := le_trans (Real.sqrt_nonneg _) hv
  have bound : |μ/length p-μ/length q| ≤ μ/d^2*E := by
    rw [show μ/length p-μ/length q = μ/(length p*length q)*(length q-length p) by
        field_simp,abs_mul,abs_of_nonneg (by positivity : 0 ≤ μ/(length p*length q)),
        abs_sub_comm]
    have low : d^2 ≤ length p*length q := by
      rw [sq]
      exact mul_le_mul dp dq hd.le hp.le
    exact mul_le_mul (div_le_div_of_nonneg_left mass (by positivity) low)
      ((reverse_triangle p q).trans position) (abs_nonneg _) (by positivity)
  have size : length (field μ q) ≤ μ/d^2 := by
    have eq : field μ q = fun i => (-μ/length q^3)*q i := by
      funext i; unfold field; ring
    rw [eq,scaled,abs_div,abs_neg,abs_of_nonneg mass,abs_of_pos (by positivity : 0 < length q^3)]
    apply le_trans _ (div_le_div_of_nonneg_left mass (by positivity)
      (pow_le_pow_left₀ hd.le dq 2))
    apply le_of_eq
    field_simp
  have change := (stability μ p q d hd dp dq).trans
    (mul_le_mul_of_nonneg_left position (by positivity))
  rw [abs_of_nonneg mass] at change
  have vel := change_velocity (μ/length p) (μ/length q) v u (field μ q) W hv hu
  have vv : dot v v ≤ W^2 := by rw [← length_sq]; exact pow_le_pow_left₀ (Real.sqrt_nonneg _) hv 2
  have w : 4*(μ/length p)+3*dot v v ≤ 4*(μ/d)+3*W^2 := by
    linarith [div_le_div_of_nonneg_left mass hd dp]
  have low : 0 ≤ length (field μ p-field μ q) := Real.sqrt_nonneg _
  have f := (spectral (μ/length p) v (field μ p-field μ q) (by positivity)).trans
    (mul_le_mul w change low (by positivity))
  have vlim : 4*|μ/length p-μ/length q|+10*W*length (v-u) ≤ 4*(μ/d^2*E)+10*W*B :=
    add_le_add (mul_le_mul_of_nonneg_left bound (by norm_num))
      (mul_le_mul_of_nonneg_left velocity (by positivity))
  have n : 0 ≤ 4*(μ/d^2*E)+10*W*B := by
    have en : 0 ≤ E := le_trans (Real.sqrt_nonneg _) position
    have bn : 0 ≤ B := le_trans (Real.sqrt_nonneg _) velocity
    positivity
  have g := vel.trans (mul_le_mul vlim size (Real.sqrt_nonneg _) n)
  let a := applyTo (μ/length p) v (field μ p-field μ q)
  let b := applyTo (μ/length p) v (field μ q)-applyTo (μ/length q) u (field μ q)
  have split : correction μ c p v-correction μ c q u = fun k => (-1/c^2)*(a+b) k := by
    have h : dot (field μ p-field μ q) v = dot (field μ p) v-dot (field μ q) v := by
      simp [dot,sub_mul,Finset.sum_sub_distrib]
    rw [formula,formula]
    funext k
    simp only [a,b,applyTo,Pi.sub_apply,Pi.add_apply,h]
    ring
  rw [split,scaled,abs_div,abs_neg,abs_one,abs_of_nonneg (sq_nonneg c),
    one_div,inv_mul_eq_div,uncertainty]
  exact div_le_div_of_nonneg_right ((norm_add a b).trans (add_le_add f g)) (sq_nonneg _)

end Principles.Solar
