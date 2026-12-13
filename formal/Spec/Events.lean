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

/-- A trigonometric series' second derivative is bounded by Σ |Aᵢ| ωᵢ² (the nutation in
    longitude's contribution to λ″ in the true equinox). -/
theorem series_accel_bound {ι : Type*} (s : Finset ι) (A w φ : ι → ℝ) (t : ℝ) :
    |∑ i ∈ s, A i * w i ^ 2 * Real.cos (w i * t + φ i)| ≤ ∑ i ∈ s, |A i| * w i ^ 2 := by
  refine (Finset.abs_sum_le_sum_abs _ _).trans (Finset.sum_le_sum fun i _ => ?_)
  rw [abs_mul, abs_mul, abs_of_nonneg (sq_nonneg (w i))]
  exact mul_le_of_le_one_right (mul_nonneg (abs_nonneg _) (sq_nonneg _)) (Real.abs_cos_le_one _)

/-! ## Rise, set and culmination (phase B)

A horizon event is a crossing of s = sin(altitude) = u·d̂ (u the zenith, d the topocentric
direction) with sin h₀. For a direction fixed in the equatorial frame, s = sin φ sin δ +
cos φ cos δ cos H with the hour angle H = H₀ + θ̇ t, so s′ = −b θ̇ sin H and s″ = −b θ̇² cos H with
b = cos φ cos δ: |s″| ≤ θ̇² (`rotation_accel_bound`). The body's own motion and parallax add
little; the engine takes 1.25× the maximum measured on the model. sin(altitude) rather than the
altitude keeps s smooth through the zenith, where the altitude itself has a corner. -/

/-- The rotating part of sin(altitude) and its derivative. -/
theorem altitude_rotation_deriv (a b w H0 t : ℝ) :
    HasDerivAt (fun t => a + b * Real.cos (H0 + w * t)) (-(b * Real.sin (H0 + w * t) * w)) t := by
  have h1 : HasDerivAt (fun t => H0 + w * t) w t := by
    simpa using ((hasDerivAt_id t).const_mul w).const_add H0
  have h3 := ((h1.cos).const_mul b).const_add a
  convert h3 using 1
  ring

/-- Its second derivative: −b θ̇² cos H. -/
theorem altitude_rotation_deriv2 (b w H0 t : ℝ) :
    HasDerivAt (fun t => -(b * Real.sin (H0 + w * t) * w)) (-(b * w ^ 2 * Real.cos (H0 + w * t))) t := by
  have h1 : HasDerivAt (fun t => H0 + w * t) w t := by
    simpa using ((hasDerivAt_id t).const_mul w).const_add H0
  have h3 := (((h1.sin).const_mul b).mul_const w).neg
  convert h3 using 1
  ring

/-- The curvature bound of the rotation: |b θ̇² cos H| ≤ |b| θ̇² (≤ θ̇² since |b| ≤ 1). -/
theorem rotation_accel_bound (b w x : ℝ) : |b * w ^ 2 * Real.cos x| ≤ |b| * w ^ 2 := by
  rw [abs_mul, abs_mul, abs_of_nonneg (sq_nonneg w)]
  exact mul_le_of_le_one_right (mul_nonneg (abs_nonneg b) (sq_nonneg w)) (Real.abs_cos_le_one x)

/-! ## Ascendant signs (phase D)

With θ the local sidereal time, the ascendant's longitude λ = atan2(cos θ, −(sin θ cos ε +
tan φ sin ε)) has dλ/dθ = (cos ε + tan φ sin ε sin θ)/(x² + y²). Below the polar circles
(|tan φ| tan ε < 1) the numerator is positive for every θ (`ascendant_monotone`): the ascendant
moves forward through every sign once per sidereal day, so each sign cusp rises exactly once,
at θ = α − acos(−tan φ tan δ). -/

/-- The numerator of dλ/dθ is positive when |tan φ| sin ε < cos ε. -/
theorem ascendant_monotone (c s a θ : ℝ) (hs : 0 ≤ s) (h : |a| * s < c) :
    0 < c + a * s * Real.sin θ := by
  have hb : |a * s * Real.sin θ| ≤ |a| * s := by
    rw [abs_mul, abs_mul, abs_of_nonneg hs]
    exact mul_le_of_le_one_right (mul_nonneg (abs_nonneg a) hs) (Real.abs_sin_le_one θ)
  have := neg_abs_le (a * s * Real.sin θ)
  linarith

end Spec.Events
