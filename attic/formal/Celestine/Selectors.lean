import Celestine.Joins

/-! Reselection at the boundaries of the cubic fades. Arguments are
    dimensionless. Inner and outer formulas must be on the same local
    longitude lift. This does not assume differentiability of a clamp. -/
noncomputable section
namespace Celestine.Selectors
open Analytic Set Filter Topology

def cubic (x : ℝ) := x*x*(3-2*x)
def gate := stitch 0 (fun _ => 0) (stitch 1 cubic (fun _ => 1))
def rate (x : ℝ) := if 0 < x ∧ x < 1 then 6*x*(1-x) else 0

theorem interior (x : ℝ) : HasDerivAt cubic (6*x*(1-x)) x := by
  let d := hasDerivAt_id' x
  convert (d.mul d).mul ((d.const_mul 2).const_sub 3) using 1
  simp only [Pi.mul_apply]
  ring

theorem upper (x : ℝ) (pos : 0 ≤ x) :
    HasDerivAt (stitch 1 cubic (fun _ => 1)) (rate x) x := by
  rcases lt_trichotomy x 1 with h|rfl|h
  · have eq : rate x = 6*x*(1-x) := by
      rcases pos.eq_or_lt with rfl|a
      · simp [rate]
      · simp [rate,a,h]
    rw [eq]
    apply (interior x).congr_of_eventuallyEq
    filter_upwards [gt_mem_nhds h] with y hy using if_pos (le_of_lt hy)
  · rw [show rate 1 = 0 by simp [rate]]
    apply joined _ (hasDerivAt_const _ _)
    · norm_num [cubic]
    · simpa using interior 1
  · rw [show rate x = 0 by simp [rate,not_lt.mpr h.le]]
    apply (hasDerivAt_const _ _).congr_of_eventuallyEq
    filter_upwards [lt_mem_nhds h] with y hy using if_neg (not_le.mpr hy)

theorem gate_rate (x : ℝ) : HasDerivAt gate (rate x) x := by
  rcases lt_trichotomy x 0 with h|rfl|h
  · rw [show rate x = 0 by simp [rate,not_lt.mpr h.le]]
    apply (hasDerivAt_const _ _).congr_of_eventuallyEq
    filter_upwards [gt_mem_nhds h] with y hy using if_pos (le_of_lt hy)
  · have hu := upper 0 le_rfl
    rw [show rate 0 = 0 by simp [rate]] at hu ⊢
    exact joined (hasDerivAt_const _ _) hu (by norm_num [stitch,cubic])
  · apply (upper x h.le).congr_of_eventuallyEq
    filter_upwards [lt_mem_nhds h] with y hy using if_neg (not_le.mpr hy)

theorem blend {p q u : ℝ → ℝ} {a b d t : ℝ}
    (hp : HasDerivAt p a t) (hq : HasDerivAt q b t) (hu : HasDerivAt u d t) :
    HasDerivAt (fun x => p x+gate (u x)*(q x-p x))
      (a+gate (u t)*(b-a)+rate (u t)*d*(q t-p t)) t := by
  convert hp.add (((gate_rate _).comp t hu).mul (hq.sub hp)) using 1
  simp only [Function.comp_apply,Pi.sub_apply]
  ring

/-- Pluto has unequal entrance/exit durations. Overlap of their varying
    portions would introduce a kink at the minimum. The actual intervals
    have a nonempty plateau so the original minimum equals a product. -/
def taper (a b l r x : ℝ) :=
  if a < x ∧ x < b then cubic (min 1 (min ((x-a)/l) ((b-x)/r))) else 0

theorem product (a b l r x : ℝ) (hl : 0 < l) (hr : 0 < r) (room : a+l ≤ b-r) :
    taper a b l r x = gate ((x-a)/l)*gate ((b-x)/r) := by
  have one (u : ℝ) (h : 1 ≤ u) : gate u = 1 := by
    rcases h.eq_or_lt with rfl|h'
    · norm_num [gate,stitch,cubic]
    · simp [gate,stitch,not_le.mpr h',not_le.mpr (lt_trans zero_lt_one h')]
  have small (u : ℝ) (h : 0 < u) : gate u = cubic (min 1 u) := by
    by_cases v : u ≤ 1
    · simp [gate,stitch,v,not_le.mpr h]
    · rw [one u (le_of_not_ge v),min_eq_left (le_of_not_ge v)]
      norm_num [cubic]
  unfold taper
  by_cases left : x ≤ a
  · have p := div_nonpos_of_nonpos_of_nonneg (sub_nonpos.mpr left) hl.le
    simp [not_lt.mpr left,gate,stitch,p]
  by_cases right : b ≤ x
  · have q := div_nonpos_of_nonpos_of_nonneg (sub_nonpos.mpr right) hr.le
    simp [not_lt.mpr right,gate,stitch,q]
  have h := not_le.mp left
  have k := not_le.mp right
  rw [if_pos ⟨h,k⟩]
  have h₁ := div_pos (sub_pos.mpr h) hl
  have h₂ := div_pos (sub_pos.mpr k) hr
  rcases le_total (a+l) x with p|p
  · have v : 1 ≤ (x-a)/l := (le_div_iff₀ hl).mpr (by linarith)
    rw [one _ v,one_mul,small _ h₂,← min_assoc,min_eq_left v]
  · have v : 1 ≤ (b-x)/r := (le_div_iff₀ hr).mpr (by linarith)
    rw [one _ v,mul_one,small _ h₁,min_comm ((x-a)/l),← min_assoc,min_eq_left v]

theorem taper_rate (a b l r x : ℝ) (hl : 0 < l) (hr : 0 < r) (room : a+l ≤ b-r) :
    let u := (x-a)/l
    let v := (b-x)/r
    HasDerivAt (taper a b l r) (rate u/l*gate v-gate u*(rate v/r)) x := by
  intro u v
  have left := (gate_rate u).comp x (((hasDerivAt_id' x).sub_const a).div_const l)
  have right := (gate_rate v).comp x (((hasDerivAt_id' x).const_sub b).div_const r)
  rw [show taper a b l r = fun y => gate ((y-a)/l)*gate ((b-y)/r) by
    funext y; exact product a b l r y hl hr room]
  convert left.mul right using 1
  simp only [Function.comp_apply,u,v]
  ring

theorem pluto (x : ℝ) :
    DifferentiableAt ℝ (taper 2376674 2409542 1826.25 365.25) x ∧
    DifferentiableAt ℝ (taper 2488069 2526421 365.25 1826.25) x :=
  ⟨(taper_rate _ _ _ _ x (by norm_num) (by norm_num) (by norm_num)).differentiableAt,
   (taper_rate _ _ _ _ x (by norm_num) (by norm_num) (by norm_num)).differentiableAt⟩

end Celestine.Selectors
