import Mathlib.Analysis.Real.Pi.Bounds
import Mathlib.Tactic.Linarith

namespace Celestine

/-- 0x1.921fb54442d18p+1, the common OCaml and JS binary64 value of π.
    Its neighbors are 2^-51 apart. The strict half-spacing bound gives
    a unique nearest value for angular-unit conversions on both targets. -/
theorem pi_binary64 : |Real.pi - 884279719003555/281474976710656| < 1/2^52 := by
  rw [abs_lt]
  constructor <;> linarith [Real.pi_gt_d20, Real.pi_lt_d20]

/-- The decimal literal in Angular_geometry rounds to that same bit pattern. -/
theorem pi_literal : |(3.141592653589793 : ℚ) - 884279719003555/281474976710656| < 1/2^52 := by
  norm_num

/-- On a binary64 magnitude, the exponent excludes both infinities and
    NaNs exactly at the positive infinity encoding. On IEEE ordered values
    this is abs(x) < +∞; comparisons with a NaN are false. -/
theorem finite_magnitude (m : ℕ) :
    m / 2^52 < 2047 ↔ m < 0x7ff0000000000000 := by
  rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 2^52)]
  rfl

end Celestine
