import Principles.Annulus

/-! Evolving squared radius cancels the large kinetic term against
    gravity. A scalar Taylor witness suffices for either time direction. -/
noncomputable section
namespace Principles.Revolution
open Real Set Orbit

def bottom (μ : ℝ) (c : Band) := μ/c.outer-c.w.hi^2-c.outer*c.w.F
def top (μ : ℝ) (c : Band) (l : ℝ) := μ/l-c.w.lo^2+c.outer*c.w.F
def quadraticRadius (p : State) (k t : ℝ) :=
  dot p.p p.p+2*dot p.p p.v*t+k*t^2

def Floor (μ H : ℝ) (c : Band) (p : State) (l : ℝ) :=
  0 < l ∧ (l ≤ c.inner ∨
    l^2 ≤ dot p.p p.p-2*|dot p.p p.v| * H+min 0 (bottom μ c)*H^2)

variable {a b μ H l : ℝ} {c : Band} {s : ℝ → State} {f : ℝ → Vec}
    (h : Arc μ s f a b) (test : Fits c μ H (s a)) (small : |b-a| ≤ H)
    (force : ∀ t ∈ uIcc a b, length (f t) ≤ c.w.F)

include h test small force

theorem virial (lower : ∀ t ∈ uIcc a b, l ≤ length (s t).p) (lp : 0 < l) :
    quadraticRadius (s a) (bottom μ c) (b-a) ≤ length (s b).p^2 ∧
    length (s b).p^2 ≤ quadraticRadius (s a) (top μ c l) (b-a) := by
  by_cases same : a = b
  · simp [quadraticRadius,same,length_sq]
  let q := fun t => dot (s t).p (s t).v
  let z := fun t => dot (s t).p (s t).p+2*(b-t)*q t
  let g := fun t => (b-t)^2
  let w := fun t => μ/length (s t).p-σ μ (s t)^2+dot (s t).p (f t)
  have dz : ∀ t ∈ uIcc a b, HasDerivAt z (2*(b-t)*w t) t := by
    intro t ht
    have d := h t ht
    convert (scalar_rate d.position d.position).add
      ((((hasDerivAt_id' t).const_sub b).const_mul 2).mul d.momentum) using 1
    unfold w
    rw [Orbit.energy d.bound,dot_flip (s t).v (s t).p]
    ring
  have dg : ∀ t ∈ uIcc a b, HasDerivAt g (-2*(b-t)) t := by
    intro t _
    convert ((hasDerivAt_id' t).const_sub b).pow 2 using 1
    norm_num
  obtain ⟨t,ht,ne,eq⟩ := Taylor.witness same dz dg
  have coeff : z b-z a = w t*(b-a)^2 := by
    apply mul_right_cancel₀ (sub_ne_zero.mpr (Ne.symm ne))
    unfold g at eq
    linarith
  have result : length (s b).p^2 = quadraticRadius (s a) (w t) (b-a) := by
    unfold z q at coeff
    rw [length_sq,quadraticRadius]; linarith
  rw [result]
  obtain ⟨lo,hi,e⟩ := h.elements (test.sub small) force t ht
  have d := (h t ht).bound
  have rad := (test.radius d lo hi e).2.le
  have le := (cauchy (s t).p (f t)).trans (mul_le_mul rad (force t ht)
    (sqrt_nonneg _) (d.separated.le.trans rad))
  have bl := div_le_div_of_nonneg_left d.mass.le d.separated rad
  have bu := div_le_div_of_nonneg_left d.mass.le lp (lower t ht)
  have both : bottom μ c ≤ w t ∧ w t ≤ top μ c l := by
    unfold bottom top w
    constructor <;> linarith [(abs_le.mp le).1,(abs_le.mp le).2,
      pow_le_pow_left₀ (positive d).le hi 2,pow_le_pow_left₀ c.w.lp.le lo 2]
  unfold quadraticRadius
  exact ⟨add_le_add_left (mul_le_mul_of_nonneg_right both.1 (sq_nonneg _)) _,
    add_le_add_left (mul_le_mul_of_nonneg_right both.2 (sq_nonneg _)) _⟩

theorem floor_at (low : Floor μ H c (s a) l) : ∀ t ∈ uIcc a b, l ≤ length (s t).p := by
  have ring (t : ℝ) (ht : t ∈ uIcc a b) : c.inner ≤ length (s t).p := by
    obtain ⟨lo,hi,e⟩ := h.elements (test.sub small) force t ht
    exact (test.radius (h t ht).bound lo hi e).1.le
  intro t ht
  rcases low.2 with old|new
  · exact old.trans (ring t ht)
  have sub := uIcc_subset_uIcc_left ht
  have time := (abs_sub_left_of_mem_uIcc ht).trans small
  have arc : Arc μ s f a t := fun u hu => h u (sub hu)
  have v := (virial arc test time (fun u hu => force u (sub hu))
    (fun u hu => ring u (sub hu)) c.pos).1
  apply (sq_le_sq₀ low.1.le (h t ht).bound.separated.le).mp
  apply new.trans
  apply le_trans _ v
  have lin := neg_le_abs (dot (s a).p (s a).v*(t-a))
  rw [abs_mul] at lin
  have sq := pow_le_pow_left₀ (abs_nonneg _) time 2
  rw [sq_abs] at sq
  have quad := (mul_le_mul_of_nonpos_left sq (min_le_left 0 (bottom μ c))).trans
    (mul_le_mul_of_nonneg_right (min_le_right ..) (sq_nonneg (t-a)))
  unfold quadraticRadius
  linarith [mul_le_mul_of_nonneg_left time (abs_nonneg (dot (s a).p (s a).v))]

omit h test small force in
theorem outside {d R S : ℝ} {p q : Vec} (pos : 0 < d)
    (hi : length p ≤ R) (hj : length q ≤ S)
    (sq : d*(R+S) < length p^2-length q^2) : d < length (p-q) := by
  have pp : 0 ≤ length p := sqrt_nonneg _
  have qp : 0 ≤ length q := sqrt_nonneg _
  have le := (le_abs_self _).trans (reverse_triangle p q)
  by_contra! h
  have w := mul_le_mul_of_nonneg_right (le.trans h) (add_nonneg pp qp)
  linarith [mul_le_mul_of_nonneg_left (add_le_add hi hj) pos.le]

/-- Keep the direction of approach. On a time range [T,H] a
    quadratic lower bound is above the line with slope b+min(0,c)H. -/
def tailTest (a b c d T H : ℝ) :=
  d < a+(b+min 0 c*H)*T ∧ d < a+(b+min 0 c*H)*H

omit h test small force in
theorem tail_sound {x y z d T H t : ℝ} (test : tailTest x y z d T H)
    (nn : 0 ≤ t) (lo : T ≤ t) (hi : t ≤ H) : d < x+y*t+z*t^2 := by
  have q := (mul_le_mul_of_nonpos_left hi (min_le_left 0 z)).trans
    (mul_le_mul_of_nonneg_right (min_le_right 0 z) nn)
  have lin : d < x+(y+min 0 z*H)*t := by
    rcases le_total 0 (y+min 0 z*H) with s|s
    · exact test.1.trans_le (add_le_add_left (mul_le_mul_of_nonneg_left lo s) _)
    · exact test.2.trans_le (add_le_add_left (mul_le_mul_of_nonpos_left hi s) _)
  linarith [mul_le_mul_of_nonneg_right q nn]

end Principles.Revolution

