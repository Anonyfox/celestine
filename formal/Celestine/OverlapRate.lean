import Celestine.Overlap

/-! Velocity cost of blending. Argument t is local normalized time, rate
    z is normalized argument per TT day, and R is the overlap half-width
    in TT days. Vectors are checked one Cartesian component at a time. -/
namespace Celestine.Overlap
open Analytic Packed SmoothJoin

def tangent (r : ℚ) : Poly → ℚ
  | [] => 0
  | _::cs => majorant r cs + r*tangent r cs

theorem derivative_bound {r : ℚ} {t : ℝ} (h : |t| ≤ r) (cs : Poly) :
    ∃ v, HasDerivAt (fun x => eval x cs) v t ∧ |v| ≤ (tangent r cs:ℝ) := by
  induction cs with
  | nil => exact ⟨0,hasDerivAt_const _ _,by simp [tangent]⟩
  | cons a l ih =>
    obtain ⟨v,hv,small⟩ := ih
    refine ⟨_,(((hasDerivAt_id' t).mul hv).const_add (a:ℝ)),?_⟩
    rw [tangent]
    push_cast
    rw [one_mul]
    apply (abs_add_le ..).trans
    rw [abs_mul]
    exact add_le_add (majorizes h _) (mul_le_mul h small (abs_nonneg _) ((abs_nonneg _).trans h))

def speed (r : ℚ) (p q : Poly) :=
  tangent r (sub (expand (-1) q) (expand 1 p))

theorem speed_bound {r : ℚ} {t : ℝ} (h : |t| ≤ r) (p q : Poly) :
    |(polynomial q).D.eval (-1+t)-(polynomial p).D.eval (1+t)| ≤ (speed r p q:ℝ) := by
  obtain ⟨v,hv,small⟩ := derivative_bound h (sub (expand (-1) q) (expand 1 p))
  have side (f : Law) (a : ℝ) :
      HasDerivAt (fun x => f.eval (a+x)) (f.D.eval (a+t)) t := by
    simpa [Function.comp_def] using (f.correct (a+t)).comp t ((hasDerivAt_id' t).const_add a)
  have he : (fun x => eval x (sub (expand (-1) q) (expand 1 p))) =
      fun x => (polynomial q).eval (-1+x)-(polynomial p).eval (1+x) := by
    funext x
    simp only [sub,plus,times,recentered,Int.cast_neg,Int.cast_one,neg_one_mul,sub_eq_add_neg]
  rw [he] at hv
  rw [← hv.unique ((side _ (-1)).sub (side _ 1))]
  exact small

noncomputable def slope (x : ℝ) := 140*(x*(1-x))^3

theorem slope_correct (t : ℝ) : HasDerivAt weight (slope t) t := by
  let d := hasDerivAt_id' t
  have a := (d.const_mul 20).const_sub 70
  have b := (d.mul a).const_add (-84)
  have c := (d.mul b).const_add 35
  unfold weight slope
  convert (d.pow 4).mul c using 1
  norm_num [Pi.mul_apply,Pi.pow_apply]
  ring

theorem max_slope {u : ℝ} (hu : u ∈ Set.Icc (0:ℝ) 1) : |slope u| ≤ 35/16 := by
  have p := mul_nonneg hu.1 (sub_nonneg.mpr hu.2)
  have small : u*(1-u) ≤ 1/4 := by nlinarith [sq_nonneg (u-1/2)]
  have := pow_le_pow_left₀ p small 3
  unfold slope
  rw [abs_of_nonneg (by positivity)]
  linarith

def cost (n : ℕ) (R : ℚ) (p q : Poly) : ℚ :=
  radius n 1 * speed (radius n R) p q + 35/(32*R)*bound (radius n R) p q

def checkRates (ps : Array Patch) (R limit : ℚ) : Bool :=
  decide (0 < R) && (ps.toList.zip (ps.toList.drop 1)).all fun (p,q) =>
    (p.axes.zip q.axes).toList.all fun (a,b) => decide (cost ps.size R a b ≤ limit)

theorem velocity {ps : Array Patch} {R limit : ℚ} (h : checkRates ps R limit)
    {p q : Patch} (adjacent : (p,q) ∈ ps.toList.zip (ps.toList.drop 1))
    {a b : Poly} (axis : (a,b) ∈ p.axes.zip q.axes)
    {t u : ℝ} (time : |t| ≤ radius ps.size R) (hu : u ∈ Set.Icc (0:ℝ) 1) :
    let l := (polynomial a).eval (1+t)
    let r := (polynomial b).eval (-1+t)
    let v := (radius ps.size 1:ℝ)*(polynomial a).D.eval (1+t)
    let w := (radius ps.size 1:ℝ)*(polynomial b).D.eval (-1+t)
    let rate := v+weight u*(w-v)+slope u/(2*R)*(r-l)
    |rate-v| ≤ limit ∧ |rate-w| ≤ limit := by
  intro l r v w rate
  simp only [checkRates,Bool.and_eq_true,decide_eq_true_eq,List.all_eq_true,Array.mem_toList_iff] at h
  have small := h.2 _ adjacent (a,b) axis
  have target : (cost ps.size R a b:ℝ) ≤ limit := by exact_mod_cast small
  have pos : 0 < (R:ℝ) := by exact_mod_cast h.1
  have z : 0 ≤ (radius ps.size 1:ℝ) := by unfold radius; push_cast; positivity
  have diff : |w-v| ≤ (radius ps.size 1:ℝ)*speed (radius ps.size R) a b := by
    unfold w v
    rw [← mul_sub,abs_mul,abs_of_nonneg z]
    exact mul_le_mul_of_nonneg_left (speed_bound time a b) z
  have d : |slope u/(2*R)| ≤ 35/(32*(R:ℝ)) := by
    rw [abs_div,abs_of_pos (by positivity : 0 < 2*(R:ℝ))]
    convert div_le_div_of_nonneg_right (max_slope hu) (by positivity : 0 ≤ 2*(R:ℝ)) using 1
    ring
  have extra := mul_le_mul d (bound_sound time a b) (abs_nonneg _) (by positivity)
  rw [← abs_mul] at extra
  unfold cost at target
  push_cast at target
  have aux (s : ℝ) (e : |v+weight u*(w-v)-s| ≤
      (radius ps.size 1:ℝ)*speed (radius ps.size R) a b) : |rate-s| ≤ limit := by
    unfold rate
    rw [add_sub_right_comm]
    exact (abs_add_le ..).trans ((add_le_add e extra).trans target)
  exact ⟨aux v (disturbance hu diff).1,aux w (disturbance hu diff).2⟩

/-- Convert an offset d in TT days from the common date into both
    coordinates. These are the premises of displacement and velocity. -/
theorem window (n : ℕ) {R : ℚ} (pos : 0 < R) {d : ℝ} (hd : |d| ≤ R) :
    |(radius n 1:ℝ)*d| ≤ radius n R ∧ (d+R)/(2*R) ∈ Set.Icc (0:ℝ) 1 := by
  have h : (0:ℝ) < R := by exact_mod_cast pos
  have hz : (0:ℝ) ≤ radius n 1 := by unfold radius; push_cast; positivity
  obtain ⟨hl,hu⟩ := abs_le.mp hd
  refine ⟨?_,div_nonneg (by linarith) (by positivity),(div_le_iff₀ (by positivity)).mpr (by linarith)⟩
  rw [abs_mul,abs_of_nonneg hz]
  apply (mul_le_mul_of_nonneg_left hd hz).trans_eq
  unfold radius
  push_cast
  ring

/-- The velocity bounded above is the derivative with respect to the
    physical TT day, including the derivative of the partition. -/
theorem applied (p q : Law) (z R d : ℝ) :
    let l := fun s => p.eval (1+z*s)
    let r := fun s => q.eval (-1+z*s)
    let u := fun s => (s+R)/(2*R)
    let v := z*p.D.eval (1+z*d)
    let w := z*q.D.eval (-1+z*d)
    HasDerivAt (fun s => l s+weight (u s)*(r s-l s))
      (v+weight (u d)*(w-v)+slope (u d)/(2*R)*(r d-l d)) d := by
  intro l r u v w
  have side (f : Law) (a : ℝ) : HasDerivAt (fun s => f.eval (a+z*s))
      (z*f.D.eval (a+z*d)) d := by
    simpa [Function.comp_def,mul_comm] using
      (f.correct (a+z*d)).comp d (((hasDerivAt_id' d).const_mul z).const_add a)
  have hl : HasDerivAt l v d := side p 1
  have hr : HasDerivAt r w d := side q (-1)
  have hu : HasDerivAt u (1/(2*R)) d := ((hasDerivAt_id' d).add_const R).div_const _
  convert hl.add (((slope_correct _).comp d hu).mul (hr.sub hl)) using 1
  simp only [Function.comp_apply,Pi.sub_apply]
  ring

end Celestine.Overlap
