import Principles.TidalWork

/-! A sharp remainder for a moving exterior source. Differentiating
    the tidal potential in the source coordinate cancels the entire
    linear part of the disturbing field, including the indirect term.
    No series truncation, small ratio, or orientation is assumed. -/
noncomputable section
namespace Principles.Revolution
open Real

def curvature (r d : ℝ) := 1/(r^2*d^2)+2/(r^3*d)

theorem decreasing {r d R D : ℝ} (rp : 0 < R) (dp : 0 < D) (hr : R ≤ r) (hd : D ≤ d) :
    curvature r d ≤ curvature R D := by
  have := rp.trans_le hr
  unfold curvature; gcongr

private theorem majorant {r d D : ℝ} (rp : 0 < r) (dp : 0 < D)
    (small : D ≤ r) (le : D ≤ d) :
    3*(r^2-d^2)/(r^7*d^3) ≤ 2*curvature r D^2 ∧
    3/(4*r^8)+3/(2*r^5*d^3) ≤ curvature r D^2 := by
  have pos := dp.trans_le le
  have cross : 3*(r^2-d^2)/(r^7*d^3) ≤ 3/(r^5*D^3) := by
    calc
      _ ≤ 3*r^2/(r^7*d^3) := by gcongr; nlinarith
      _ = 3/(r^5*d^3) := by field_simp
      _ ≤ _ := by gcongr
  have diag : 3/(4*r^8)+3/(2*r^5*d^3) ≤ 3/(4*r^8)+3/(2*r^5*D^3) := by gcongr
  constructor
  · apply cross.trans
    unfold curvature; field_simp; nlinarith [mul_pos rp dp]
  · apply diag.trans
    unfold curvature; field_simp
    nlinarith [pow_le_pow_left₀ dp.le small 4,show 0 < r^3*D by positivity,
      show 0 < r^2*D^2 by positivity]

-- Write u = |p|² - (d-r)². The squared norm is a quadratic in u.
private theorem identity {d r : ℝ} (dp : 0 < d) (rp : 0 < r) (u : ℝ) :
    (1/d^3-1/r^3)^2*d^2+
      2*(1/d^3-1/r^3)*(3*(r*(r-d)+u/2)/r^5)*(u/2-d*r)+
      (3*(r*(r-d)+u/2)/r^5)^2*r^2 =
    curvature r d^2*((d-r)^2)^2+
      3*(r^2-d^2)/(r^7*d^3)*(d-r)^2*u+
      (3/(4*r^8)+3/(2*r^5*d^3))*u^2 := by
  unfold curvature; field_simp; ring

def remainder (p q : Vec) : Vec := fun i =>
  (1/length (p-q)^3-1/length q^3)*(p-q) i+(3*dot p q/length q^5)*q i

theorem remainder_bound {p q : Vec} {D : ℝ} (pos : 0 < D)
    (small : D ≤ length q) (le : D ≤ length (p-q)) :
    length (remainder p q) ≤ curvature (length q) D*length p^2 := by
  let d := length (p-q)
  let r := length q
  let u := length p^2-(d-r)^2
  have rp : 0 < r := pos.trans_le small
  have dp : 0 < d := pos.trans_le le
  have up : 0 ≤ u := by
    have h := reverse_triangle (p-q) (-q)
    rw [length_neg,sub_neg_eq_add,sub_add_cancel] at h
    exact sub_nonneg.mpr (by simpa using pow_le_pow_left₀ (abs_nonneg _) h 2)
  have pq : dot p q = r*(r-d)+u/2 := by
    unfold u d r; linarith [norm2 p q]
  have dq : dot (p-q) q = u/2-d*r := by
    have e : dot (p-q) q = dot p q-dot q q := by
      simp only [dot,Pi.sub_apply,sub_mul,Finset.sum_sub_distrib]
    rw [e,pq,← length_sq]; change _-r^2 = _; ring
  have g : 0 < curvature r D := by unfold curvature; positivity
  have gd : 0 < curvature r d := by unfold curvature; positivity
  have mono := decreasing rp pos le_rfl le
  obtain ⟨cross,diag⟩ := majorant rp pos small le
  rw [← sq_le_sq₀ (show 0 ≤ length _ from sqrt_nonneg _) (mul_nonneg g.le (sq_nonneg _)),
    length_sq (remainder p q)]
  unfold remainder
  rw [gram,dq,pq,← length_sq,← length_sq]
  rw [show 3*(r*(r-d)+u/2)/length q^5=3*(r*(r-d)+u/2)/r^5 by rfl,
    identity dp rp u]
  have sq : length p^2 = (d-r)^2+u := by unfold u; ring
  rw [sq]
  apply (add_le_add (add_le_add
    (mul_le_mul_of_nonneg_right (pow_le_pow_left₀ gd.le mono 2) (sq_nonneg _))
    (mul_le_mul_of_nonneg_right (mul_le_mul_of_nonneg_right cross (sq_nonneg _)) up))
    (mul_le_mul_of_nonneg_right diag (sq_nonneg u))).trans
  exact le_of_eq (by ring)

theorem factored (m : ℝ) (p q w : Vec) (rp : 0 < length q) (dp : 0 < length (p-q)) :
    change m p q w = m*dot (remainder p q) w := by
  have grad : dot (gradient m q w) p =
      -m/length q^3*(dot w p-3*(dot q w/length q^2)*dot q p) := by
    simp only [gradient,dot,Finset.mul_sum,← Finset.sum_sub_distrib]
    apply Finset.sum_congr rfl
    intro i _; ring
  have identity : -m/length q^3*(dot w p-3*(dot q w/length q^2)*dot q p) =
      -m/length q^3*dot p w + m*(3*dot p q/length q^5)*dot q w := by
    rw [dot_flip q p,dot_flip w p]; ring
  rw [change,grad,identity]
  unfold remainder
  generalize 3*dot p q/length q^5 = B
  simp only [dot,tide,field,Pi.add_apply,Pi.sub_apply,Finset.mul_sum,
    ← Finset.sum_add_distrib,← Finset.sum_sub_distrib]
  apply Finset.sum_congr rfl
  intro i _
  field_simp; ring

theorem quadratic {m D : ℝ} {p q : Vec} (w : Vec) (mass : 0 ≤ m)
    (pos : 0 < D) (small : D ≤ length q) (le : D ≤ length (p-q)) :
    |change m p q w| ≤ m*(curvature (length q) D*length p^2*length w) := by
  rw [factored _ _ _ _ (pos.trans_le small) (pos.trans_le le),abs_mul,abs_of_nonneg mass]
  exact mul_le_mul_of_nonneg_left ((cauchy ..).trans
    (mul_le_mul_of_nonneg_right (remainder_bound pos small le) (sqrt_nonneg _))) mass

end Principles.Revolution


