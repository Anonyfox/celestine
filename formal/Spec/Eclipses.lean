import Mathlib

/-!
# Eclipses (module 11, phase C)

Engine: `ocaml/lib/eclipses.ml` (global), `ocaml/lib/events.ml` (local circumstances), on the
positions of `Spec.Ephemeris` and `Spec.Moon` and the root kernel of `Spec.Search`.

Greatest eclipse is the minimum of ρ², the squared distance of a point m (the Moon's centre, or
the Earth's relative to the Moon) from a line through the origin along a unit vector u (the
shadow axis). With p = m − (m·u) u, Pythagoras gives ρ² = |m|² − (m·u)² (`axis_distance_sq`),
and for moving m, u its rate is 2 m·ṁ − 2 (m·u)(ṁ·u + m·u̇) (`axis_distance_rate`): the engine
finds greatest eclipse as the root of this rate. The shadow's sizes and the classification
(total, annular, hybrid, partial; total, partial, penumbral) follow the definitions of NASA's
Five Millennium Canons (inputs: k☾ for the penumbra and the umbra, R☉, the 1% atmospheric
enlargement); the local obscuration is the lens area of two discs (`lens_area_nonneg`).
-/

namespace Spec.Eclipses

/-- Distance from a line through the origin along a unit vector: |m − (m·u) u|² = |m|² − (m·u)². -/
theorem axis_distance_sq (m₁ m₂ m₃ u₁ u₂ u₃ : ℝ) (hu : u₁ ^ 2 + u₂ ^ 2 + u₃ ^ 2 = 1) :
    let d := m₁ * u₁ + m₂ * u₂ + m₃ * u₃
    (m₁ - d * u₁) ^ 2 + (m₂ - d * u₂) ^ 2 + (m₃ - d * u₃) ^ 2 =
      (m₁ ^ 2 + m₂ ^ 2 + m₃ ^ 2) - d ^ 2 := by
  intro d
  have : (m₁ - d * u₁) ^ 2 + (m₂ - d * u₂) ^ 2 + (m₃ - d * u₃) ^ 2 =
      (m₁ ^ 2 + m₂ ^ 2 + m₃ ^ 2) - 2 * d * (m₁ * u₁ + m₂ * u₂ + m₃ * u₃) + d ^ 2 * (u₁ ^ 2 + u₂ ^ 2 + u₃ ^ 2) := by
    ring
  rw [this, hu]
  ring

/-- The rate of ρ² = |m|² − (m·u)² along differentiable m(t), u(t). -/
theorem axis_distance_rate (m u : ℝ → EuclideanSpace ℝ (Fin 3)) (m' u' : EuclideanSpace ℝ (Fin 3)) (t : ℝ)
    (hm : HasDerivAt m m' t) (hu : HasDerivAt u u' t) :
    HasDerivAt (fun t => inner ℝ (m t) (m t) - inner ℝ (m t) (u t) ^ 2)
      (2 * inner ℝ (m t) m' - 2 * inner ℝ (m t) (u t) * (inner ℝ m' (u t) + inner ℝ (m t) u')) t := by
  have h1 := hm.inner ℝ hm
  have h2 := (hm.inner ℝ hu).pow 2
  convert h1.sub h2 using 1
  simp only [real_inner_comm m' (m t)]
  push_cast
  ring

/-- The overlap of two discs (radii s, m, centres d apart, |s − m| < d < s + m) has the lens area
    s² acos x + m² acos y − ½ √((−d+s+m)(d+s−m)(d−s+m)(d+s+m)): the root's argument is a product
    of positive factors, so the square root is taken of a nonnegative number. -/
theorem lens_area_nonneg (d s m : ℝ) (h1 : |s - m| < d) (h2 : d < s + m) :
    0 ≤ (-d + s + m) * (d + s - m) * (d - s + m) * (d + s + m) := by
  have a := abs_lt.mp h1
  have p1 : 0 < -d + s + m := by linarith
  have p2 : 0 < d + s - m := by linarith
  have p3 : 0 < d - s + m := by linarith
  have p4 : 0 < d + s + m := by linarith
  positivity

end Spec.Eclipses
