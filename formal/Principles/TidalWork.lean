import Principles.Tide
import Principles.Perturbation

/-! Work of a moving Newtonian perturber. All coordinates are relative
    to the central body. The subtraction of its acceleration matters
    both in the potential and in its time derivative. -/
noncomputable section
namespace Principles.Revolution
open Real

def tide (m : ℝ) (p q : Vec) := field m (p-q)+field m q
def potential (m : ℝ) (p q : Vec) := m/length (p-q)-m/length q+dot (field m q) p

def gradient (m : ℝ) (q w : Vec) : Vec := fun i =>
  (-m/length q^3)*(w i-3*(dot q w/length q^2)*q i)

def change (m : ℝ) (p q w : Vec) :=
  dot (gradient m q w) p-dot (tide m p q) w

theorem gradient_rate {q : ℝ → Vec} {w : Vec} {t : ℝ} (m : ℝ)
    (dq : ∀ i, HasDerivAt (fun u => q u i) (w i) t) (pos : 0 < length (q t)) (i : Fin 3) :
    HasDerivAt (fun u => field m (q u) i) (gradient m (q t) w i) t := by
  convert ((dq i).const_mul (-m)).div ((length_rate q w t dq pos).pow 3)
    (pow_ne_zero 3 pos.ne') using 1
  norm_num [gradient]
  field_simp; ring

theorem gradient_bound (m : ℝ) (q w : Vec) (pos : 0 < length q) :
    length (gradient m q w) ≤ 2*|m| /length q^3*length w := by
  let c := -3*(dot q w/length q^2)
  let v : Vec := fun i => 1*w i+c*q i
  have eq : gradient m q w = fun i => (-m/length q^3)*v i := by
    funext i; unfold gradient v c; ring
  have le : length v ≤ 2*length w := by
    rw [← sq_le_sq₀ (show 0 ≤ length _ from sqrt_nonneg _)
      (show 0 ≤ 2*length w from mul_nonneg (by norm_num) (sqrt_nonneg _)),length_sq]
    unfold v
    rw [gram,dot_flip w q,← length_sq,← length_sq]
    unfold c
    have d := pow_le_pow_left₀ (abs_nonneg _) (cauchy q w) 2
    rw [sq_abs,mul_pow] at d
    field_simp
    linarith
  rw [eq,Control.scaled,abs_div,abs_neg,abs_of_pos (pow_pos pos _)]
  exact (mul_le_mul_of_nonneg_left le (by positivity : 0 ≤ |m| / length q^3)).trans
    (by apply le_of_eq; ring)

theorem power {p q : ℝ → Vec} {v w : Vec} {t : ℝ} (m : ℝ)
    (dp : ∀ i, HasDerivAt (fun u => p u i) (v i) t)
    (dq : ∀ i, HasDerivAt (fun u => q u i) (w i) t)
    (pos : 0 < length (q t)) (sep : 0 < length (p t-q t)) :
    HasDerivAt (fun u => potential m (p u) (q u))
      (dot v (tide m (p t) (q t))+change m (p t) (q t) w) t := by
  have rel := Solar.potential (p := fun u => p u-q u) (v := v-w) m
    (fun i => (dp i).sub (dq i)) sep
  have grad := scalar_rate (p := fun u => field m (q u)) (q := p)
    (gradient_rate m dq pos) dp
  convert (rel.sub (Solar.potential m dq pos)).add grad using 1
  unfold change tide
  rw [dot_flip v]
  simp only [dot,Pi.add_apply,Pi.sub_apply,add_mul,mul_sub,Finset.sum_add_distrib,
    Finset.sum_sub_distrib]
  ring

/-- Subtracting the uniform field makes the potential quadratic in
    the target's radius. This identity avoids two nearly equal inverses. -/
theorem potential_form (m : ℝ) (p q : Vec) (d : 0 < length (p-q)) (r : 0 < length q) :
    potential m p q = m/(2*length q^3)*
      ((length (p-q)-length q)^2*(2*length q+length (p-q))/length (p-q)-length p^2) := by
  rw [potential,Solar.work,dot_flip q p]
  field_simp
  linear_combination -m*length (p-q)*(norm2 p q)

theorem potential_range (m : ℝ) (p q : Vec) (mass : 0 ≤ m)
    (d : 0 < length (p-q)) (r : 0 < length q) :
    -(m*length p^2/(2*length q^3)) ≤ potential m p q ∧
    potential m p q ≤ m*length p^2/(length q^2*length (p-q)) := by
  rw [potential_form m p q d r]
  have sq : (length (p-q)-length q)^2 ≤ length p^2 := by
    have le := reverse_triangle (p-q) (-q)
    rw [length_neg,sub_neg_eq_add,sub_add_cancel] at le
    simpa using pow_le_pow_left₀ (abs_nonneg _) le 2
  constructor
  · have h := mul_nonneg (show 0 ≤ m/(2*length q^3) by positivity)
      (show 0 ≤ (length (p-q)-length q)^2*(2*length q+length (p-q))/length (p-q) by positivity)
    rw [mul_sub,show m/(2*length q^3)*length p^2=m*length p^2/(2*length q^3) by ring]
    linarith
  · apply (mul_le_mul_of_nonneg_left (sub_le_sub_right
      (div_le_div_of_nonneg_right (mul_le_mul_of_nonneg_right sq (by positivity : 0 ≤ 2*length q+length (p-q))) d.le)
        (length p^2)) (by positivity : 0 ≤ m/(2*length q^3))).trans
    apply le_of_eq; field_simp; ring

end Principles.Revolution

