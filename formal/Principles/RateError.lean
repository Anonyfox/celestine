import Principles.PublicSky

/-! A posteriori error at the final, TT-parametrized sky ray. The
    radius of a velocity enclosure is in ray units per TT day.
    No assumption about a lower bound on the angular speed. -/
noncomputable section
namespace Principles.Direction
open Real

def margin (p : Vec) (e : ℝ) := e*(length p+e)+length p*e

theorem plan_error (p q : Vec) {e : ℝ} (pos : length (p-q) ≤ e) :
    |plan p p-plan q q| ≤ margin q e := by
  let turn (r : Vec) : Vec := ![-r 1,r 0,r 2]
  have len (r : Vec) : length (turn r) = length r := by
    simp [length,dot,turn,Fin.sum_univ_three,add_comm]
  have sub : turn p-turn q = turn (p-q) := by
    funext j; fin_cases j <;> simp [turn]; ring
  have a (r : Vec) : area r (turn r) = plan r r := by simp [turn,plan,area]
  have err := area_error p q (turn p) (turn q) pos (show length (turn p-turn q) ≤ e by
    rw [sub,len]; exact pos)
  rw [a,a,len] at err
  exact err

def allowance (q u : Vec) (e b : ℝ) :=
  (e*(length u+b)+length q*b + |longitudeRate q u| *margin q e)/(plan q q-margin q e)

theorem rate_error (p q v u : Vec) {e b : ℝ}
    (position : length (p-q) ≤ e) (velocity : length (v-u) ≤ b)
    (clear : margin q e < plan q q) :
    0 < plan p p ∧ |longitudeRate p v-longitudeRate q u| ≤ allowance q u e b := by
  have d := plan_error p q position
  have en := (nonnegative _).trans position
  have nn : 0 ≤ margin q e :=
    add_nonneg (mul_nonneg en (add_nonneg (nonnegative _) en)) (mul_nonneg (nonnegative _) en)
  have low : plan q q-margin q e ≤ plan p p := by linarith [(abs_le.mp d).1]
  have pos := (sub_pos.mpr clear).trans_le low
  have eq : (longitudeRate p v-longitudeRate q u)*plan p p =
      (area p v-area q u)-longitudeRate q u*(plan p p-plan q q) := by
    unfold longitudeRate
    have := nn.trans_lt clear
    field_simp
    ring
  refine ⟨pos,?_⟩
  rw [allowance,le_div_iff₀ (sub_pos.mpr clear)]
  apply (mul_le_mul_of_nonneg_left low (abs_nonneg _)).trans
  rw [← abs_of_pos pos,← abs_mul,eq]
  apply (abs_sub ..).trans
  rw [abs_mul]
  exact add_le_add (area_error p q v u position velocity) (mul_le_mul_of_nonneg_left d (abs_nonneg _))

/-- The interval can certify either flag including zero on the
    nonnegative side. Inside the uncertainty band there is no verdict. -/
theorem classify (p q v u : Vec) {e b : ℝ} (position : length (p-q) ≤ e)
    (velocity : length (v-u) ≤ b) (clear : margin q e < plan q q) (r : ℝ) :
    let a := degrees (allowance q u e b)
    let actual := read ⟨p,v⟩ r true
    let predicted := read ⟨q,u⟩ r true
    |actual.speed-predicted.speed| ≤ a ∧
    (predicted.speed+a < 0 → actual.retrograde = true) ∧
    (a ≤ predicted.speed → actual.retrograde = false) := by
  intro a actual predicted
  have eq : actual.speed-predicted.speed = degrees (longitudeRate p v-longitudeRate q u) := by
    simp [actual,predicted,read,degrees]; ring
  have h : |actual.speed-predicted.speed| ≤ a := by
    rw [eq,degrees,abs_div,abs_mul,abs_of_pos pi_pos,abs_of_pos (by norm_num : (0:ℝ) < 180)]
    exact div_le_div_of_nonneg_right
      (mul_le_mul_of_nonneg_right (rate_error p q v u position velocity clear).2 (by norm_num)) pi_pos.le
  obtain ⟨l,r'⟩ := abs_le.mp h
  refine ⟨h,?_,?_⟩
  · intro hn; exact decide_eq_true (show actual.speed < 0 by linarith)
  · intro hn; exact decide_eq_false (show ¬actual.speed < 0 by linarith)

end Principles.Direction
