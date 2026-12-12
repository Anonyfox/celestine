import Celestine.Jets

/-! Local Cartesian patch repair. Time is TT days. Both neighboring
    polynomial laws may be evaluated on the overlap. A normalized
    coordinate runs from 0 to 1. No branch or extrapolation occurs
    outside that overlap. Smoothness is through jerk because the
    position correction itself contains a second derivative. -/
noncomputable section
namespace Celestine.SmoothJoin
open Analytic Analytic.Law Set Filter Topology

def weight (x : ℝ) := x^4*(35+x*(-84+x*(70-20*x)))

theorem complement (x : ℝ) : weight (1-x) = 1-weight x := by unfold weight; ring

theorem unit {x : ℝ} (h : x ∈ Icc (0:ℝ) 1) : weight x ∈ Icc (0:ℝ) 1 := by
  have pos (u : ℝ) (hu : 0 ≤ u) (hv : u ≤ 1) : 0 ≤ weight u := by
    have := sub_nonneg.mpr hv
    rw [show weight u = u^4*(1+4*(1-u)+10*(1-u)^2+20*(1-u)^3) by unfold weight; ring]
    positivity
  have hi := pos (1-x) (by linarith [h.2]) (by linarith [h.1])
  rw [complement] at hi
  exact ⟨pos _ h.1 h.2,by linarith⟩

theorem disturbance {p q x M : ℝ} (hu : x ∈ Icc (0:ℝ) 1) (gap : |q-p| ≤ M) :
    let a := p+weight x*(q-p)
    |a-p| ≤ M ∧ |a-q| ≤ M := by
  intro a
  obtain ⟨lo,hi⟩ := unit hu
  have h (u : ℝ) (h₁ : 0 ≤ u) (h₂ : u ≤ 1) : |u*(q-p)| ≤ M := by
    rw [abs_mul,abs_of_nonneg h₁]
    exact (mul_le_of_le_one_left (abs_nonneg _) h₂).trans gap
  rw [show a-p = weight x*(q-p) by unfold a; ring,
    show a-q = -((1-weight x)*(q-p)) by unfold a; ring,abs_neg]
  exact ⟨h _ lo hi,h _ (by linarith) (by linarith)⟩

def same (t : ℝ) (p q : Law) :=
  p.eval t = q.eval t ∧ p.D.eval t = q.D.eval t ∧
  p.D.D.eval t = q.D.D.eval t ∧ p.D.D.D.eval t = q.D.D.D.eval t

def bridge (u p q : Law) : Law :=
  let v := k 35+u*(k (-84)+u*(k 70-k 20*u))
  p+((u*u)*(u*u))*(v*(q-p))

theorem value (u p q : Law) (t : ℝ) :
    (bridge u p q).eval t = p.eval t+weight (u.eval t)*(q.eval t-p.eval t) := by
  change p.eval t+((u.eval t*u.eval t)*(u.eval t*u.eval t))*
    ((35+u.eval t*(-84+u.eval t*(70+ -1*(20*u.eval t))))*(q.eval t+ -1*p.eval t)) = _
  unfold weight
  ring

private theorem left (t : ℝ) (u p q : Law) (h : u.eval t = 0) :
    same t p (bridge u p q) := by
  let v := (k 35+u*(k (-84)+u*(k 70-k 20*u)))*(q-p)
  change same t p (plus p (times (times (times u u) (times u u)) v))
  simp [same,Law.eval,D,h]

private theorem diff_eq {p q : Law} (he : p.eval = q.eval) : p.D.eval = q.D.eval := by
  funext t
  exact (p.correct t).unique (he.symm ▸ q.correct t : HasDerivAt p.eval (q.D.eval t) t)

theorem right (t : ℝ) (u p q : Law) (h : u.eval t = 1) :
    same t (bridge u p q) q := by
  let v := k 1-u
  have hv : ∀ s, v.eval s = 1-u.eval s := by intro s; change 1+ -1*u.eval s = _; ring
  have eq : (bridge u p q).eval = (bridge v q p).eval := by
    funext s
    rw [value,value,hv,complement]
    ring
  have a := left t v q p (by rw [hv,h,sub_self])
  unfold same at *
  rw [eq,diff_eq eq,diff_eq (diff_eq eq),diff_eq (diff_eq (diff_eq eq))]
  exact ⟨a.1.symm,a.2.1.symm,a.2.2.1.symm,a.2.2.2.symm⟩

def piece (a b : ℝ) (p r q : Law) := stitch a p.eval (stitch b r.eval q.eval)

theorem derivative (a b : ℝ) (p r q : Law) (lt : a < b)
    (pa : p.eval a = r.eval a) (va : p.D.eval a = r.D.eval a)
    (pb : r.eval b = q.eval b) (vb : r.D.eval b = q.D.eval b) (t : ℝ) :
    HasDerivAt (piece a b p r q) (piece a b p.D r.D q.D t) t := by
  rcases lt_trichotomy t a with h|rfl|h
  · rw [show piece a b p.D r.D q.D t = p.D.eval t by simp [piece,stitch,h.le]]
    apply (p.correct t).congr_of_eventuallyEq
    filter_upwards [gt_mem_nhds h] with x hx using if_pos (le_of_lt hx)
  · rw [show piece t b p.D r.D q.D t = p.D.eval t by simp [piece,stitch]]
    apply joined (p.correct _) _ (by simp [stitch,lt.le,pa])
    rw [va]
    apply (r.correct t).congr_of_eventuallyEq
    filter_upwards [gt_mem_nhds lt] with x hx using if_pos (le_of_lt hx)
  have he (f g k : Law) : piece a b f g k =ᶠ[𝓝 t] stitch b g.eval k.eval := by
    filter_upwards [lt_mem_nhds h] with x hx using if_neg (not_le.mpr hx)
  rw [(he p.D r.D q.D).eq_of_nhds]
  apply HasDerivAt.congr_of_eventuallyEq _ (he p r q)
  rcases lt_trichotomy t b with k|rfl|k
  · rw [stitch,if_pos k.le]
    apply (r.correct t).congr_of_eventuallyEq
    filter_upwards [gt_mem_nhds k] with x hx using if_pos (le_of_lt hx)
  · rw [stitch,if_pos le_rfl]
    exact joined (r.correct _) (by rw [vb]; exact q.correct _) pb
  · rw [stitch,if_neg (not_le.mpr k)]
    apply (q.correct t).congr_of_eventuallyEq
    filter_upwards [lt_mem_nhds k] with x hx using if_neg (not_le.mpr hx)

theorem through_jerk (a b : ℝ) (p q : Law) (lt : a < b) :
    let u := k (1/(b-a))*(day-k a)
    let r := bridge u p q
    ∀ t, HasDerivAt (piece a b p r q) (piece a b p.D r.D q.D t) t ∧
      HasDerivAt (piece a b p.D r.D q.D) (piece a b p.D.D r.D.D q.D.D t) t ∧
      HasDerivAt (piece a b p.D.D r.D.D q.D.D) (piece a b p.D.D.D r.D.D.D q.D.D.D t) t := by
  intro u r t
  have l := left a u p q (by change 1/(b-a)*(a+ -1*a) = 0; ring)
  have h := right b u p q (by
    change 1/(b-a)*(b+ -1*a) = 1
    rw [show b+ -1*a = b-a by ring,div_mul_cancel₀ _ (sub_pos.mpr lt).ne'])
  exact ⟨derivative _ _ _ _ _ lt l.1 l.2.1 h.1 h.2.1 t,
    derivative _ _ _ _ _ lt l.2.1 l.2.2.1 h.2.1 h.2.2.1 t,
    derivative _ _ _ _ _ lt l.2.2.1 l.2.2.2 h.2.2.1 h.2.2.2 t⟩

end Celestine.SmoothJoin
