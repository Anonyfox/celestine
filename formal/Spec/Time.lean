import Spec.Reals
import Spec.TimeCalendar

/-!
# Time scales (module 2)

Calendar arithmetic is in `Spec.Time.Calendar` (file `TimeCalendar.lean`). This file adds:

1. **Julian Date** of a civil label: the noon day number plus a linear sub-day term.
2. **Earth rotation physics for ΔT = TT − UT1.**
   * Kinematics: with ε = (ω − ω₀)/ω₀ the excess spin, `dΔT/dt = −ε`, so a constant spin
     acceleration k = ω̇/ω gives a parabola (`secular_deriv`).
   * Tidal braking: the lunar orbital angular momentum L = m n a² √(1−e²) with Kepler's law
     a³n² = μ depends on n alone, as n^(−1/3) (`ang_mom_kepler`, `ang_mom_deriv`). Conservation
     of Earth-spin + lunar-orbit angular momentum, the solar tide taking a fraction r on top,
     gives ω̇/ω = (1+r) · L/(3Cω) · ṅ/n (`tidal_rate`).
   * Post-glacial rebound: ΔA = ΔB at fixed trace gives ΔC = (2/3) M R² ΔJ₂
     (`trace_redistribution`); conservation of Cω gives ω̇/ω = −Ċ/C (`spin_conservation`).
   * The core–mantle part is a measured residual record, interpolated linearly (`interp`).
   * Beyond the record, the secular curve plus a relaxing residual rate (`extrap`).
3. **Inverting TT → UT1** by u ← T − g(u), g = ΔT/86400 in days: each step shrinks the error by
   the Lipschitz constant q of g (`inverse_step`), the solution is unique for q < 1
   (`inverse_unique`), two steps leave q² of the initial error (`inverse_two_steps`).
-/

namespace Spec.Time

open Reals Classical

variable {R : Type} [Reals R]

/-! ## Julian Date -/

/-- Julian Date of a civil label on the March-based calendar, with time of day `h` hours, `mi`
minutes, `s` seconds at zone offset `z` hours east. -/
def jd (g : Bool) (y m d : Int) (h mi s z : R) : R :=
  (Calendar.noon g y m d : R) + Calendar.subday h mi s z

/-- Linear in the clock: hours ≥ 24 roll into the next day exactly. -/
theorem jd_hour_rollover (g : Bool) (y m d : Int) (h mi s z : R) :
    jd g y m (d + 1) h mi s z = jd g y m d (h + 24) mi s z := by
  have : Calendar.noon g y m (d + 1) = Calendar.noon g y m d + 1 := by
    simp only [Calendar.noon]; omega
  unfold jd; rw [Calendar.hour_rollover, this]; grind

/-- J2000.0 = 2000-01-01 12:00 (March-based 1999, month 10). -/
theorem jd_j2000 : jd true 1999 10 1 (12 : R) 0 0 0 = 2451545 := by
  unfold jd Calendar.subday; rw [Calendar.epoch]; grind

/-- Julian centuries of 36525 days from J2000. -/
def centuries (j : R) : R := (j - 2451545) / 36525

/-! ## Earth rotation: kinematics -/

/-- Secular ΔT for a constant spin acceleration: `c/2 · (t − t₀)²` seconds, t in years, `t₀` the
epoch of an 86400 SI-second mean solar day. -/
def secular (c t₀ t : R) : R := c / 2 * ((t - t₀) * (t - t₀))

private theorem deriv_sub_const (a x : R) : HasDeriv (fun t => t - a) 1 x := by
  have := deriv_add (deriv_id x) (deriv_const (-a) x)
  rw [show (1 : R) + 0 = 1 by grind] at this
  exact deriv_congr (fun t => by grind) this

/-- Its rate is `c (t − t₀)`: constant ω̇/ω, with `c = −(ω̇/ω)·secondsPerYear` (`accel`). -/
theorem secular_deriv (c t₀ t : R) : HasDeriv (secular c t₀) (c * (t - t₀)) t := by
  have h := deriv_mul (deriv_const (c / 2) t)
    (deriv_mul (deriv_sub_const t₀ t) (deriv_sub_const t₀ t))
  rw [show 0 * ((t - t₀) * (t - t₀)) + c / 2 * (1 * (t - t₀) + (t - t₀) * 1) = c * (t - t₀) by
    grind] at h
  exact deriv_congr (fun _ => rfl) h

/-- Seconds per Julian year. -/
def secondsPerYear : R := 31557600

/-- The parabola coefficient from a fractional spin acceleration `k` (per year). -/
def accel (k : R) : R := -k * secondsPerYear

/-! ## Tidal braking -/

/-- Kepler: with a³n² = μ, the orbital `n a²` depends on `n` alone: (n a²)³ = μ²/n. -/
theorem ang_mom_kepler (n a μ : R) (hn : n ≠ 0) (hk : a ^ 3 * n ^ 2 = μ) :
    (n * a ^ 2) ^ 3 = μ ^ 2 / n := by
  subst hk; grind

/-- Orbital angular momentum as a function of mean motion: `K · n^(−1/3)`,
K = m √(1−e²) μ^(2/3). -/
def angMom (K n : R) : R := K * rpow n (-(1 / 3))

/-- dL/dn = −L/(3n). -/
theorem ang_mom_deriv (K n : R) (hn : 0 < n) :
    HasDeriv (angMom K) (-(angMom K n) / (3 * n)) n := by
  have h := deriv_mul (deriv_const K n) (deriv_rpow (-(1 / 3)) n hn)
  have e := rpow_add n (-(1 / 3) - 1) 1 hn
  rw [rpow_one n hn, show -(1 / 3) - 1 + 1 = (-(1 / 3) : R) by grind] at e
  rw [show 0 * rpow n (-(1 / 3)) + K * (-(1 / 3) * rpow n (-(1 / 3) - 1))
    = -(K * rpow n (-(1 / 3))) / (3 * n) by rw [e]; grind] at h
  exact deriv_congr (fun _ => rfl) h

/-- Spin acceleration of Earth from tidal transfer to the lunar orbit, the solar tide adding the
fraction `r`: `C ω̇ = −(1 + r) L̇` with `L̇ = −L ṅ/(3n)` (`tidal_rate`). -/
def tidalRate (r L C ω n ndot : R) : R := (1 + r) * L / (3 * C * ω) * (ndot / n)

theorem tidal_rate (r L C ω n ndot : R) (hC : C ≠ 0) (hω : ω ≠ 0) (hn : n ≠ 0) :
    C * (ω * tidalRate r L C ω n ndot) = -(1 + r) * (-L * ndot / (3 * n)) := by
  unfold tidalRate; grind

/-- Equal-lag solar/lunar torque ratio: each tidal torque scales with the square of the tidal
field μ/a³ (`μS`, `aS` Sun; `μM`, `aM` Moon). -/
def solarRatio (μS aS μM aM : R) : R := (μS / aS ^ 3 / (μM / aM ^ 3)) ^ 2

/-! ## Post-glacial rebound -/

/-- ΔA = ΔB at unchanged trace: ΔJ₂·MR² = ΔC − (ΔA+ΔB)/2 = (3/2)ΔC. -/
theorem trace_redistribution (dA dC dJ2MR2 : R) (htrace : dA + dA + dC = 0)
    (hJ : dJ2MR2 = dC - (dA + dA) / 2) : dC = 2 / 3 * dJ2MR2 := by
  grind

/-- Spin conservation `C ω = const`: ω̇/ω = −Ċ/C. -/
theorem spin_conservation (C ω Cdot ωdot : R) (hC : C ≠ 0) (hω : ω ≠ 0)
    (h : Cdot * ω + C * ωdot = 0) : ωdot / ω = -(Cdot / C) := by
  have : ωdot = -(Cdot * ω) / C := by grind
  grind

/-! ## Measured residual record -/

/-- Linear interpolation between knots `(t₀, r₀)` and `(t₁, r₁)`. -/
def interp (t₀ r₀ t₁ r₁ t : R) : R := r₀ + (r₁ - r₀) * ((t - t₀) / (t₁ - t₀))

theorem interp_knots (t₀ r₀ t₁ r₁ : R) (h : t₀ ≠ t₁) :
    interp t₀ r₀ t₁ r₁ t₀ = r₀ ∧ interp t₀ r₀ t₁ r₁ t₁ = r₁ := by
  have : t₁ - t₀ ≠ 0 := by grind
  unfold interp; constructor <;> grind

/-- Between knots the interpolant lies between the knot values. -/
theorem interp_between (t₀ r₀ t₁ r₁ t : R) (h01 : t₀ < t₁) (ht0 : t₀ ≤ t) (ht1 : t ≤ t₁) :
    (interp t₀ r₀ t₁ r₁ t - r₀) * (interp t₀ r₀ t₁ r₁ t - r₁) ≤ 0 := by
  have hd : 0 < t₁ - t₀ := by grind
  have w0 := div_le_div (show 0 ≤ t - t₀ by grind) hd
  have w1 := div_le_div (show t - t₀ ≤ t₁ - t₀ by grind) hd
  have e : (t₁ - t₀) / (t₁ - t₀) = 1 := by grind
  have := mul_nonneg' (sq_nonneg' (r₁ - r₀))
    (mul_nonneg' (show 0 ≤ (t - t₀) / (t₁ - t₀) by grind) (show 0 ≤ 1 - (t - t₀) / (t₁ - t₀) by grind))
  unfold interp; grind

/-- The interpolant is Lipschitz with the segment slope. -/
theorem interp_lipschitz (t₀ r₀ t₁ r₁ a b : R) :
    abs (interp t₀ r₀ t₁ r₁ a - interp t₀ r₀ t₁ r₁ b) = abs ((r₁ - r₀) / (t₁ - t₀)) * abs (a - b) := by
  rw [← abs_mul]; unfold interp; congr 1; grind

/-! ## Inverse TT → UT1 -/

/-- One fixed-point step shrinks the error by the Lipschitz constant `q` of `g`. -/
theorem inverse_step (g : R → R) (q T u ustar : R)
    (hlip : abs (g u - g ustar) ≤ q * abs (u - ustar)) (hfix : ustar = T - g ustar) :
    abs ((T - g u) - ustar) ≤ q * abs (u - ustar) := by
  rw [show (T - g u) - ustar = -(g u - g ustar) by grind, abs_neg]; exact hlip

/-- With q < 1 the solution of `u + g u = T` is unique. -/
theorem inverse_unique (g : R → R) (q T u v : R) (hq : q < 1)
    (hlip : abs (g u - g v) ≤ q * abs (u - v)) (hu : u + g u = T) (hv : v + g v = T) : u = v := by
  rw [show g u - g v = -(u - v) by grind, abs_neg] at hlip
  have h0 := abs_nonneg (u - v)
  have : abs (u - v) = 0 := Classical.byContradiction fun c =>
    absurd (mul_pos' (show 0 < 1 - q by grind) (show 0 < abs (u - v) by grind)) (by grind)
  have := le_abs (u - v); grind

/-- Two steps from `u₀ = T`: error ≤ q² · |g u*|. -/
theorem inverse_two_steps (g : R → R) (q T ustar : R) (hq : 0 ≤ q)
    (hlip : ∀ a b, abs (g a - g b) ≤ q * abs (a - b)) (hfix : ustar = T - g ustar) :
    abs ((T - g (T - g T)) - ustar) ≤ q ^ 2 * abs (g ustar) := by
  have h1 := inverse_step g q T T ustar (hlip _ _) hfix
  have h2 := inverse_step g q T (T - g T) ustar (hlip _ _) hfix
  rw [show T - ustar = g ustar by grind] at h1
  have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left h1 hq
  grind

/-! ## Beyond the record -/

/-- ΔT outside the measured record, joined at the record end `tₑ` (value `Dₑ`, measured slope
`sₑ`): the secular curve plus the residual rate `sₑ − P'(tₑ)` relaxing over the signed time
constant `τ` (τ > 0 after the record end, τ < 0 before its start). -/
def extrap (c t₀ τ tₑ Dₑ sₑ t : R) : R :=
  Dₑ + (secular c t₀ t - secular c t₀ tₑ) + (sₑ - c * (tₑ - t₀)) * τ * (1 - exp (-((t - tₑ) / τ)))

theorem extrap_value (c t₀ τ tₑ Dₑ sₑ : R) : extrap c t₀ τ tₑ Dₑ sₑ tₑ = Dₑ := by
  unfold extrap; rw [show -((tₑ - tₑ) / τ) = (0 : R) by grind, exp_zero]; grind

/-- The slope is continuous at the join: it equals the measured slope `sₑ`. -/
theorem extrap_slope (c t₀ τ tₑ Dₑ sₑ : R) (hτ : τ ≠ 0) :
    HasDeriv (extrap c t₀ τ tₑ Dₑ sₑ) sₑ tₑ := by
  have hi := deriv_neg (deriv_mul (deriv_sub_const tₑ tₑ) (deriv_const τ⁻¹ tₑ))
  have hE := deriv_comp (deriv_exp _) hi
  rw [show -((tₑ - tₑ) * τ⁻¹) = (0 : R) by grind, exp_zero] at hE
  have h := deriv_add (deriv_add (deriv_const Dₑ tₑ)
      (deriv_add (secular_deriv c t₀ tₑ) (deriv_const (-secular c t₀ tₑ) tₑ)))
    (deriv_mul (deriv_const ((sₑ - c * (tₑ - t₀)) * τ) tₑ)
      (deriv_add (deriv_const 1 tₑ) (deriv_neg hE)))
  have e : (0 : R) + (c * (tₑ - t₀) + 0) + (0 * (1 + -exp (-((tₑ - tₑ) * τ⁻¹))) +
      (sₑ - c * (tₑ - t₀)) * τ * (0 + -(1 * -(1 * τ⁻¹ + (tₑ - tₑ) * 0)))) = sₑ := by
    rw [show -((tₑ - tₑ) * τ⁻¹) = (0 : R) by grind, exp_zero]; grind
  rw [e] at h
  exact deriv_congr (fun t => by unfold extrap; grind) h

/-- The residual term never exceeds `|sₑ − P'(tₑ)| · |τ|` (for t on the τ side). -/
theorem extrap_residual_bound (s τ x : R) (hx : 0 ≤ x / τ) :
    abs (s * τ * (1 - exp (-(x / τ)))) ≤ abs s * abs τ := by
  have h1 : exp (-(x / τ)) ≤ 1 := by
    rw [← exp_zero]
    by_cases h : x / τ = 0
    · rw [h]; grind
    · exact Std.le_of_lt (strict_mono (fun t _ _ => deriv_exp t) (fun t _ _ => exp_pos t)
        (Std.le_refl _) (show -(x / τ) < 0 by grind) (Std.le_refl _))
  have := exp_pos (-(x / τ))
  rw [abs_mul, abs_mul, abs_of_nonneg (show 0 ≤ 1 - exp (-(x / τ)) by grind)]
  have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left (show 1 - exp (-(x / τ)) ≤ 1 by grind)
    (mul_nonneg' (abs_nonneg s) (abs_nonneg τ))
  grind

end Spec.Time
