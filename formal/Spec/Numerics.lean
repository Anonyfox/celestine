import Spec.Reals

/-!
# Numerics (rung 1)

Shared building blocks.

* `normDeg`: an angle in degrees reduced to `[0, 360)`, characterised by `normDeg_unique`.
  `normDeg_of_rem` is the runtime form: an exact remainder `r = x − 360k`, `|r| < 360` (IEEE
  `fmod`, JS `%`, OCaml `Float.rem` are exact), plus 360 when `r < 0`.
* `signedDeg`: the signed difference in `[-180, 180)`.
* `horner`: polynomial evaluation in `n` multiply-adds, equal to the power sum.
* `sinCosMul`: `sin (k x)`, `cos (k x)` from one `sin x`, `cos x` by repeated rotation, so a
  periodic series with integer multipliers costs one sin/cos per fundamental argument.
* `floor_div_of_near`: exact integer division by multiplication with a rounded-up reciprocal.

Statements are over the reals; binary64 rounding is clamped at runtime (`normDeg`) or measured
by the tests (the rotation recurrence).
-/

namespace Spec.Numerics

open Reals Classical

variable {R : Type} [Reals R]

/-- Degrees to radians. -/
def rad (d : R) : R := d * (pi / 180)

/-- An angle in degrees reduced to `[0, 360)`. -/
def normDeg (x : R) : R := x - 360 * (floor (x / 360) : R)

theorem normDeg_nonneg (x : R) : 0 ≤ normDeg x := by
  have := floor_le (x / 360); have : x = 360 * (x / 360) := by grind
  unfold normDeg; grind

theorem normDeg_lt (x : R) : normDeg x < 360 := by
  have := lt_floor_add_one (x / 360); have : x = 360 * (x / 360) := by grind
  unfold normDeg; grind

/-- `normDeg x` differs from `x` by whole turns. -/
theorem normDeg_congr (x : R) : ∃ k : Int, normDeg x = x - 360 * k := ⟨_, rfl⟩

/-- Any `y ∈ [0, 360)` congruent to `x` modulo 360 is `normDeg x`. -/
theorem normDeg_unique (x y : R) (k : Int) (h0 : 0 ≤ y) (h1 : y < 360) (hk : y = x - 360 * k) :
    normDeg x = y := by
  have : x = 360 * (x / 360) := by grind
  have : floor (x / 360) = k := floor_eq (by grind) (by grind)
  unfold normDeg; rw [this]; grind

/-- Runtime form: from an exact remainder `r = x − 360k` with `−360 < r < 360`. -/
theorem normDeg_of_rem (x r : R) (k : Int) (hk : r = x - 360 * k) (hlo : -360 < r) (hhi : r < 360) :
    normDeg x = if r < 0 then r + 360 else r := by
  split
  · exact normDeg_unique x (r + 360) (k - 1) (by grind) (by grind) (by rw [hk]; grind)
  · exact normDeg_unique x r k (by grind) hhi hk

/-- `normDeg` is invariant under whole turns. -/
theorem normDeg_add_turns (x : R) (k : Int) : normDeg (x + 360 * k) = normDeg x :=
  normDeg_unique _ _ (floor (x / 360) + k) (normDeg_nonneg x) (normDeg_lt x)
    (by unfold normDeg; grind)

/-- Signed angle difference in `[-180, 180)`. -/
def signedDeg (x : R) : R := normDeg (x + 180) - 180

theorem signedDeg_range (x : R) : -180 ≤ signedDeg x ∧ signedDeg x < 180 := by
  have := normDeg_nonneg (x + 180); have := normDeg_lt (x + 180); unfold signedDeg; grind

theorem signedDeg_congr (x : R) : ∃ k : Int, signedDeg x = x - 360 * k :=
  ⟨floor ((x + 180) / 360), by unfold signedDeg normDeg; grind⟩

/-- Horner evaluation of `c₀ + c₁ t + … + cₙ tⁿ` (ascending coefficients). -/
def horner : List R → R → R
  | [], _ => 0
  | c :: cs, t => c + t * horner cs t

/-- The power sum `Σ cᵢ t^(i+j)`. -/
def powSum : List R → R → Nat → R
  | [], _, _ => 0
  | c :: cs, t, j => c * t ^ j + powSum cs t (j + 1)

theorem horner_eq (cs : List R) (t : R) : horner cs t = powSum cs t 0 := by
  suffices ∀ j, powSum cs t j = t ^ j * horner cs t by rw [this]; grind
  induction cs with
  | nil => intro j; simp [powSum, horner]; grind
  | cons c cs ih => intro j; simp only [powSum, horner, ih]; grind

/-- `(sin (k x), cos (k x))` from `s = sin x`, `c = cos x` by repeated rotation. -/
def sinCosMul (s c : R) : Nat → R × R
  | 0 => (0, 1)
  | k + 1 =>
    let p := sinCosMul s c k
    (p.1 * c + p.2 * s, p.2 * c - p.1 * s)

theorem sinCosMul_eq (x : R) (k : Nat) :
    sinCosMul (sin x) (cos x) k = (sin (k * x), cos (k * x)) := by
  induction k with
  | zero => simp only [sinCosMul]; rw [show (((0 : Nat) : R) * x) = 0 by grind, sin_zero, cos_zero]
  | succ k ih =>
    simp only [sinCosMul, ih]
    rw [show (((k + 1 : Nat) : R) * x) = k * x + x by grind, sin_add, cos_add]

/-- Division by a constant as multiplication by its reciprocal rounded up: for an integer `n` and
`d > 0`, any `x` with `|x − n/d| < 1/d` that does not fall below `n/d` when `d ∣ n` has the exact
floor. In binary64, `x = fl(n · R)` with `R = succ(fl(1/d)) ≥ 1/d` meets both conditions for
`0 ≤ n < 2^51` (the product overshoots `n/d` by at most `n/d · 2^-51 < 1/d`, and rounding is
monotone, so an exact integer quotient is never undershot). -/
theorem floor_div_of_near (n d : Int) (hd : 0 < d) (x : R)
    (hnear : abs (x - (n : R) / d) < 1 / d) (hexact : n % d = 0 → (n : R) / d ≤ x) :
    floor x = n / d := by
  have hdR : (1 : R) ≤ d := by have := intCast_lt (R := R) hd; grind
  have hn : (n : R) = d * (n / d : Int) + (n % d : Int) := by
    have := congrArg (fun z : Int => (z : R)) (Int.mul_ediv_add_emod n d).symm; grind
  have hr0 : ((0 : Int) : R) ≤ (n % d : Int) := intCast_le (Int.emod_nonneg n (Int.ne_of_gt hd))
  have hrd : ((n % d : Int) : R) + 1 ≤ d := intCast_lt (Int.emod_lt_of_pos n hd)
  have hl := (le_abs (x - (n : R) / d)).2
  have hu := (le_abs (x - (n : R) / d)).1
  have hq : (n : R) / d = (n / d : Int) + ((n % d : Int) : R) / d := by rw [hn]; grind
  have hd0 : (0 : R) < d := by grind
  apply floor_eq
  · by_cases h0 : n % d = 0
    · have := hexact h0; rw [h0] at hq; grind
    · have h1 : ((1 : Int) : R) ≤ (n % d : Int) := intCast_le (by have := Int.emod_nonneg n (Int.ne_of_gt hd); omega)
      have := div_le_div h1 hd0
      grind
  · have := div_le_div hrd hd0
    have : (((n % d : Int) : R) + 1) / d = ((n % d : Int) : R) / d + 1 / d := by grind
    have : (d : R) / d = 1 := by grind
    grind

end Spec.Numerics
