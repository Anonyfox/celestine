import Spec.Reals

/-!
# Events: stations, ingresses, phases, seasons, aspect times, void-of-course (module 11)

Engine: `ocaml/lib/events.ml` on the kernels of `Spec.Search` and the positions of
`Spec.Ephemeris`, `Spec.Moon`.

Every event is a crossing or a sign change of an apparent ecliptic longitude λ(t) of date (or of
a difference of two): ingress (λ crosses 30k), season (the Sun's λ crosses 0, 90, 180, 270), lunar
phase (λ☾ − λ☉ likewise), aspect (λ_a − λ_b crosses ±φ), station (λ′ changes sign,
`Spec.Search.station_kind`), void-of-course Moon (last exact aspect in a sign to the next ingress).

The crossings kernel needs a bound M ≥ |λ″| over the window (`Spec.Search.Curved`). For the
projected geocentric vector (x, y), λ″ = (x ÿ − y ẍ)/ρ² − 2 (x ẏ − y ẋ)(x ẋ + y ẏ)/ρ⁴, and
|λ″| ≤ a/ρ + v²/ρ² (`longitude_accel_bound`). The engine takes per-body bounds 1.5× the maximum
of |λ″| measured on this model over 1000–3000, with stations at least 0.8× the measured minimum
gap apart (re-measured by a test).
-/

namespace Spec.Events

open Reals

variable {R : Type} [Reals R]

/-- `|λ″| ≤ a/ρ + v²/ρ²` for ρ² = x² + y² > 0, v² = ẋ² + ẏ², a² = ẍ² + ÿ²: the first term by
    Cauchy–Schwarz, the second because (x ẏ − y ẋ)² + (x ẋ + y ẏ)² = ρ² v² (Lagrange). -/
theorem longitude_accel_bound (x y xd yd xdd ydd ρ v a : R) (hρ : 0 < ρ) (ha : 0 ≤ a)
    (hρ2 : x ^ 2 + y ^ 2 = ρ ^ 2) (hv2 : xd ^ 2 + yd ^ 2 = v ^ 2) (ha2 : xdd ^ 2 + ydd ^ 2 = a ^ 2) :
    abs ((x * ydd - y * xdd) / ρ ^ 2 - 2 * (x * yd - y * xd) * (x * xd + y * yd) / ρ ^ 4)
      ≤ a / ρ + v ^ 2 / ρ ^ 2 := by
  have h2 : 0 < ρ ^ 2 := by have := mul_pos' hρ hρ; grind
  have h4 : 0 < ρ ^ 4 := by have := mul_pos' h2 h2; grind
  -- Cauchy–Schwarz: |x ÿ − y ẍ| ≤ ρ a
  have cs := abs_le_of_sq_le (x := x * ydd - y * xdd) (mul_nonneg' (Std.le_of_lt hρ) ha)
    (by have := sq_nonneg' (x * xdd + y * ydd)
        have : (x * ydd - y * xdd) ^ 2 + (x * xdd + y * ydd) ^ 2 = ρ ^ 2 * a ^ 2 := by
          rw [← hρ2, ← ha2]; grind
        grind)
  -- |2pq| ≤ p² + q² = ρ² v²
  have l : (x * yd - y * xd) ^ 2 + (x * xd + y * yd) ^ 2 = ρ ^ 2 * v ^ 2 := by
    rw [← hρ2, ← hv2]; grind
  have := sq_nonneg' (x * yd - y * xd + (x * xd + y * yd))
  have := sq_nonneg' (x * yd - y * xd - (x * xd + y * yd))
  have e1 : ρ * a / ρ ^ 2 = a / ρ := by grind
  have e2 : ρ ^ 2 * v ^ 2 / ρ ^ 4 = v ^ 2 / ρ ^ 2 := by grind
  have e3 : -(ρ * a) / ρ ^ 2 = -(a / ρ) := by grind
  have e4 : -(ρ ^ 2 * v ^ 2) / ρ ^ 4 = -(v ^ 2 / ρ ^ 2 : R) := by grind
  have := div_le_div cs.1 h2; have := div_le_div cs.2 h2
  have := div_le_div (a := 2 * (x * yd - y * xd) * (x * xd + y * yd)) (b := ρ ^ 2 * v ^ 2) (by grind) h4
  have := div_le_div (a := -(ρ ^ 2 * v ^ 2)) (b := 2 * (x * yd - y * xd) * (x * xd + y * yd)) (by grind) h4
  exact abs_le.2 ⟨by grind, by grind⟩

/-- A difference of two longitudes inherits the sum of their curvature bounds. -/
theorem difference_bound {f g Mf Mg : R} (hf : abs f ≤ Mf) (hg : abs g ≤ Mg) :
    abs (f - g) ≤ Mf + Mg := by
  have := abs_add_le f (-g); rw [abs_neg] at this; grind

/-! ## Rise, set and culmination (phase B)

A horizon event is a crossing of s = sin(altitude) = u·d̂ (u the zenith, d the topocentric
direction) with sin h₀. For a direction fixed in the equatorial frame, s = a + b cos H with
b = cos φ cos δ and the hour angle H = H₀ + θ̇ t, so s′ = −b θ̇ sin H and s″ = −b θ̇² cos H
(`altitude_rotation_deriv`), and |s″| ≤ θ̇² (`rotation_accel_bound`). The body's own motion and
parallax add little; the engine takes 1.25× the maximum measured on the model. sin(altitude)
rather than the altitude keeps s smooth through the zenith, where the altitude has a corner. -/

/-- The rotating part of sin(altitude), its first and its second derivative. -/
theorem altitude_rotation_deriv (a b w H0 t : R) :
    HasDeriv (fun t => a + b * cos (H0 + w * t)) (-(b * sin (H0 + w * t) * w)) t ∧
    HasDeriv (fun t => -(b * sin (H0 + w * t) * w)) (-(b * w ^ 2 * cos (H0 + w * t))) t := by
  have hH : HasDeriv (fun t => H0 + w * t) (0 + (0 * t + w * 1)) t :=
    deriv_add (deriv_const H0 t) (deriv_mul (deriv_const w t) (deriv_id t))
  have hc := deriv_add (deriv_const a t) (deriv_mul (deriv_const b t) (deriv_comp (deriv_cos _) hH))
  have hs := deriv_neg (deriv_mul (deriv_mul (deriv_const b t) (deriv_comp (deriv_sin _) hH))
    (deriv_const w t))
  constructor
  · have e : (0 + (0 * cos (H0 + w * t) + b * (-sin (H0 + w * t) * (0 + (0 * t + w * 1)))) : R)
        = -(b * sin (H0 + w * t) * w) := by grind
    rw [e] at hc; exact hc
  · have e : (-((0 * sin (H0 + w * t) + b * (cos (H0 + w * t) * (0 + (0 * t + w * 1)))) * w
        + b * sin (H0 + w * t) * 0) : R) = -(b * w ^ 2 * cos (H0 + w * t)) := by grind
    rw [e] at hs; exact hs

/-- The curvature bound of the rotation: |b θ̇² cos H| ≤ |b| θ̇² (≤ θ̇² since |b| ≤ 1). -/
theorem rotation_accel_bound (b w x : R) : abs (b * w ^ 2 * cos x) ≤ abs b * w ^ 2 := by
  have hw : 0 ≤ w ^ 2 := by have := sq_nonneg' w; grind
  rw [abs_mul, abs_mul, abs_of_nonneg hw]
  have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left (abs_le.2 (cos_le_one x))
    (mul_nonneg' (abs_nonneg b) hw)
  grind

/-- A trigonometric series' second derivative (terms `(Aᵢ, ωᵢ, φᵢ)`) is bounded by Σ |Aᵢ| ωᵢ²
    (the nutation in longitude's contribution to λ″ in the true equinox). -/
theorem series_accel_bound (ts : List (R × R × R)) (t : R) :
    abs (ts.map (fun s => s.1 * s.2.1 ^ 2 * cos (s.2.1 * t + s.2.2))).sum
      ≤ (ts.map (fun s => abs s.1 * s.2.1 ^ 2)).sum := by
  induction ts with
  | nil => simp; rw [abs_of_nonneg (by grind)]; grind
  | cons s ts ih =>
    simp only [List.map_cons, List.sum_cons]
    have := rotation_accel_bound s.1 s.2.1 (s.2.1 * t + s.2.2)
    have := abs_add_le (s.1 * s.2.1 ^ 2 * cos (s.2.1 * t + s.2.2))
      (ts.map (fun s => s.1 * s.2.1 ^ 2 * cos (s.2.1 * t + s.2.2))).sum
    grind

/-! ## Ascendant signs (phase D)

With θ the local sidereal time, the ascendant's longitude λ = atan2(cos θ, −(sin θ cos ε +
tan φ sin ε)) has dλ/dθ = (cos ε + tan φ sin ε sin θ)/(x² + y²). Below the polar circles
(|tan φ| tan ε < 1) the numerator is positive for every θ (`ascendant_monotone`): the ascendant
moves forward through every sign once per sidereal day, so each sign cusp rises exactly once,
at θ = α − acos(−tan φ tan δ). -/

/-- The numerator of dλ/dθ is positive when |tan φ| sin ε < cos ε. -/
theorem ascendant_monotone (c s a θ : R) (hs : 0 ≤ s) (h : abs a * s < c) :
    0 < c + a * s * sin θ := by
  have hb : abs (a * s * sin θ) ≤ abs a * s := by
    rw [abs_mul, abs_mul, abs_of_nonneg hs]
    have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left (abs_le.2 (sin_le_one θ))
      (mul_nonneg' (abs_nonneg a) hs)
    grind
  have := (le_abs (a * s * sin θ)).2; grind

end Spec.Events
