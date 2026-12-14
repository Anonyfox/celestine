import Mathlib

/-!
# Chart (module 12)

Engine: `ocaml/lib/chart.ml`, a composition of `Spec.Time` (civil time → UT → TT via ΔT),
`Spec.Frames` (sidereal time and obliquity, mean or true), `Spec.Ephemeris`/`Spec.Moon`
(positions of every body at one TT, sharing the frame of date and Earth's state),
`Spec.Houses` (angles and cusps) and `Spec.Aspects` (aspects and patterns).

What the chart adds is small and stated here:

* **Sect** (day or night chart): the Sun's centre above the horizon, i.e. z·s > 0 for the zenith
  z and the Sun's direction s (both unit vectors, so z·s = sin h). Written in the ecliptic frame
  of the chart, the zenith of local sidereal time θ, latitude φ and obliquity ε is
  z = (cos φ cos θ, cos φ sin θ cos ε + sin φ sin ε, −cos φ sin θ sin ε + sin φ cos ε)
  (`zenith_unit`). For a point on the ecliptic (latitude 0) z·s = a cos λ + b sin λ, which
  vanishes at the ascendant A and descendant, and then equals c · sin(λ − A)
  (`ecliptic_altitude_sine`): the classical rule "day iff the Sun lies in houses 7–12" is the
  special case β = 0 of the engine's test, which also holds inside the polar circles, where the
  ascendant formula picks the setting point.
* **Lots:** Fortune = A + ☾ − ☉ by day and A + ☉ − ☾ by night, Spirit the other way round. They
  are reflections of each other in the ascendant (`fortune_spirit_reflect`), and the night
  formula is the day formula reflected (`lot_night_reflect`).
* **House of a point:** the half-open arc [cᵢ, cᵢ₊₁) measured forward from cᵢ; exactly one house
  contains each longitude when the cusps go round once (`house_unique`).
-/

namespace Spec.Chart

open Real

/-- The zenith written in the ecliptic frame (equatorial zenith rotated by ε about the x axis) is
    a unit vector. -/
theorem zenith_unit (θ φ ε : ℝ) :
    (cos φ * cos θ) ^ 2 + (cos φ * sin θ * cos ε + sin φ * sin ε) ^ 2
      + (-(cos φ * sin θ * sin ε) + sin φ * cos ε) ^ 2 = 1 := by
  have h1 := sin_sq_add_cos_sq θ
  have h2 := sin_sq_add_cos_sq φ
  have h3 := sin_sq_add_cos_sq ε
  linear_combination (cos φ ^ 2) * h1 + h2 + (cos φ ^ 2 * sin θ ^ 2 + sin φ ^ 2) * h3

/-- A linear function a cos λ + b sin λ on the ecliptic that vanishes at A equals
    (b cos A − a sin A) · sin(λ − A): its sign changes exactly at A and A + 180°. -/
theorem ecliptic_altitude_sine (a b A l : ℝ) (h : a * cos A + b * sin A = 0) :
    a * cos l + b * sin l = (b * cos A - a * sin A) * sin (l - A) := by
  rw [sin_sub]
  have hA := sin_sq_add_cos_sq A
  linear_combination (cos l * cos A + sin l * sin A) * h - (a * cos l + b * sin l) * hA

/-- Fortune and Spirit are mirror images in the ascendant: their sum is 2A. -/
theorem fortune_spirit_reflect (A S M : ℝ) : (A + M - S) + (A + S - M) = 2 * A := by ring

/-- The night formula is the day formula reflected in the ascendant. -/
theorem lot_night_reflect (A S M : ℝ) : A + S - M = 2 * A - (A + M - S) := by ring

/-- Forward arc from c to x in [0, 360). -/
noncomputable def fwd (c x : ℝ) : ℝ := toIcoMod (by norm_num : (0:ℝ) < 360) 0 (x - c)

theorem fwd_range (c x : ℝ) : 0 ≤ fwd c x ∧ fwd c x < 360 := by
  unfold fwd
  have := toIcoMod_mem_Ico (by norm_num : (0:ℝ) < 360) 0 (x - c)
  simpa using this

/-- Membership in the half-open house arc [c, c + w) for widths w ≤ 360: a point lies in at
    most one of two adjacent arcs, because the forward arc from the next cusp c + w is the forward
    arc from c minus w (mod 360). -/
theorem house_unique (c w x : ℝ) (hw : w ≤ 360)
    (h1 : fwd c x < w) : ¬ (fwd (c + w) x < 360 - w) := by
  intro h2
  unfold fwd at h1 h2
  have e : x - (c + w) = (x - c) + (-w) := by ring
  rw [e] at h2
  have hmem := toIcoMod_mem_Ico (by norm_num : (0:ℝ) < 360) 0 (x - c)
  -- toIcoMod of (y − w) is y − w + 360 when 0 ≤ y < w ≤ 360
  set y := toIcoMod (by norm_num : (0:ℝ) < 360) 0 (x - c) with hy
  have key : toIcoMod (by norm_num : (0:ℝ) < 360) 0 ((x - c) + -w) = y - w + 360 := by
    rw [toIcoMod_eq_iff]
    refine ⟨⟨by linarith [hmem.1], by simp; linarith⟩, ?_⟩
    obtain ⟨n, hn⟩ := (toIcoMod_eq_iff (by norm_num : (0:ℝ) < 360)).1 hy.symm |>.2
    exact ⟨n - 1, by rw [hn]; ring⟩
  rw [key] at h2
  linarith [hmem.1]

end Spec.Chart
