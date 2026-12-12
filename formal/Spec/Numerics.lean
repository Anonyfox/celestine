import Mathlib

/-!
# Numerics (rung 1)

Shared building blocks for every later module.

* `normDeg`: an angle in degrees reduced to `[0, 360)`. `normDeg_unique` characterises it, and
  `normDeg_of_rem` justifies the runtime form: an exact remainder `r = x - 360·k` with
  `|r| < 360` (IEEE `fmod`, JavaScript `%`, OCaml `Float.rem` are exact), plus one addition
  of 360 when `r < 0`.
* `signedDeg`: the signed difference in `[-180, 180)`.
* `horner`: polynomial evaluation in `n` multiply-adds, equal to the power sum.
* `sinCosMul`: `sin (k x)`, `cos (k x)` for `k = 0, 1, 2, …` from one `sin x`, `cos x` by
  repeated rotation (4 multiplications, 2 additions per step, no transcendental calls).
  This is the identity that lets periodic series with integer argument multipliers
  (nutation, lunar theory, VSOP87 written in mean longitudes) be evaluated with one sin/cos
  per fundamental argument instead of one per term.

Arithmetic: statements are over ℝ. Binary64 rounding is not covered here; the runtime
clamps the single rounding in `normDeg` (see `ocaml/lib/numerics.ml`) and the rotation
recurrence's rounding growth is measured by the tests, not proven.
-/

namespace Spec.Numerics

open Real

/-- Degrees per turn. -/
def turn : ℝ := 360

/-- Degrees to radians. -/
noncomputable def rad (d : ℝ) : ℝ := d * (π / 180)

/-- An angle in degrees reduced to `[0, 360)`. -/
noncomputable def normDeg (x : ℝ) : ℝ := turn * Int.fract (x / turn)

theorem normDeg_nonneg (x : ℝ) : 0 ≤ normDeg x := by
  unfold normDeg turn
  have := Int.fract_nonneg (x / 360)
  positivity

theorem normDeg_lt (x : ℝ) : normDeg x < 360 := by
  unfold normDeg turn
  have := Int.fract_lt_one (x / 360)
  linarith

/-- `normDeg x` differs from `x` by whole turns. -/
theorem normDeg_congr (x : ℝ) : ∃ k : ℤ, normDeg x = x - 360 * k := by
  refine ⟨⌊x / 360⌋, ?_⟩
  unfold normDeg turn
  rw [Int.fract]
  field_simp

/-- The textbook form `x - 360 ⌊x/360⌋`. -/
theorem normDeg_eq_floor (x : ℝ) : normDeg x = x - 360 * ⌊x / 360⌋ := by
  unfold normDeg turn
  rw [Int.fract]
  field_simp

/-- Uniqueness: any `y ∈ [0, 360)` congruent to `x` modulo 360 is `normDeg x`. -/
theorem normDeg_unique (x y : ℝ) (k : ℤ) (h0 : 0 ≤ y) (h1 : y < 360) (hk : y = x - 360 * k) :
    normDeg x = y := by
  unfold normDeg turn
  have hf : Int.fract (x / 360) = y / 360 := by
    rw [Int.fract_eq_iff]
    refine ⟨by positivity, by linarith [show y / 360 < 1 by rw [div_lt_one] <;> linarith], k, ?_⟩
    rw [hk]
    field_simp
    ring
  rw [hf]
  field_simp

/-- Runtime form: from an exact remainder `r = x - 360 k` with `-360 < r < 360`,
`normDeg x = r` if `r ≥ 0` and `r + 360` otherwise. -/
theorem normDeg_of_rem (x r : ℝ) (k : ℤ) (hk : r = x - 360 * k) (hlo : -360 < r) (hhi : r < 360) :
    normDeg x = if r < 0 then r + 360 else r := by
  split_ifs with h
  · exact normDeg_unique x (r + 360) (k - 1) (by linarith) (by linarith) (by rw [hk]; push_cast; ring)
  · exact normDeg_unique x r k (by linarith) hhi hk

/-- `normDeg` is invariant under whole turns. -/
theorem normDeg_add_turns (x : ℝ) (k : ℤ) : normDeg (x + 360 * k) = normDeg x := by
  obtain ⟨j, hj⟩ := normDeg_congr x
  exact normDeg_unique _ _ (j + k) (normDeg_nonneg x) (normDeg_lt x) (by rw [hj]; push_cast; ring)

/-- Signed angle difference in `[-180, 180)`. -/
noncomputable def signedDeg (x : ℝ) : ℝ := normDeg (x + 180) - 180

theorem signedDeg_range (x : ℝ) : -180 ≤ signedDeg x ∧ signedDeg x < 180 := by
  unfold signedDeg
  constructor <;> linarith [normDeg_nonneg (x + 180), normDeg_lt (x + 180)]

theorem signedDeg_congr (x : ℝ) : ∃ k : ℤ, signedDeg x = x - 360 * k := by
  obtain ⟨k, hk⟩ := normDeg_congr (x + 180)
  exact ⟨k, by unfold signedDeg; rw [hk]; ring⟩

/-- Horner evaluation of `c₀ + c₁ t + … + cₙ tⁿ` (coefficients in ascending order). -/
def horner : List ℝ → ℝ → ℝ
  | [], _ => 0
  | c :: cs, t => c + t * horner cs t

theorem horner_eq (cs : List ℝ) (t : ℝ) :
    horner cs t = ∑ i ∈ Finset.range cs.length, cs.getD i 0 * t ^ i := by
  induction cs with
  | nil => simp [horner]
  | cons c cs ih =>
    rw [horner, ih, List.length_cons, Finset.sum_range_succ', Finset.mul_sum]
    simp only [List.getD_cons_succ, List.getD_cons_zero, pow_zero, mul_one, pow_succ]
    rw [add_comm]
    congr 1
    refine Finset.sum_congr rfl fun i _ => by ring

/-- `(sin (k x), cos (k x))` from `s = sin x`, `c = cos x` by repeated rotation. -/
def sinCosMul (s c : ℝ) : ℕ → ℝ × ℝ
  | 0 => (0, 1)
  | k + 1 =>
    let p := sinCosMul s c k
    (p.1 * c + p.2 * s, p.2 * c - p.1 * s)

theorem sinCosMul_eq (x : ℝ) (k : ℕ) :
    sinCosMul (sin x) (cos x) k = (sin (k * x), cos (k * x)) := by
  induction k with
  | zero => simp [sinCosMul]
  | succ k ih =>
    simp only [sinCosMul, ih]
    push_cast
    rw [add_mul, one_mul, sin_add, cos_add]

/-- Negative multiples follow by symmetry. -/
theorem sinCos_neg (y : ℝ) : sin (-y) = -sin y ∧ cos (-y) = cos y := ⟨sin_neg y, cos_neg y⟩

/-- Combining two fundamental arguments costs products only (angle addition). -/
theorem sinCos_add (a b : ℝ) :
    sin (a + b) = sin a * cos b + cos a * sin b ∧ cos (a + b) = cos a * cos b - sin a * sin b :=
  ⟨sin_add a b, cos_add a b⟩

/-- Division by a constant as multiplication by its reciprocal rounded up: for an integer `n` and
`d > 0`, any `x` with `|x − n/d| < 1/d` that does not fall below `n/d` when `d ∣ n` has the exact
floor. In binary64, `x = fl(n · R)` with `R = succ(fl(1/d)) ≥ 1/d` meets both conditions for
`0 ≤ n < 2^51` (the product overshoots `n/d` by at most `n/d · 2^-51 < 1/d`, and rounding is
monotone, so an exact integer quotient is never undershot). -/
theorem floor_div_of_near (n d : ℤ) (hd : 0 < d) (x : ℝ)
    (hnear : |x - (n : ℝ) / d| < 1 / d) (hexact : n % d = 0 → (n : ℝ) / d ≤ x) :
    ⌊x⌋ = n / d := by
  have hdR : (0 : ℝ) < d := by exact_mod_cast hd
  set q := n / d
  set r := n % d
  have hn : (n : ℝ) = d * q + r := by exact_mod_cast (Int.mul_ediv_add_emod n d).symm
  have hr0 : 0 ≤ r := Int.emod_nonneg n hd.ne'
  have hrd : r < d := Int.emod_lt_of_pos n hd
  have hq : (n : ℝ) / d = q + r / d := by rw [hn]; field_simp
  obtain ⟨hl, hu⟩ := abs_lt.mp hnear
  rw [Int.floor_eq_iff]
  have hrd' : (r : ℝ) + 1 ≤ d := by exact_mod_cast hrd
  have upper : x < q + 1 := by
    have : (r : ℝ) / d + 1 / d ≤ 1 := by rw [← add_div, div_le_one hdR]; linarith
    linarith
  refine ⟨?_, upper⟩
  by_cases h0 : r = 0
  · have := hexact h0
    rw [hq, h0] at this
    simpa using this
  · have h1 : (1 : ℝ) ≤ r := by exact_mod_cast (show 1 ≤ r by omega)
    have : (1 : ℝ) / d ≤ r / d := div_le_div_of_nonneg_right h1 hdR.le
    linarith

end Spec.Numerics
