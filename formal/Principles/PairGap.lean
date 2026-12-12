import Principles.RadialComparison

/-! Pairwise separation without enclosing either orbit in a ball.
    The central acceleration may be large. Its inward differential
    has a one-sided bound that uses only the two heliocentric radii. -/
noncomputable section
namespace Principles.Revolution
open Real Set

theorem central (M : ℝ) (p q : Vec) {K : ℝ} (mass : 0 ≤ M)
    (rp : 0 < length p) (rq : 0 < length q)
    (hp : M/length p^3 ≤ K) (hq : M/length q^3 ≤ K) :
    -K*length (p-q)^2 ≤ dot (p-q) (field M p-field M q) := by
  let c := M/length p^3
  let d := M/length q^3
  have monotone : 0 ≤ (d-c)*(length p^2-length q^2) := by
    rcases le_total (length p) (length q) with l|l
    · exact mul_nonneg_of_nonpos_of_nonpos
        (sub_nonpos.mpr (div_le_div_of_nonneg_left mass (pow_pos rp _) (pow_le_pow_left₀ rp.le l 3)))
        (sub_nonpos.mpr (pow_le_pow_left₀ rp.le l 2))
    · exact mul_nonneg (sub_nonneg.mpr (div_le_div_of_nonneg_left mass (pow_pos rq _)
        (pow_le_pow_left₀ rq.le l 3))) (sub_nonneg.mpr (pow_le_pow_left₀ rq.le l 2))
  have eq : dot (p-q) (field M p-field M q) =
      -c*dot p p+(c+d)*dot p q-d*dot q q := by
    simp only [dot,Finset.mul_sum,← Finset.sum_add_distrib,← Finset.sum_sub_distrib]
    apply Finset.sum_congr rfl
    intro i _
    simp only [Pi.sub_apply,field,c,d]
    ring
  rw [eq,← length_sq,← length_sq]
  have low := mul_nonneg (sub_nonneg.mpr (show c+d ≤ 2*K by unfold c d; linarith))
    (sq_nonneg (length (p-q)))
  rw [norm2] at low ⊢
  linarith

def radialSpeed (p v : Vec) := dot p v/length p

theorem radial_acceleration {p v : ℝ → Vec} {g : Vec} {t K A : ℝ}
    (dp : ∀ i, HasDerivAt (fun u => p u i) (v t i) t)
    (dv : ∀ i, HasDerivAt (fun u => v u i) (g i) t) (pos : 0 < length (p t))
    (le : -K*length (p t)^2-A*length (p t) ≤ dot (p t) g) :
    ∃ a, HasDerivAt (fun u => radialSpeed (p u) (v u)) a t ∧ -K*length (p t)-A ≤ a := by
  have d := (scalar_rate dp dv).div (length_rate p (v t) t dp pos) pos.ne'
  refine ⟨_,d,?_⟩
  have c := pow_le_pow_left₀ (abs_nonneg _) (cauchy (p t) (v t)) 2
  rw [sq_abs,mul_pow,length_sq (v t)] at c
  field_simp
  linarith [mul_le_mul_of_nonneg_right le (sq_nonneg (length (p t)))]

theorem inward (p q f g : Vec) {K M A : ℝ} (mass : 0 ≤ M)
    (rp : 0 < length p) (rq : 0 < length q)
    (hp : M/length p^3 ≤ K) (hq : M/length q^3 ≤ K) (le : length f+length g ≤ A) :
    -K*length (p-q)^2-A*length (p-q) ≤ dot (p-q) ((field M p+f)-(field M q+g)) := by
  have eq : dot (p-q) ((field M p+f)-(field M q+g)) =
      dot (p-q) (field M p-field M q)+dot (p-q) (f-g) := by
    rw [add_sub_add_comm]
    simp only [dot,Pi.add_apply,mul_add,Finset.sum_add_distrib]
  rw [eq]
  have b := (cauchy (p-q) (f-g)).trans
    (mul_le_mul_of_nonneg_left ((triangle f g).trans le) (sqrt_nonneg _))
  linarith [central M p q mass rp rq hp hq,(abs_le.mp b).1]

def Gap (H K A d : ℝ) (p : Vec) (z : ℝ) :=
  K*H^2 < 2 ∧ length p*(1-K*H^2/2)-|z| / length p * H-A*H^2/2 > d

theorem separated {a b K A H d z : ℝ} {p v : ℝ → Vec}
    (small : |b-a| ≤ H) (kp : 0 ≤ K) (ap : 0 ≤ A) (gap : Gap H K A d (p a) z)
    (pay : -|z| * |b-a| ≤ dot (p a) (v a)*(b-a))
    (hyp : ∀ t ∈ uIcc a b, 0 < length (p t) ∧
        (∀ i, HasDerivAt (fun u => p u i) (v t i) t) ∧
        ∃ g : Vec, (∀ i, HasDerivAt (fun u => v u i) (g i) t) ∧
          -K*length (p t)^2-A*length (p t) ≤ dot (p t) g) :
    d < length (p b) := by
  have sq := pow_le_pow_left₀ (abs_nonneg _) small 2
  rw [sq_abs] at sq
  have le := mul_le_mul_of_nonneg_left sq kp
  have pos := (hyp a left_mem_uIcc).1
  have vn : 0 ≤ |z| /length (p a) := by positivity
  have sign : -(|z| /length (p a))*|b-a| ≤ radialSpeed (p a) (v a)*(b-a) := by
    unfold radialSpeed; field_simp; linarith
  apply lt_of_lt_of_le _ (parabola (r := fun t => length (p t)) (v := fun t => radialSpeed (p t) (v t))
    kp ap vn sign (le.trans_lt gap.1) (fun t ht => by
      obtain ⟨pos,dp,g,dv,low⟩ := hyp t ht
      exact ⟨pos,length_rate p (v t) t dp pos,radial_acceleration dp dv pos low⟩))
  have rp : 0 ≤ length (p a) := sqrt_nonneg _
  dsimp only
  linarith [gap.2,mul_le_mul_of_nonneg_left le rp,mul_le_mul_of_nonneg_left sq ap,
    mul_le_mul_of_nonneg_left small vn]

end Principles.Revolution

