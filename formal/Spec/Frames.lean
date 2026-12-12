import Mathlib
import Spec.Numerics

/-!
# Frames: precession, obliquity, nutation, sidereal time (module 4)

The physics is in `Spec.Dynamics`: the oracle integrates Earth's spin axis (torques of the Moon and
Sun on the oblate Earth with the measured dynamical ellipticity H, geodetic precession) and the
Earth–Moon barycentre's orbit. `ocaml/gen/frames_gen.ml` derives the runtime forms from the
oracle (stage D):

* mean ecliptic pole = polynomial part of the EMB's barycentric orbital angular momentum direction
  (the IAU 2006 definition);
* Fukushima–Williams angles γ̄, φ̄, ψ̄, ε_A of the mean pole as polynomials in T, with nutation
  Δψ, Δε as a periodic series in fundamental arguments l, l′, F, D, Ω (themselves the polynomial
  parts of the oracle's lunar and solar elements);
* GMST − ERA = −(equation of the origins) − (equation of the equinoxes), polynomial part.

This file states the runtime evaluation forms and the bounds they rely on.
-/

namespace Spec.Frames

open Real

/-- Earth Rotation Angle (IAU 2000 definition of UT1), in turns:
`θ(Dᵤ) = frac(0.7790572732640 + 1.00273781191135448 Dᵤ)`, `Dᵤ = JD(UT1) − 2451545`. -/
noncomputable def era (c0 c1 du : ℝ) : ℝ := Int.fract (c0 + (1 + c1) * du)

/-- Runtime form: whole days contribute whole turns, so only the day fraction `f` of the Julian
Date enters with factor one: `θ = frac(f + c0 + c1 Dᵤ)` when `Dᵤ = n + f − ½`… stated generally:
adding an integer `n` to `Dᵤ` in the `1·Dᵤ` part never changes `θ`. -/
theorem era_whole_days (c0 c1 du : ℝ) (n : ℤ) :
    Int.fract (c0 + du + n + c1 * du) = Int.fract (c0 + du + c1 * du) := by
  rw [show c0 + du + (n : ℝ) + c1 * du = (c0 + du + c1 * du) + n by ring, Int.fract_add_intCast]

theorem era_split (c0 c1 du : ℝ) : era c0 c1 du = Int.fract (c0 + du + c1 * du) := by
  unfold era; ring_nf

/-- Truncation of a periodic series: the dropped terms of `Σ aᵢ sin θᵢ + bᵢ cos θᵢ` never exceed
`Σ (|aᵢ| + |bᵢ|)`, whatever the arguments. The generator keeps terms until this sum is below the
stated tolerance. -/
theorem truncation_bound {ι : Type*} (s : Finset ι) (a b θ : ι → ℝ) :
    |∑ i ∈ s, (a i * sin (θ i) + b i * cos (θ i))| ≤ ∑ i ∈ s, (|a i| + |b i|) := by
  refine (Finset.abs_sum_le_sum_abs _ _).trans (Finset.sum_le_sum fun i _ => ?_)
  calc |a i * sin (θ i) + b i * cos (θ i)| ≤ |a i * sin (θ i)| + |b i * cos (θ i)| := abs_add_le _ _
    _ ≤ |a i| + |b i| := by
        rw [abs_mul, abs_mul]
        exact add_le_add (mul_le_of_le_one_right (abs_nonneg _) (abs_sin_le_one _))
          (mul_le_of_le_one_right (abs_nonneg _) (abs_cos_le_one _))

/-- Product evaluation of an integer combination of arguments (two arguments shown; the runtime
chains it): `cos(a+b)`, `sin(a+b)` from the separate sines and cosines (`Numerics.sinCos_add`),
and negative multipliers by `Numerics.sinCos_neg`, so a term needs no transcendental call. -/
theorem combination (a b : ℝ) :
    sin (a + b) = sin a * cos b + cos a * sin b ∧ cos (a + b) = cos a * cos b - sin a * sin b :=
  Numerics.sinCos_add a b

end Spec.Frames
