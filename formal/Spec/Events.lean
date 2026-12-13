import Mathlib

/-!
# Events: stations, ingresses, phases, seasons, aspect times, void-of-course (module 11)

Engine: `ocaml/lib/events.ml` on the kernels of `Spec.Search` and the positions of
`Spec.Ephemeris`, `Spec.Moon`.

Every event is a crossing or a sign change of an apparent ecliptic longitude λ(t) of date (or of
a difference of two):

* **ingress:** λ crosses 30k;
* **season:** the Sun's λ (true equinox) crosses 0, 90, 180, 270;
* **lunar phase:** λ☾ − λ☉ crosses 0, 90, 180, 270;
* **aspect:** λ_a − λ_b (or λ_a − a fixed longitude) crosses ±φ;
* **station:** λ′ changes sign (`Spec.Search.station_kind`);
* **void-of-course Moon:** from the Moon's last exact aspect within a sign to its next ingress.

The crossings kernel needs a bound M ≥ |λ″| over the window (`Spec.Search.Curved`). For the
projected geocentric vector (x, y), λ′ = (x ẏ − y ẋ)/ρ² and ρ′ = (x ẋ + y ẏ)/ρ give
λ″ = (x ÿ − y ẍ)/ρ² − 2 (x ẏ − y ẋ)(x ẋ + y ẏ)/ρ⁴, and `longitude_accel_bound` proves
|λ″| ≤ |a|/ρ + v²/ρ²: the first term by Cauchy–Schwarz, the second because
(x ẏ − y ẋ)² + (x ẋ + y ẏ)² = ρ² v² (`lagrange_plane`), so their product is at most ρ² v²/2.
The engine takes per-body bounds 1.5× the maximum of |λ″| measured on this model over
1000–3000, with stations at least 0.8× the measured minimum gap apart (re-measured by a test).
-/

namespace Spec.Events

/-- Lagrange's identity in the plane: (x ẏ − y ẋ)² + (x ẋ + y ẏ)² = (x² + y²)(ẋ² + ẏ²). -/
theorem lagrange_plane (x y xd yd : ℝ) :
    (x * yd - y * xd) ^ 2 + (x * xd + y * yd) ^ 2 = (x ^ 2 + y ^ 2) * (xd ^ 2 + yd ^ 2) := by
  ring

/-- Bound on the second derivative of a longitude: with ρ² = x² + y² > 0, v² = ẋ² + ẏ² and
    a² = ẍ² + ÿ², |λ″| ≤ a/ρ + v²/ρ². -/
theorem longitude_accel_bound (x y xd yd xdd ydd ρ v a : ℝ) (hρ : 0 < ρ) (ha : 0 ≤ a)
    (hρ2 : x ^ 2 + y ^ 2 = ρ ^ 2) (hv2 : xd ^ 2 + yd ^ 2 = v ^ 2) (ha2 : xdd ^ 2 + ydd ^ 2 = a ^ 2) :
    |(x * ydd - y * xdd) / ρ ^ 2 - 2 * (x * yd - y * xd) * (x * xd + y * yd) / ρ ^ 4|
      ≤ a / ρ + v ^ 2 / ρ ^ 2 := by
  have hρ2' : 0 < ρ ^ 2 := by positivity
  -- Cauchy–Schwarz: |x ÿ − y ẍ| ≤ ρ a
  have cs : |x * ydd - y * xdd| ≤ ρ * a := by
    rw [abs_le]
    have key : (x * ydd - y * xdd) ^ 2 ≤ (ρ * a) ^ 2 := by
      have : (x * ydd - y * xdd) ^ 2 + (x * xdd + y * ydd) ^ 2 = (x ^ 2 + y ^ 2) * (xdd ^ 2 + ydd ^ 2) := by ring
      rw [hρ2, ha2] at this
      nlinarith [sq_nonneg (x * xdd + y * ydd)]
    have hpa : 0 ≤ ρ * a := by positivity
    constructor <;> nlinarith [sq_nonneg (x * ydd - y * xdd - ρ * a), sq_nonneg (x * ydd - y * xdd + ρ * a)]
  -- |2pq| ≤ p² + q² = ρ² v²
  have pq : |2 * (x * yd - y * xd) * (x * xd + y * yd)| ≤ ρ ^ 2 * v ^ 2 := by
    have l := lagrange_plane x y xd yd
    rw [hρ2, hv2] at l
    rw [abs_le]
    constructor <;> nlinarith [sq_nonneg (x * yd - y * xd + (x * xd + y * yd)),
      sq_nonneg (x * yd - y * xd - (x * xd + y * yd))]
  have t1 : |(x * ydd - y * xdd) / ρ ^ 2| ≤ a / ρ := by
    rw [abs_div, abs_of_pos hρ2', div_le_div_iff₀ hρ2' hρ]
    nlinarith
  have t2 : |2 * (x * yd - y * xd) * (x * xd + y * yd) / ρ ^ 4| ≤ v ^ 2 / ρ ^ 2 := by
    have h4 : 0 < ρ ^ 4 := by positivity
    rw [abs_div, abs_of_pos h4, div_le_div_iff₀ h4 hρ2']
    have : ρ ^ 4 = ρ ^ 2 * ρ ^ 2 := by ring
    rw [this]
    nlinarith
  calc _ ≤ |(x * ydd - y * xdd) / ρ ^ 2| + |2 * (x * yd - y * xd) * (x * xd + y * yd) / ρ ^ 4| :=
        abs_sub _ _
    _ ≤ a / ρ + v ^ 2 / ρ ^ 2 := add_le_add t1 t2

/-- A difference of two longitudes inherits the sum of their curvature bounds. -/
theorem difference_bound {f g : ℝ} {Mf Mg : ℝ} (hf : |f| ≤ Mf) (hg : |g| ≤ Mg) : |f - g| ≤ Mf + Mg := by
  calc |f - g| ≤ |f| + |g| := abs_sub _ _
    _ ≤ Mf + Mg := add_le_add hf hg

end Spec.Events
