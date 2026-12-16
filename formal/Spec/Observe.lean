import Spec.Reals

/-!
# Observation: equatorial, topocentric and horizontal places, phase, separation, disks

Engine: `ocaml/lib/observe.ml`, on the apparent geocentric positions of `Spec.Ephemeris` and
`Spec.Moon` and the sidereal time, obliquity and nutation of `Spec.Frames`.

* **Equatorial.** The ecliptic direction of date is rotated about x by the true obliquity; the
  distance is unchanged.
* **Topocentric.** The observer (WGS84 ellipsoid at geodetic φ, λ, h, turned by θ = GAST + λ) is
  subtracted; its rotational velocity ω × o adds diurnal aberration.
* **Horizontal.** In the east–north–up basis (`local_basis`), altitude = asin(d̂ · up),
  azimuth = atan2(d · east, d · north); in hour-angle form `altitude_formula`.
* **Separation.** atan2(|u × v|, u · v), accurate at every angle by `lagrange`.
* **Phase.** Illuminated fraction (1 + cos i)/2 ∈ [0, 1] (`illuminated_bounds`).
* **Disk.** Semidiameter asin(R/d).
-/

namespace Spec.Observe

open Reals Reals.V3

variable {R : Type} [Reals R]

/-- Lagrange's identity: |u × v|² + (u · v)² = |u|² |v|². -/
theorem lagrange (u v : V3 R) :
    dot (cross u v) (cross u v) + dot u v * dot u v = dot u u * dot v v := by
  simp only [dot, cross]; grind

/-- sin h = sin φ sin δ + cos φ cos δ cos H: the target (cos δ cos H, cos δ sin H, sin δ) in the
    hour-angle frame against the zenith (cos φ, 0, sin φ). -/
theorem altitude_formula (φ δ H : R) :
    dot ⟨cos δ * cos H, cos δ * sin H, sin δ⟩ ⟨cos φ, 0, sin φ⟩
      = sin φ * sin δ + cos φ * cos δ * cos H := by
  simp only [dot]; grind

/-- East, north and up (the geodetic zenith) form an orthonormal basis. -/
theorem local_basis (φ θ : R) :
    let e : V3 R := ⟨-sin θ, cos θ, 0⟩
    let n : V3 R := ⟨-sin φ * cos θ, -sin φ * sin θ, cos φ⟩
    let u : V3 R := ⟨cos φ * cos θ, cos φ * sin θ, sin φ⟩
    dot e e = 1 ∧ dot n n = 1 ∧ dot u u = 1 ∧ dot e n = 0 ∧ dot e u = 0 ∧ dot n u = 0 := by
  have := sin_sq_add_cos_sq φ; have := sin_sq_add_cos_sq θ
  simp only [dot]; refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;> grind

/-- The illuminated fraction (1 + cos i)/2 lies in [0, 1]. -/
theorem illuminated_bounds (i : R) : 0 ≤ (1 + cos i) / 2 ∧ (1 + cos i) / 2 ≤ 1 := by
  have := cos_le_one i; have : 1 + cos i = 2 * ((1 + cos i) / 2) := by grind
  grind

end Spec.Observe
