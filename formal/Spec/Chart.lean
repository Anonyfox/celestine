import Spec.Reals
import Spec.Numerics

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

open Reals Spec.Numerics

variable {R : Type} [Reals R]

/-- The zenith written in the ecliptic frame (equatorial zenith rotated by ε about the x axis) is
    a unit vector. -/
theorem zenith_unit (θ φ ε : R) :
    (cos φ * cos θ) ^ 2 + (cos φ * sin θ * cos ε + sin φ * sin ε) ^ 2
      + (-(cos φ * sin θ * sin ε) + sin φ * cos ε) ^ 2 = 1 := by
  have e : (cos φ * cos θ) ^ 2 + (cos φ * sin θ * cos ε + sin φ * sin ε) ^ 2
      + (-(cos φ * sin θ * sin ε) + sin φ * cos ε) ^ 2
      = cos φ * cos φ * (sin θ * sin θ + cos θ * cos θ) + sin φ * sin φ
        + (cos φ * cos φ * sin θ * sin θ + sin φ * sin φ) * (sin ε * sin ε + cos ε * cos ε - 1) := by
    grind
  rw [e, sin_sq_add_cos_sq θ, sin_sq_add_cos_sq ε]; have := sin_sq_add_cos_sq φ; grind

/-- A linear function a cos λ + b sin λ on the ecliptic that vanishes at A equals
    (b cos A − a sin A) · sin(λ − A): its sign changes exactly at A and A + 180°. -/
theorem ecliptic_altitude_sine (a b A l : R) (h : a * cos A + b * sin A = 0) :
    a * cos l + b * sin l = (b * cos A - a * sin A) * sin (l - A) := by
  rw [sin_sub]
  have e : (b * cos A - a * sin A) * (sin l * cos A - cos l * sin A)
      = (a * cos l + b * sin l) * (sin A * sin A + cos A * cos A)
        - (cos l * cos A + sin l * sin A) * (a * cos A + b * sin A) := by grind
  rw [e, h, sin_sq_add_cos_sq A]; grind

/-- Fortune and Spirit are mirror images in the ascendant: their sum is 2A. -/
theorem fortune_spirit_reflect (A S M : R) : (A + M - S) + (A + S - M) = 2 * A := by grind

/-- The night formula is the day formula reflected in the ascendant. -/
theorem lot_night_reflect (A S M : R) : A + S - M = 2 * A - (A + M - S) := by grind

/-- Forward arc from c to x in [0, 360). -/
def fwd (c x : R) : R := normDeg (x - c)

/-- Membership in the half-open house arc [c, c + w) for widths w ≤ 360: a point lies in at
    most one of two adjacent arcs, because the forward arc from the next cusp c + w is the forward
    arc from c minus w (mod 360). -/
theorem house_unique (c w x : R) (hw : w ≤ 360) (h1 : fwd c x < w) : ¬ (fwd (c + w) x < 360 - w) := by
  unfold fwd at h1 ⊢
  have h0 := normDeg_nonneg (x - c)
  obtain ⟨k, hk⟩ := normDeg_congr (x - c)
  have : normDeg (x - (c + w)) = normDeg (x - c) - w + 360 :=
    normDeg_unique _ _ (k - 1) (by grind) (by grind) (by grind)
  grind

end Spec.Chart
