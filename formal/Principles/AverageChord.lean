import Principles.RadialComparison
import Principles.Chord

/-! A periodic primitive for the chord. For c = C θ′ > 0, the
    support inequality |exp(iu)-1| ≤ D-c cos u holds whenever
    2c(D-c) ≥ 1. Its cosine term integrates to an endpoint sine,
    regardless of how θ′ varies. -/
noncomputable section
namespace Principles.Revolution
open Real Set Transport

def Support (C D w : ℝ) := 0 < C*w ∧ 1 ≤ 2*(C*w)*(D-C*w)

theorem endpoints {C D l h w : ℝ} (low : Support C D l) (high : Support C D h)
    (lo : l ≤ w) (hi : w ≤ h) (cp : 0 ≤ C) : Support C D w := by
  have a := mul_le_mul_of_nonneg_left lo cp
  have b := mul_le_mul_of_nonneg_left hi cp
  refine ⟨low.1.trans_le a,?_⟩
  rcases le_total (C*w+C*l) D with le|le
  · linarith [low.2,mul_nonneg (sub_nonneg.mpr a) (sub_nonneg.mpr le)]
  · linarith [high.2,mul_nonneg (sub_nonneg.mpr b)
      (show 0 ≤ C*w+C*h-D by linarith)]


/-- Minimax among the linear cosine supports used here. If l,h
    bracket the angular rate, choose C = 1/√(2lh), D = C(l+h).
    Equality holds at both endpoints. No other constant multiplier
    satisfying the same support test can reduce D. -/
theorem optimal {l h C : ℝ} (pl : 0 < l) (ord : l ≤ h) (pc : 0 < C)
    (scale : 2*C^2*l*h = 1) :
    (∀ w, l ≤ w → w ≤ h → Support C (C*(l+h)) w) ∧
    ∀ x y, Support x y l → Support x y h → C*(l+h) ≤ y := by
  have ph := pl.trans_le ord
  constructor
  · intro w lo hi
    apply endpoints _ _ lo hi pc.le
    · exact ⟨by positivity,by linarith⟩
    · exact ⟨by positivity,by linarith⟩
  intro x y sl sh
  rcases le_total x C with left|right
  · apply le_of_mul_le_mul_left _ (show 0 < 2*(x*l) by linarith [sl.1])
    have b := mul_nonneg (sub_nonneg.mpr left)
      (sub_nonneg.mpr ((mul_le_mul_of_nonneg_right left pl.le).trans
        (mul_le_mul_of_nonneg_left ord pc.le)))
    linarith [sl.2,mul_nonneg pl.le b]
  · apply le_of_mul_le_mul_left _ (show 0 < 2*(x*h) by linarith [sh.1])
    have b := mul_nonneg (sub_nonneg.mpr right)
      (sub_nonneg.mpr ((mul_le_mul_of_nonneg_left ord pc.le).trans
        (mul_le_mul_of_nonneg_right right ph.le)))
    linarith [sh.2,mul_nonneg ph.le b]

theorem support_chord {C D w : ℝ} (s : Support C D w) (u : ℝ) :
    0 ≤ D-C*w*cos u ∧ sin u^2+(cos u-1)^2 ≤ (D-C*w*cos u)^2 := by
  let c := C*w
  have p := s.1
  have h : 1 ≤ 2*c*(D-c) := s.2
  have e : c ≤ D := by
    by_contra! h'
    linarith [mul_nonpos_of_nonneg_of_nonpos (show 0 ≤ 2*c by unfold c; linarith)
      (sub_nonpos.mpr h'.le)]
  constructor
  · unfold c at e; linarith [mul_le_mul_of_nonneg_left (cos_le_one u) p.le]
  · change _ ≤ (D-c*cos u)^2
    apply le_of_mul_le_mul_left _ (show 0 < c^2 by unfold c; positivity)
    linarith [sq_nonneg (c*(D-c*cos u)-1),
      mul_le_mul_of_nonneg_left h (sq_nonneg c),
      congrArg (fun x => c^2*x) (sin_sq_add_cos_sq u)]

private theorem compare {a b : ℝ} {F G : ℝ → ℝ}
    (der : ∀ t ∈ uIcc a b, ∃ d g, HasDerivAt F d t ∧ HasDerivAt G g t ∧ |d| ≤ g) :
    |F b-F a| ≤ |G b-G a| := by
  have l := trend (a := a) (b := b) (f := fun t => G t+F t) fun t ht => by
    obtain ⟨_,_,f,g,h⟩ := der t ht
    exact ⟨_,g.add f,by linarith [(abs_le.mp h).1]⟩
  have r := trend (a := a) (b := b) (f := fun t => G t-F t) fun t ht => by
    obtain ⟨_,_,f,g,h⟩ := der t ht
    exact ⟨_,g.sub f,by linarith [(abs_le.mp h).2]⟩
  rcases lt_trichotomy a b with lt|eq|gt
  · have x := nonneg_of_mul_nonneg_left l (sub_pos.mpr lt)
    have y := nonneg_of_mul_nonneg_left r (sub_pos.mpr lt)
    exact (abs_le.mpr ⟨by linarith,by linarith⟩ : |F b-F a| ≤ G b-G a).trans (le_abs_self _)
  · simp [eq]
  · have x := nonpos_of_mul_nonneg_left l (sub_neg.mpr gt)
    have y := nonpos_of_mul_nonneg_left r (sub_neg.mpr gt)
    exact (abs_le.mpr ⟨by linarith,by linarith⟩ : |F b-F a| ≤ -(G b-G a)).trans (neg_le_abs _)

theorem average {a b B C D K L : ℝ} {p q z θ : ℝ → ℝ} (bn : 0 ≤ B)
    (cn : 0 ≤ C) (dn : 0 ≤ D) (kn : 0 ≤ K) (ln : 0 ≤ L)
    (evolution : ∀ t ∈ uIcc a b, ∃ w f g d,
      HasDerivAt θ w t ∧ HasDerivAt p (-w*q t+f) t ∧ HasDerivAt q (w*p t+g) t ∧
      HasDerivAt z (w*p t+d) t ∧ Support C D w ∧ f^2+g^2 ≤ B^2 ∧ |d| ≤ K+L*|t-a|) :
    |z b-z a+q a-right (p a) (q a) (θ b-θ a)| ≤
      K*|b-a| +L/2*(b-a)^2+B*(D*|b-a| +C*|sin (θ b-θ a)|) := by
  let F := fun t => z t-q t+right (p t) (q t) (θ b-θ t)
  let l := if a ≤ b then L else -L
  let G := fun t => (K+B*D)*t+l/2*(t-a)^2+B*C*sin (θ b-θ t)
  rw [show z b-z a+q a-right (p a) (q a) (θ b-θ a) = F b-F a by
    simp [F,right]; ring]
  have der (t : ℝ) (ht : t ∈ uIcc a b) :
      ∃ d g, HasDerivAt F d t ∧ HasDerivAt G g t ∧ |d| ≤ g := by
    obtain ⟨w,f,g,d,hθ,hp,hq,hz,ok,sq,le⟩ := evolution t ht
    let u := θ b-θ t
    have dθ := hθ.const_sub (θ b)
    have ht' : l*(t-a) = L*|t-a| := by
      unfold l; split
      next h => rw [uIcc_of_le h] at ht; rw [abs_of_nonneg (sub_nonneg.mpr ht.1)]
      next h => rw [uIcc_of_ge (not_le.mp h).le] at ht
                rw [abs_of_nonpos (sub_nonpos.mpr ht.2)]; ring
    refine ⟨d+(f*sin u+g*(cos u-1)),K+l*(t-a)+B*(D-C*w*cos u),?_,?_,?_⟩
    · convert (hz.sub hq).add ((hp.mul dθ.sin).add (hq.mul dθ.cos)) using 1
      unfold u; ring
    · have h := hasDerivAt_id' t
      convert ((h.const_mul (K+B*D)).add (((h.sub_const a).pow 2).const_mul (l/2))).add
        (dθ.sin.const_mul (B*C)) using 1
      norm_num [u]; ring
    · rw [ht']
      exact (abs_add_le ..).trans (add_le_add le
        (Transport.pair sq (support_chord ok u).2 bn (support_chord ok u).1))
  apply (compare der).trans
  rw [show G b-G a=(K+B*D)*(b-a)+l/2*(b-a)^2-B*C*sin (θ b-θ a) by simp [G]; ring]
  apply (abs_sub ..).trans
  apply (add_le_add_right (abs_add_le ..) _).trans
  have el : |l| = L := by unfold l; split <;> simp [abs_of_nonneg ln]
  rw [abs_mul,abs_mul,abs_mul (B*C),abs_div,el,abs_of_nonneg (show 0 ≤ K+B*D by positivity),
    abs_of_nonneg (show 0 ≤ B*C by positivity),abs_of_nonneg (sq_nonneg (b-a)),
    abs_of_pos (by norm_num : (0:ℝ)<2)]
  exact le_of_eq (by ring)
end Principles.Revolution


