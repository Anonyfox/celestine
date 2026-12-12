import Celestine.AngleConstant
import Mathlib.Analysis.SpecialFunctions.Trigonometric.Basic
import Mathlib.Tactic.Ring

namespace Celestine.HarmonicPhase

/-- The two binary64 words used by Harmonics.remainder, expressed exactly. -/
noncomputable def high : ℝ := 1686629713 / 536870912
noncomputable def low : ℝ := 4701928774853425 / 38685626227668133590597632

-- Build directed rational witnesses for mathlib's nested-radical π bounds.
-- At each step b/D encloses sqrt(2+a/D). The integer square root rounds
-- down, and adding one rounds up. Mathlib checks each rational inequality.
open Lean Elab Tactic in
private def piWitness (upperPi : Bool) : TacticM Unit := do
  let den := 10^65
  let mut a := 0
  let mut terms := #[]
  for _ in [:51] do
    a := Nat.sqrt ((2*den+a)*den) + (if upperPi then 0 else 1)
    terms := terms.push (← `($(quote a) / $(quote den)))
  if upperPi then evalTactic (← `(tactic| pi_upper_bound [$terms,*]))
  else evalTactic (← `(tactic| pi_lower_bound [$terms,*]))

set_option maxHeartbeats 2000000 in
theorem split_pi_precise : |Real.pi - (high + low)| < 1 / 10^26 := by
  have lower : (3.1415926535897932384626433832 : ℝ) < Real.pi := by run_tac piWitness false
  have upper : Real.pi < (3.1415926535897932384626433833 : ℝ) := by run_tac piWitness true
  rw [abs_lt]; unfold high low; constructor <;> linarith

theorem split_pi : |Real.pi - (high + low)| < 1 / 10^20 := by
  rw [abs_lt]
  unfold high low
  constructor <;> linarith [Real.pi_gt_d20, Real.pi_lt_d20]

/-- Every integer reduction index preserves the phase with this sign.
    Selecting a nearby index matters for the polynomial's domain. -/
theorem phase (x : ℝ) (n : ℤ) :
    Real.sin x = (-1 : ℝ)^n * Real.sin (x-n*Real.pi) ∧
    Real.cos x = (-1 : ℝ)^n * Real.cos (x-n*Real.pi) := by
  have hx : x-n*Real.pi+n*Real.pi = x := by ring
  exact ⟨by simpa only [hx] using Real.sin_add_int_mul_pi (x-n*Real.pi) n,
         by simpa only [hx] using Real.cos_add_int_mul_pi (x-n*Real.pi) n⟩

/-- Separate the split constant's error from rounding in the actual
    multiplications and subtractions. All quantities are in radians. -/
theorem remainder_error (x n r arithmetic : ℝ)
    (evaluated : |r - (x - n*high - n*low)| ≤ arithmetic) :
    |r - (x - n*Real.pi)| ≤ arithmetic + |n| / 10^20 := by
  have e : r - (x - n*Real.pi) =
      (r - (x - n*high - n*low)) + n*(Real.pi-(high+low)) := by ring
  rw [e]
  calc
    _ ≤ _ := abs_add_le _ _
    _ ≤ arithmetic + |n| / 10^20 := by
      rw [abs_mul, div_eq_mul_inv]
      exact add_le_add evaluated (mul_le_mul_of_nonneg_left (by simpa only [one_div] using split_pi.le) (abs_nonneg n))

end Celestine.HarmonicPhase
