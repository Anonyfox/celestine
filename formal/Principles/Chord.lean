import Principles.Transport
import Principles.Remainder

/-! A coordinate whose derivative shares the oscillator's leading
    term has smaller short-step error. Retain the chord, instead of
    bounding its two endpoint terms separately. -/
noncomputable section
namespace Principles.Transport
open Real Set

private theorem ordered {a b L R K : ℝ} {F : ℝ → ℝ} (ab : a < b)
    (h : ∀ t ∈ uIcc a b, ∃ d, HasDerivAt F d t ∧ |d| ≤ K+L*|t-a|+R*|b-t|) :
    |F b-F a| ≤ K*|b-a|+(L+R)/2*(b-a)^2 := by
  let G := fun t => K*t+L/2*(t-a)^2-R/2*(b-t)^2
  let g := fun t => K+L*(t-a)+R*(b-t)
  have dg (t : ℝ) : HasDerivAt G (g t) t := by
    have d := hasDerivAt_id' t
    convert ((d.const_mul K).add (((d.sub_const a).pow 2).const_mul (L/2))).sub
      (((d.const_sub b).pow 2).const_mul (R/2)) using 1
    norm_num [g]
    ring
  have cmp (H : ℝ → ℝ)
      (dH : ∀ t ∈ uIcc a b, ∃ d, HasDerivAt H d t ∧ 0 ≤ d) : H a ≤ H b := by
    choose! d hd low using dH
    obtain ⟨t,ht,_,eq⟩ := Taylor.witness (G := fun t => t) (e := fun _ => 1)
      ab.ne hd (fun t _ => hasDerivAt_id' t)
    linarith [mul_nonneg (sub_nonneg.mpr ab.le) (low t ht)]
  have step (t : ℝ) (ht : t ∈ uIcc a b) : ∃ d, HasDerivAt F d t ∧ |d| ≤ g t := by
    obtain ⟨d,hf,le⟩ := h t ht
    rw [uIcc_of_le ab.le] at ht
    rw [abs_of_nonneg (sub_nonneg.mpr ht.1),abs_of_nonneg (sub_nonneg.mpr ht.2)] at le
    exact ⟨_,hf,le⟩
  have l := cmp (fun t => G t+F t) fun t ht => by
    obtain ⟨d,hd,le⟩ := step t ht
    exact ⟨_,(dg t).add hd,by linarith [(abs_le.mp le).1]⟩
  have r := cmp (fun t => G t-F t) fun t ht => by
    obtain ⟨d,hd,le⟩ := step t ht
    exact ⟨_,(dg t).sub hd,by linarith [(abs_le.mp le).2]⟩
  rw [abs_of_pos (sub_pos.mpr ab)]
  unfold G at l r
  exact abs_le.mpr ⟨by linarith,by linarith⟩

theorem affine {a b L R K : ℝ} {F : ℝ → ℝ}
    (h : ∀ t ∈ uIcc a b, ∃ d, HasDerivAt F d t ∧ |d| ≤ K+L*|t-a|+R*|b-t|) :
    |F b-F a| ≤ K*|b-a|+(L+R)/2*(b-a)^2 := by
  rcases lt_trichotomy a b with l|e|r
  · exact ordered l h
  · simp [e]
  · rw [abs_sub_comm,abs_sub_comm b a,add_comm L R,← neg_sq (b-a),neg_sub]
    apply ordered r
    intro t ht
    rw [uIcc_comm] at ht
    obtain ⟨d,hf,le⟩ := h t ht
    exact ⟨_,hf,by rw [abs_sub_comm t b,abs_sub_comm a t]; linarith⟩

theorem chord (u : ℝ) :
    sin u^2+(cos u-1)^2 ≤ 2^2 ∧ sin u^2+(cos u-1)^2 ≤ u^2 := by
  have eq : sin u^2+(cos u-1)^2 = 4*sin (u/2)^2 := by
    have h := cos_two_mul (u/2)
    rw [show 2*(u/2)=u by ring] at h
    linarith [sin_sq_add_cos_sq u,sin_sq_add_cos_sq (u/2)]
  rw [eq]
  have small : sin (u/2)^2 ≤ (u/2)^2 := by
    apply sq_le_sq.mpr
    simpa using (estimate (a := 0) (b := u/2) (F := sin) (B := 1)
      fun t _ => ⟨_,hasDerivAt_sin t,abs_cos_le_one t⟩)
  exact ⟨by nlinarith [sin_sq_add_cos_sq (u/2),sq_nonneg (cos (u/2))],by linarith⟩

theorem pair {x y p q A B : ℝ} (a : x^2+y^2 ≤ A^2) (b : p^2+q^2 ≤ B^2)
    (ha : 0 ≤ A) (hb : 0 ≤ B) : |x*p+y*q| ≤ A*B := by
  rw [← sq_le_sq₀ (abs_nonneg _) (mul_nonneg ha hb),sq_abs,mul_pow]
  have e := mul_le_mul a b (by positivity) (sq_nonneg _)
  linarith [sq_nonneg (x*q-y*p)]

theorem shifted {p q c θ : ℝ → ℝ} {a b L B Ω : ℝ} (pos : 0 ≤ B) (op : 0 ≤ Ω)
    (evolution : ∀ t ∈ uIcc a b, ∃ w f g d,
      HasDerivAt θ w t ∧ HasDerivAt p (-w*q t+f) t ∧ HasDerivAt q (w*p t+g) t ∧
      HasDerivAt c (w*p t+d) t ∧ |w| ≤ Ω ∧ f^2+g^2 ≤ B^2 ∧ |d| ≤ L*|t-a|) :
    |c b-c a+q a-right (p a) (q a) (θ b-θ a)| ≤
      L/2*(b-a)^2+B*min (2*|b-a|) (Ω/2*(b-a)^2) := by
  let F := fun t => c t-q t+right (p t) (q t) (θ b-θ t)
  rw [show c b-c a+q a-right (p a) (q a) (θ b-θ a) = F b-F a by
    simp [F,right]; ring]
  have der (t : ℝ) (ht : t ∈ uIcc a b) :
      ∃ v, HasDerivAt F v t ∧ |v| ≤ 2*B+L*|t-a| ∧ |v| ≤ L*|t-a|+B*Ω*|b-t| := by
    obtain ⟨w,f,g,d,hθ,hp,hq,hc,_,score,small⟩ := evolution t ht
    let u := θ b-θ t
    have angle : |u| ≤ Ω*|b-t| := by
      apply estimate
      intro r hr
      obtain ⟨_,_,_,_,h,_,_,_,hw,_⟩ := evolution r (uIcc_subset_uIcc ht right_mem_uIcc hr)
      exact ⟨_,h,hw⟩
    refine ⟨d+(f*sin u+g*(cos u-1)),?_,?_⟩
    · have h := hθ.const_sub (θ b)
      convert (hc.sub hq).add ((hp.mul h.sin).add (hq.mul h.cos)) using 1
      unfold u; ring
    have long := pair score (chord u).1 pos (by norm_num)
    have short := pair score ((chord u).2.trans
      (by simpa using pow_le_pow_left₀ (abs_nonneg _) angle 2)) pos (by positivity)
    have tr := abs_add_le d (f*sin u+g*(cos u-1))
    constructor <;> linarith
  rw [mul_min_of_nonneg _ _ pos,← min_add_add_left,le_min_iff]
  constructor
  · have e := affine (K := 2*B) (L := L) (R := 0) (F := F) (a := a) (b := b) fun t ht => by
      obtain ⟨_,d,l,_⟩ := der t ht
      exact ⟨_,d,by linarith⟩
    linarith
  · have e := affine (K := 0) (L := L) (R := B*Ω) (F := F) (a := a) (b := b) fun t ht => by
      obtain ⟨_,d,_,r⟩ := der t ht
      exact ⟨_,d,by linarith⟩
    linarith

end Principles.Transport

