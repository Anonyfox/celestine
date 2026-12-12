import Mathlib
import Spec.TimeCalendar

/-!
# Time scales (module 2)

Calendar arithmetic is in `Spec.TimeCalendar`. This file adds:

1. **Julian Date** of a civil label: the noon day number plus a linear sub-day term.
2. **Earth rotation physics for ΔT = TT − UT1.**
   * Kinematics: with ε = (ω − ω₀)/ω₀ the excess spin, `dΔT/dt = −ε`, so a constant spin
     acceleration k = ω̇/ω gives a parabola (`secular_deriv`).
   * Tidal braking: the lunar orbital angular momentum L = m n a² √(1−e²) with Kepler's law
     a³n² = μ depends on n alone, as n^(−1/3) (`ang_mom_kepler`, `ang_mom_deriv`). Conservation
     of Earth-spin + lunar-orbit angular momentum, with the solar tide taking a fraction r on top
     (it moves Earth's spin into Earth's orbit, not the Moon's), gives
     ω̇/ω = (1+r) · L/(3Cω) · ṅ/n (`tidal_rate`).
   * Post-glacial rebound: redistributing mass with ΔA = ΔB and fixed trace gives
     ΔC = (2/3) M R² ΔJ₂ (`trace_redistribution`); conservation of Cω gives ω̇/ω = −Ċ/C.
   * The unpredictable part (core–mantle coupling) is a measured residual record R(t),
     interpolated linearly (`interp_between`); ΔT = P(t) + R(t).
3. **Inverting TT → UT1** by the fixed-point step u ← T − g(u), g = ΔT/86400 in days.
   If g is q-Lipschitz, each step shrinks the error by q (`inverse_step`), the solution is
   unique when q < 1 (`inverse_unique`), and two steps give q² times the initial error
   (`inverse_two_steps`).

Over ℝ; binary64 rounding is measured by the tests.
-/

namespace Spec.Time

open Real

/-! ## Julian Date -/

/-- Julian Date of a civil label on the March-based calendar (`Calendar.noon`), with the time of
day `h` hours, `mi` minutes, `s` seconds at zone offset `z` hours east. Linear in the clock, so
hours ≥ 24 and any offset are exact without normalisation. -/
noncomputable def jd (g : Bool) (y m d : ℤ) (h mi s z : ℝ) : ℝ :=
  (Calendar.noon g y m d : ℝ) + Calendar.subday h mi s z

theorem jd_hour_rollover (g : Bool) (y m d : ℤ) (h mi s z : ℝ) :
    jd g y m (d + 1) h mi s z = jd g y m d (h + 24) mi s z := by
  unfold jd
  rw [Calendar.hour_rollover]
  simp [Calendar.noon]
  ring

/-- J2000.0 = 2000-01-01 12:00 (March-based 1999, month 10). -/
theorem jd_j2000 : jd true 1999 10 1 12 0 0 0 = 2451545 := by
  unfold jd Calendar.subday
  rw [Calendar.epoch]
  norm_num

/-- Julian centuries of 36525 days from J2000. -/
noncomputable def centuries (j : ℝ) : ℝ := (j - 2451545) / 36525

/-! ## Earth rotation: kinematics -/

/-- Secular part of ΔT for a constant spin acceleration: `c/2 · (t − t₀)²` seconds, t in years.
`t₀` is the epoch where the mean solar day equalled 86400 SI seconds; the linear and constant
parts are carried by the measured residual record. -/
noncomputable def secular (c t₀ t : ℝ) : ℝ := c / 2 * (t - t₀) ^ 2

/-- Its rate is `c (t − t₀)`: a linearly growing excess day length, i.e. constant ω̇/ω. With
ε the fractional spin excess, dΔT/dt = −ε·(seconds per year), so `c = −(ω̇/ω)·secondsPerYear`. -/
theorem secular_deriv (c t₀ t : ℝ) : HasDerivAt (secular c t₀) (c * (t - t₀)) t := by
  unfold secular
  have h := ((hasDerivAt_id t).sub_const t₀).pow 2
  convert h.const_mul (c / 2) using 1
  simp
  ring

/-- Seconds per Julian year. -/
def secondsPerYear : ℝ := 31557600

/-- The parabola coefficient from a fractional spin acceleration `k` (per year). -/
noncomputable def accel (k : ℝ) : ℝ := -k * secondsPerYear

/-! ## Tidal braking -/

/-- Kepler: with a³n² = μ, the orbital `n a²` depends on `n` alone: (n a²)³ = μ²/n. -/
theorem ang_mom_kepler (n a μ : ℝ) (hn : 0 < n) (hk : a ^ 3 * n ^ 2 = μ) :
    (n * a ^ 2) ^ 3 = μ ^ 2 / n := by
  rw [← hk]
  field_simp

/-- Orbital angular momentum as a function of mean motion: `K · n^(−1/3)` with
K = m √(1−e²) μ^(2/3). -/
noncomputable def angMom (K n : ℝ) : ℝ := K * n ^ (-(1 / 3 : ℝ))

/-- dL/dn = −L/(3n). -/
theorem ang_mom_deriv (K n : ℝ) (hn : 0 < n) :
    HasDerivAt (angMom K) (-(angMom K n) / (3 * n)) n := by
  unfold angMom
  have h := (Real.hasDerivAt_rpow_const (p := -(1 / 3 : ℝ)) (Or.inl hn.ne')).const_mul K
  convert h using 1
  rw [show -(1 / 3 : ℝ) - 1 = -(1 / 3) - 1 by ring, Real.rpow_sub hn, Real.rpow_one]
  field_simp

/-- Spin acceleration of Earth from tidal transfer to the lunar orbit, the solar tide adding the
fraction `r`: `C ω̇ = −(1 + r) L̇` with `L̇ = −L ṅ/(3n)`. -/
noncomputable def tidalRate (r L C ω n ndot : ℝ) : ℝ := (1 + r) * L / (3 * C * ω) * (ndot / n)

theorem tidal_rate (r L C ω n ndot : ℝ) (hC : C ≠ 0) (hω : ω ≠ 0) (hn : n ≠ 0) :
    C * (ω * tidalRate r L C ω n ndot) = -(1 + r) * (-L * ndot / (3 * n)) := by
  unfold tidalRate
  field_simp

/-- Equal-lag solar/lunar torque ratio: the tidal torque scales with the square of the tidal
field μ/a³ of each body (`μS`, `aS` Sun; `μM`, `aM` Moon). A modelling assumption, stated. -/
noncomputable def solarRatio (μS aS μM aM : ℝ) : ℝ := (μS / aS ^ 3 / (μM / aM ^ 3)) ^ 2

/-! ## Post-glacial rebound -/

/-- Mass redistribution with ΔA = ΔB and unchanged trace: ΔJ₂·MR² = ΔC − (ΔA+ΔB)/2 = (3/2)ΔC. -/
theorem trace_redistribution (dA dC dJ2MR2 : ℝ) (htrace : dA + dA + dC = 0)
    (hJ : dJ2MR2 = dC - (dA + dA) / 2) : dC = 2 / 3 * dJ2MR2 := by
  rw [hJ]
  linarith

/-- Spin conservation `C ω = const`: ω̇/ω = −Ċ/C. -/
theorem spin_conservation (C ω Cdot ωdot : ℝ) (hC : C ≠ 0) (hω : ω ≠ 0)
    (h : Cdot * ω + C * ωdot = 0) : ωdot / ω = -(Cdot / C) := by
  field_simp
  linarith

/-! ## Measured residual record -/

/-- Linear interpolation between knots `(t₀, r₀)` and `(t₁, r₁)`. -/
noncomputable def interp (t₀ r₀ t₁ r₁ t : ℝ) : ℝ := r₀ + (r₁ - r₀) * ((t - t₀) / (t₁ - t₀))

theorem interp_left (t₀ r₀ t₁ r₁ : ℝ) : interp t₀ r₀ t₁ r₁ t₀ = r₀ := by
  simp [interp]

theorem interp_right (t₀ r₀ t₁ r₁ : ℝ) (h : t₀ ≠ t₁) : interp t₀ r₀ t₁ r₁ t₁ = r₁ := by
  have : t₁ - t₀ ≠ 0 := sub_ne_zero.mpr (Ne.symm h)
  simp [interp, div_self this]

/-- Between knots the interpolant stays between the knot values. -/
theorem interp_between (t₀ r₀ t₁ r₁ t : ℝ) (h01 : t₀ < t₁) (ht0 : t₀ ≤ t) (ht1 : t ≤ t₁) :
    min r₀ r₁ ≤ interp t₀ r₀ t₁ r₁ t ∧ interp t₀ r₀ t₁ r₁ t ≤ max r₀ r₁ := by
  have hw0 : 0 ≤ (t - t₀) / (t₁ - t₀) := div_nonneg (by linarith) (by linarith)
  have hw1 : (t - t₀) / (t₁ - t₀) ≤ 1 := (div_le_one (by linarith)).mpr (by linarith)
  unfold interp
  constructor
  · rcases le_total r₀ r₁ with h | h
    · rw [min_eq_left h]; nlinarith
    · rw [min_eq_right h]; nlinarith
  · rcases le_total r₀ r₁ with h | h
    · rw [max_eq_right h]; nlinarith
    · rw [max_eq_left h]; nlinarith

/-- The interpolant is Lipschitz with the segment slope. -/
theorem interp_lipschitz (t₀ r₀ t₁ r₁ a b : ℝ) :
    |interp t₀ r₀ t₁ r₁ a - interp t₀ r₀ t₁ r₁ b| = |(r₁ - r₀) / (t₁ - t₀)| * |a - b| := by
  unfold interp
  rw [← abs_mul]
  congr 1
  ring

/-! ## Inverse TT → UT1 -/

/-- One fixed-point step shrinks the error by the Lipschitz constant `q` of `g`. -/
theorem inverse_step (g : ℝ → ℝ) (q T u ustar : ℝ)
    (hlip : |g u - g ustar| ≤ q * |u - ustar|) (hfix : ustar = T - g ustar) :
    |(T - g u) - ustar| ≤ q * |u - ustar| := by
  have : (T - g u) - ustar = -(g u - g ustar) := by linarith
  rw [this, abs_neg]
  exact hlip

/-- With q < 1 the solution of `u + g u = T` is unique. -/
theorem inverse_unique (g : ℝ → ℝ) (q T u v : ℝ) (hq : q < 1)
    (hlip : |g u - g v| ≤ q * |u - v|) (hu : u + g u = T) (hv : v + g v = T) : u = v := by
  have h : |u - v| = |g u - g v| := by
    rw [show u - v = -(g u - g v) by linarith, abs_neg]
  have h0 : |u - v| ≤ q * |u - v| := h ▸ hlip
  have : |u - v| ≤ 0 := by nlinarith [abs_nonneg (u - v)]
  exact sub_eq_zero.mp (abs_nonpos_iff.mp this)

/-- Two steps from `u₀ = T`: error ≤ q² · |g u*|. -/
theorem inverse_two_steps (g : ℝ → ℝ) (q T ustar : ℝ) (hq : 0 ≤ q)
    (hlip : ∀ a b, |g a - g b| ≤ q * |a - b|) (hfix : ustar = T - g ustar) :
    |(T - g (T - g T)) - ustar| ≤ q ^ 2 * |g ustar| := by
  have h1 := inverse_step g q T T ustar (hlip _ _) hfix
  have h2 := inverse_step g q T (T - g T) ustar (hlip _ _) hfix
  have e0 : T - ustar = g ustar := by linarith
  rw [e0] at h1
  calc |(T - g (T - g T)) - ustar| ≤ q * |(T - g T) - ustar| := h2
    _ ≤ q * (q * |g ustar|) := mul_le_mul_of_nonneg_left h1 hq
    _ = q ^ 2 * |g ustar| := by ring

/-! ## Beyond the record -/

/-- ΔT outside the measured record, joined at the record end `tₑ` (value `Dₑ`, measured slope
`sₑ`): the physical secular curve plus the residual rate `sₑ − P'(tₑ)` relaxing over the signed
time constant `τ` (τ > 0 after the record end, τ < 0 before its start). -/
noncomputable def extrap (c t₀ τ tₑ Dₑ sₑ t : ℝ) : ℝ :=
  Dₑ + (secular c t₀ t - secular c t₀ tₑ) + (sₑ - c * (tₑ - t₀)) * τ * (1 - exp (-((t - tₑ) / τ)))

theorem extrap_value (c t₀ τ tₑ Dₑ sₑ : ℝ) : extrap c t₀ τ tₑ Dₑ sₑ tₑ = Dₑ := by
  simp [extrap]

/-- The slope is continuous at the join: it equals the measured slope `sₑ`. -/
theorem extrap_slope (c t₀ τ tₑ Dₑ sₑ : ℝ) (hτ : τ ≠ 0) :
    HasDerivAt (extrap c t₀ τ tₑ Dₑ sₑ) sₑ tₑ := by
  have hP := secular_deriv c t₀ tₑ
  have hE : HasDerivAt (fun t => exp (-((t - tₑ) / τ))) (exp (-((tₑ - tₑ) / τ)) * (-(1 / τ))) tₑ := by
    have h := (((hasDerivAt_id tₑ).sub_const tₑ).div_const τ).neg.exp
    convert h using 1
  have hR := ((hE.const_sub 1).const_mul ((sₑ - c * (tₑ - t₀)) * τ))
  have hsum := ((hP.sub_const (secular c t₀ tₑ)).const_add Dₑ).add hR
  unfold extrap
  convert hsum using 1
  simp only [sub_self, zero_div, neg_zero, Real.exp_zero]
  field_simp
  ring

/-- The residual contribution never exceeds `|sₑ − P'(tₑ)| · |τ|` (for t on the τ side). -/
theorem extrap_residual_bound (s τ x : ℝ) (hx : 0 ≤ x / τ) :
    |s * τ * (1 - exp (-(x / τ)))| ≤ |s| * |τ| := by
  have h1 : 0 ≤ 1 - exp (-(x / τ)) := by
    have : exp (-(x / τ)) ≤ 1 := exp_le_one_iff.mpr (by linarith)
    linarith
  have h2 : 1 - exp (-(x / τ)) ≤ 1 := by linarith [exp_pos (-(x / τ))]
  rw [abs_mul, abs_mul, abs_of_nonneg h1]
  exact mul_le_of_le_one_right (by positivity) h2

end Spec.Time
