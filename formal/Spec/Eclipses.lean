import Spec.Moon

/-!
# Eclipses (module 11, phase C)

Engine: `ocaml/lib/eclipses.ml` (global), `ocaml/lib/events.ml` (local circumstances), on the
positions of `Spec.Ephemeris` and `Spec.Moon` and the root kernel of `Spec.Search`.

Greatest eclipse is the minimum of ρ², the squared distance of a point m (the Moon's centre, or the
Earth's relative to the Moon) from the shadow axis, a line through the origin along a unit vector
u: ρ² = |m|² − (m·u)² (`axis_distance_sq`), with rate 2 m·ṁ − 2 (m·u)(ṁ·u + m·u̇)
(`axis_distance_rate`), whose root the engine finds. Shadow sizes and the classification follow
NASA's Five Millennium Canons (inputs: k☾ for penumbra and umbra, R☉, the 1% atmospheric
enlargement); the local obscuration is the lens area of two discs (`lens_area_nonneg`).
-/

namespace Spec.Eclipses

open Reals Reals.V3 Spec.Moon

variable {R : Type} [Reals R]

/-- Distance from the line along a unit vector u: |m − (m·u) u|² = |m|² − (m·u)². -/
theorem axis_distance_sq (m u : V3 R) (hu : dot u u = 1) :
    dot (sub m (smul (dot m u) u)) (sub m (smul (dot m u) u)) = dot m m - dot m u * dot m u := by
  simp only [dot, sub, smul] at *; grind

/-- The rate of ρ² = |m|² − (m·u)² along differentiable m(t), u(t). -/
theorem axis_distance_rate {m u : R → V3 R} {m' u' : V3 R} {t : R} (hm : HasDerivV m m' t)
    (hu : HasDerivV u u' t) :
    HasDeriv (fun s => dot (m s) (m s) - dot (m s) (u s) * dot (m s) (u s))
      (2 * dot (m t) m' - 2 * dot (m t) (u t) * (dot m' (u t) + dot (m t) u')) t := by
  have a := deriv_dot hm hm; have b := deriv_dot hm hu
  exact deriv_of (deriv_add a (deriv_neg (deriv_mul b b))) (fun s => by grind)
    (by simp only [dot]; grind)

/-- The overlap of two discs (radii s, m, centres d apart, |s − m| < d < s + m) has the lens area
    s² acos x + m² acos y − ½ √((−d+s+m)(d+s−m)(d−s+m)(d+s+m)): the root's argument is a product
    of positive factors. -/
theorem lens_area_nonneg (d s m : R) (h1 : abs (s - m) < d) (h2 : d < s + m) :
    0 ≤ (-d + s + m) * (d + s - m) * (d - s + m) * (d + s + m) := by
  have a := le_abs (s - m)
  exact Std.le_of_lt (mul_pos' (mul_pos' (mul_pos' (by grind) (by grind)) (by grind)) (by grind))

end Spec.Eclipses
