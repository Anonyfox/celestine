import Mathlib

/-!
# Observation: equatorial, topocentric and horizontal places, phase, separation, disks

Engine: `ocaml/lib/observe.ml`. Inputs: the apparent geocentric positions of `Spec.Ephemeris`
and `Spec.Moon`, and the sidereal time, obliquity and nutation of `Spec.Frames`.

* **Equatorial.** The apparent ecliptic direction of date is rotated about x by the obliquity
  (the true obliquity with nutation). A rotation preserves lengths, so the distance is unchanged.
* **Observer.** A point on the reference ellipsoid (WGS84) at geodetic latitude φ, east longitude λ
  and height h. It is rotated into the true equator of date by the apparent sidereal angle
  θ = GAST + λ (UT1 for the Earth's rotation, TT for the body).
* **Topocentric.** The observer vector is subtracted (parallax). The observer's rotational
  velocity ω × o adds diurnal aberration, first order as in `Spec.Ephemeris`.
* **Horizontal.** The local basis is east, north and up, with up the geodetic normal
  (cos φ cos θ, cos φ sin θ, sin φ). Altitude is asin(d̂ · up) and azimuth is atan2(d · east,
  d · north). In hour-angle form this is `altitude_formula`:
  sin h = sin φ sin δ + cos φ cos δ cos H.
* **Separation.** The angle between two directions is atan2(|u × v|, u · v), well conditioned at
  every angle because |u × v|² + (u · v)² = |u|²|v|² (`lagrange`). The arccos form loses half the
  digits near 0 and 180°.
* **Phase.** The phase angle i is the angle at the Moon between the Sun and the Earth. The
  illuminated fraction (1 + cos i)/2 lies in [0, 1] (`illuminated_bounds`).
* **Disk.** The semidiameter of a sphere of radius R at distance d is asin(R/d).
-/

namespace Spec.Observe

open Real Matrix

/-- Lagrange's identity: |u × v|² + (u · v)² = |u|² |v|², so (u · v, |u × v|) are the cosine and
    sine of the angle scaled by |u||v|, and atan2 of them is the angle at full precision. -/
theorem lagrange (u v : Fin 3 → ℝ) :
    (u ⨯₃ v) ⬝ᵥ (u ⨯₃ v) + (u ⬝ᵥ v) ^ 2 = (u ⬝ᵥ u) * (v ⬝ᵥ v) := by
  rw [cross_dot_cross, dotProduct_comm v u]
  ring

/-- Altitude in hour-angle form: the dot product of the target direction (cos δ cos H, cos δ sin H,
    sin δ) in the hour-angle frame with the zenith (cos φ, 0, sin φ). -/
theorem altitude_formula (φ δ H : ℝ) :
    ![cos δ * cos H, cos δ * sin H, sin δ] ⬝ᵥ ![cos φ, 0, sin φ]
      = sin φ * sin δ + cos φ * cos δ * cos H := by
  simp [dotProduct, Fin.sum_univ_three]
  ring

/-- The geodetic zenith is a unit vector. -/
theorem zenith_unit (φ θ : ℝ) :
    ![cos φ * cos θ, cos φ * sin θ, sin φ] ⬝ᵥ ![cos φ * cos θ, cos φ * sin θ, sin φ] = 1 := by
  simp [dotProduct, Fin.sum_univ_three]
  nlinarith [sin_sq_add_cos_sq φ, sin_sq_add_cos_sq θ]

/-- East, north and up form an orthogonal basis (east ⟂ north, east ⟂ up, north ⟂ up). -/
theorem local_basis (φ θ : ℝ) :
    ![-sin θ, cos θ, 0] ⬝ᵥ ![-sin φ * cos θ, -sin φ * sin θ, cos φ] = 0 ∧
    ![-sin θ, cos θ, 0] ⬝ᵥ ![cos φ * cos θ, cos φ * sin θ, sin φ] = 0 ∧
    ![-sin φ * cos θ, -sin φ * sin θ, cos φ] ⬝ᵥ ![cos φ * cos θ, cos φ * sin θ, sin φ] = 0 := by
  refine ⟨by simp [dotProduct, Fin.sum_univ_three]; ring, by simp [dotProduct, Fin.sum_univ_three]; ring, ?_⟩
  simp [dotProduct, Fin.sum_univ_three]
  linear_combination (-(sin φ * cos φ)) * sin_sq_add_cos_sq θ

/-- The illuminated fraction (1 + cos i)/2 lies in [0, 1]. -/
theorem illuminated_bounds (i : ℝ) : 0 ≤ (1 + cos i) / 2 ∧ (1 + cos i) / 2 ≤ 1 := by
  constructor <;> linarith [neg_one_le_cos i, cos_le_one i]

end Spec.Observe
