import Principles.WholeTurns

/-! Exact obstruction to skipping a nominal turn. In normalized
    units two equal masses orbit the central body on opposite sides.
    All three follow Newton's equations. The disturbing force does
    zero work at every instant. There is still a phase error for
    every positive perturbing mass, however small. -/
noncomputable section
namespace Principles.Revolution.Opposition
open Orbit Real Set

def side (i : Bool) : ℝ := if i then 1 else -1
def bodies (t : ℝ) (i : Bool) : State :=
  ⟨![side i*cos t,side i*sin t,0],![-side i*sin t,side i*cos t,0]⟩

theorem unit (t : ℝ) (i : Bool) : length (bodies t i).p = 1 ∧
    dot (bodies t i).v (bodies t i).v = 1 ∧ dot (bodies t i).p (bodies t i).v = 0 := by
  cases i <;> simp [length,bodies,side,dot,Fin.sum_univ_three,← sq,cos_sq_add_sin_sq,
    sin_sq_add_cos_sq,mul_comm]

theorem opposite (t : ℝ) (i : Bool) : (bodies t (!i)).p = -(bodies t i).p := by
  funext k
  cases i <;> fin_cases k <;> simp [bodies,side]

theorem apart (t : ℝ) (i : Bool) :
    length ((bodies t i).p-(bodies t (!i)).p) = 2 := by
  rw [opposite,sub_neg_eq_add,show (bodies t i).p+(bodies t i).p =
    fun k => 2*(bodies t i).p k by funext k; simp [two_mul],Control.scaled,(unit t i).1]
  norm_num

theorem radial (m t : ℝ) (i : Bool) :
    forcing (fun _ => m) (bodies t) i = fun k => 3*m/4*(bodies t i).p k := by
  have one : (Finset.univ : Finset Bool).erase i = {(!i)} := by
    ext j; cases i <;> cases j <;> simp
  rw [forcing,one,Finset.sum_singleton,tide]
  funext k
  rw [Pi.add_apply,field,field,apart,(unit t (!i)).1,Pi.sub_apply,opposite,Pi.neg_apply]
  ring

theorem model {m : ℝ} (pos : 0 < m) (small : m < 1) (a b : ℝ) :
    System (1-m/4) (fun _ => m) bodies a b := by
  refine ⟨by linarith,fun _ => pos.le,fun t _ i => by rw [(unit t i).1]; norm_num,?_,?_,?_⟩
  · intro t _ i j dif
    have e : j = (!i) := by cases i <;> cases j <;> simp_all
    rw [e,apart]; norm_num
  · intro t _ i k
    fin_cases k
    · simpa [bodies] using (hasDerivAt_cos t).const_mul (side i)
    · simpa [bodies] using (hasDerivAt_sin t).const_mul (side i)
    · exact hasDerivAt_const _ _
  · intro t _ i k
    rw [radial,field,(unit t i).1]
    fin_cases k
    · convert (hasDerivAt_sin t).const_mul (-side i) using 1
      simp [bodies]; ring
    · convert (hasDerivAt_cos t).const_mul (side i) using 1
      simp [bodies]; ring
    · simp [bodies]; exact hasDerivAt_const _ _

theorem no_work (m t : ℝ) (i : Bool) :
    dot (bodies t i).v (forcing (fun _ => m) (bodies t) i) = 0 := by
  rw [radial,dot_flip]
  have eq : dot (fun k => 3*m/4*(bodies t i).p k) (bodies t i).v =
      3*m/4*dot (bodies t i).p (bodies t i).v := by
    simp [dot,Finset.mul_sum,mul_assoc]
  rw [eq,(unit t i).2.2,mul_zero]

theorem ellipse {μ : ℝ} (p : 1 < μ) (t : ℝ) (i : Bool) :
    (bodies t i).Bound μ := by
  have hp : 0 < μ := by linarith
  have inv : 0 < 1/μ := by positivity
  have h : 1/μ < 1 := by rw [div_lt_iff₀ hp]; linarith
  refine ⟨hp,by rw [(unit t i).1]; norm_num,?_,?_⟩
  · rw [(unit t i).1,(unit t i).2.1]; linarith
  rw [State.eccentricity,State.x,State.y,(unit t i).2.2,zero_div,zero_pow (by decide),add_zero,
    Real.sqrt_sq_eq_abs,State.axis,(unit t i).1,(unit t i).2.1,div_inv_eq_mul,abs_lt]
  constructor <;> linarith

theorem obstruction {m : ℝ} (pos : 0 < m) (small : m < 1) :
    let μ := 1-m/4+m
    ∃ t, System (1-m/4) (fun _ => m) bodies 0 t ∧
      (∀ u, dot (bodies u true).v (forcing (fun _ => m) (bodies u) true) = 0) ∧
      σ μ (bodies t true) = σ μ (bodies 0 true) ∧
      mean μ (bodies 0 true)*t = 2*π ∧
      (∃ h : (bodies 0 true).Bound μ, h.atDay t = bodies 0 true) ∧
      (bodies t true).p ≠ (bodies 0 true).p := by
  intro μ
  have big : 1 < μ := by unfold μ; linarith
  have h := ellipse big 0 true
  have sq : σ μ (bodies 0 true)^2 = 2*μ-1 := by
    rw [Orbit.energy h,(unit 0 true).1,(unit 0 true).2.1,div_one]
  have s : 1 < σ μ (bodies 0 true) := by nlinarith [positive h]
  let n := mean μ (bodies 0 true)
  have hn : 1 < n := by
    unfold n mean
    rw [lt_div_iff₀ h.mass]
    nlinarith [mul_lt_mul_of_pos_left s (sq_pos_of_pos (positive h))]
  let t := 2*π/n
  have nt : n*t = 2*π := mul_div_cancel₀ _ (by linarith : n ≠ 0)
  have tp : 0 < t := div_pos (by positivity) (by linarith)
  have lt : t < 2*π := by nlinarith
  refine ⟨t,model pos small 0 t,fun u => no_work m u true,?_,nt,⟨h,?_⟩,?_⟩
  · simp only [σ,(unit t true).1,(unit 0 true).1,(unit t true).2.1,(unit 0 true).2.1]
  · exact (nominal h (k := 1) (t := t) (by simpa using nt)).2.1
  · intro eq
    have same : cos t = 1 := by simpa [bodies,side] using congrFun eq 0
    exact tp.ne' ((cos_eq_one_iff_of_lt_of_lt (by linarith) lt).mp same)

end Principles.Revolution.Opposition
