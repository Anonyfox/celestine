import Principles.LightTime

/-! A sharp Lipschitz bound in physical distance. Only the two endpoints
    need clear the exclusion radius, even if the chord crosses the Sun. -/
noncomputable section
namespace Principles

theorem norm2 (p q : Vec) :
    length (p-q)^2 = length p^2+length q^2-2*dot p q := by
  rw [length_sq,length_sq,length_sq]
  simp only [dot,Finset.mul_sum,← Finset.sum_add_distrib,← Finset.sum_sub_distrib,Pi.sub_apply]
  apply Finset.sum_congr rfl
  intro i _
  ring

theorem triangle (p q : Vec) : length (p-q) ≤ length p+length q := by
  have hp : 0 ≤ length p := Real.sqrt_nonneg _
  have hq : 0 ≤ length q := Real.sqrt_nonneg _
  nlinarith [norm2 p q,(abs_le.mp (cauchy p q)).1]

theorem separation (μ : ℝ) (p q : Vec) (hp : 0 < length p) (hq : 0 < length q) :
    let a := length p
    let b := length q
    length (field μ p-field μ q)^2 = μ^2*(
      ((a-b)*(a+b)/(a^2*b^2))^2 + (length (p-q)^2-(a-b)^2)/(a^3*b^3)) := by
  intro a b
  rw [norm2,norm2]
  have eq (u v : Vec) :
      dot (field μ u) (field μ v) = μ^2*dot u v/(length u^3*length v^3) := by
    unfold dot field
    simp only [div_eq_mul_inv,Finset.mul_sum,Finset.sum_mul,mul_inv]
    apply Finset.sum_congr rfl
    intro i _
    ring
  rw [length_sq,length_sq,eq,eq,eq,← length_sq,← length_sq]
  unfold a b
  field_simp
  ring

theorem stability (μ : ℝ) (p q : Vec) (d : ℝ) (hd : 0 < d)
    (hp : d ≤ length p) (hq : d ≤ length q) :
    length (field μ p-field μ q) ≤ 2*|μ|/d^3*length (p-q) := by
  have pos := hd.trans_le hp
  have pos' := hd.trans_le hq
  let a := length p
  let b := length q
  have h : (a+b)/(a^2*b^2) ≤ 2/d^3 := by
    have e : d^3 ≤ a*b^2 :=
      (show d^3 = d*d^2 by ring).le.trans
        (mul_le_mul hp (pow_le_pow_left₀ hd.le hq 2) (sq_nonneg _) pos.le)
    have f : d^3 ≤ b*a^2 :=
      (show d^3 = d*d^2 by ring).le.trans
        (mul_le_mul hq (pow_le_pow_left₀ hd.le hp 2) (sq_nonneg _) pos'.le)
    change 0 < a at pos
    change 0 < b at pos'
    field_simp
    linarith [mul_le_mul_of_nonneg_left e pos.le,mul_le_mul_of_nonneg_left f pos'.le]
  have bound : 1/(a^3*b^3) ≤ (2/d^3)^2 := by
    have z := mul_le_mul (pow_le_pow_left₀ hd.le hp 3) (pow_le_pow_left₀ hd.le hq 3)
      (by positivity) (by positivity)
    change 0 < a at pos
    change 0 < b at pos'
    change d^3*d^3 ≤ a^3*b^3 at z
    field_simp
    nlinarith [show 0 < a^3*b^3 by positivity]
  have part : 0 ≤ length (p-q)^2-(a-b)^2 := by
    have r := pow_le_pow_left₀ (abs_nonneg _) (reverse_triangle p q) 2
    rw [sq_abs] at r
    exact sub_nonneg.mpr r
  have ne : 0 ≤ length (p-q) := Real.sqrt_nonneg _
  have sq : length (field μ p-field μ q)^2 ≤ (2*|μ|/d^3*length (p-q))^2 := by
    rw [separation μ p q pos pos']
    change 0 < a at pos
    change 0 < b at pos'
    have h₁ := mul_le_mul_of_nonneg_left (pow_le_pow_left₀ (by positivity) h 2) (sq_nonneg (a-b))
    have h₂ := mul_le_mul_of_nonneg_left bound part
    rw [show (2*|μ|/d^3*length (p-q))^2 = μ^2*((2/d^3)^2*length (p-q)^2) by
      rw [mul_pow,div_pow,mul_pow,sq_abs]; ring]
    apply mul_le_mul_of_nonneg_left _ (sq_nonneg _)
    change ((a-b)*(a+b)/(a^2*b^2))^2 + _ ≤ _
    rw [mul_div_assoc,mul_pow,div_eq_mul_one_div (length (p-q)^2-(a-b)^2)]
    linarith
  nlinarith [show 0 ≤ 2*|μ|/d^3*length (p-q) by positivity]

end Principles
