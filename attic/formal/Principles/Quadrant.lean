import Principles.OneTurn
import Mathlib.Analysis.Real.Pi.Bounds

/-! No trigonometric oracle is needed even for the first rotation.
    The quadrant need not be uniquely determined at the seam. Any
    index works if the reduced argument and its error pass the test. -/
noncomputable section
namespace Principles.Rotor
open Real Complex

def quarter (k : ℤ) := (k:ℝ)*(π/2)
def index (x : ℝ) : ℤ := ⌊x/(π/2)+1/2⌋
def quadrant (k : ℤ) := I^(k%4)
def rotate (k : ℤ) (x : ℝ) := quadrant k * localTurn 20 x
def reduce (x : ℝ) := rotate (index x) (x-quarter (index x))

theorem quarter_turn (k : ℤ) : turn (quarter k) = quadrant k := by
  have pow : (I:ℂ)^(4:ℤ) = 1 := by
    change I^((4:ℕ):ℤ) = 1
    rw [zpow_natCast,show (4:ℕ)=2*2 by rfl,pow_mul,I_sq]
    norm_num
  unfold turn quarter quadrant
  push_cast
  rw [mul_assoc,Complex.exp_int_mul,Complex.exp_pi_div_two_mul_I]
  conv_lhs => rw [← Int.emod_add_mul_ediv k 4,zpow_add₀ Complex.I_ne_zero,zpow_mul,pow,one_zpow,mul_one]

theorem reduced (x : ℝ) : |x-quarter (index x)| ≤ 4/5 := by
  have p := Real.pi_pos
  have le : ((index x):ℝ) ≤ x/(π/2)+1/2 := Int.floor_le _
  have lt : x/(π/2)+1/2 < ((index x):ℝ)+1 := Int.lt_floor_add_one _
  have l := (le_div_iff₀ (show 0 < π/2 by positivity)).mp
    (show (index x:ℝ)-1/2 ≤ x/(π/2) by linarith)
  have r := (div_lt_iff₀ (show 0 < π/2 by positivity)).mp
    (show x/(π/2) < (index x:ℝ)+1/2 by linarith)
  unfold quarter
  exact abs_le.mpr ⟨by linarith [Real.pi_lt_d2],by linarith [Real.pi_lt_d2]⟩

theorem rotate_error (x : ℝ) (k : ℤ) (u : ℝ) (size : |u| ≤ 4/5) :
    ‖rotate k u-turn x‖ ≤ 5/10^21+|quarter k+u-x| := by
  have localBound : ‖localTurn 20 u-turn u‖ ≤ 5/10^21 :=
    (local_error (by decide : 0 < 20) size (by norm_num)).trans (by norm_num [trunc,Nat.factorial])
  have tr := dist_triangle (rotate k u) (turn (quarter k+u)) (turn x)
  simp only [dist_eq_norm_sub] at tr
  apply tr.trans
  apply add_le_add _ (chord _ _)
  rw [rotate,← quarter_turn,add,← mul_sub,norm_mul,unit,one_mul]
  exact localBound

theorem accurate (x : ℝ) : ‖reduce x-turn x‖ ≤ 1/10^20 := by
  apply (rotate_error x (index x) _ (reduced x)).trans
  rw [add_sub_cancel,sub_self,abs_zero]; norm_num

end Principles.Rotor

