import Spec.Numerics

/-!
# Frames: precession, obliquity, nutation, sidereal time (module 4)

The physics is in `Spec.Dynamics` (Earth's spin axis under the lunisolar torques and geodetic
precession, and the Earth–Moon barycentre's orbit). `ocaml/gen/frames_gen.ml` derives from the
oracle the mean ecliptic pole, the Fukushima–Williams angles as polynomials in T, nutation Δψ, Δε
as a periodic series in the fundamental arguments l, l′, F, D, Ω, and GMST − ERA. This file states
the runtime evaluation forms and the bounds they rely on.
-/

namespace Spec.Frames

open Reals Spec.Numerics

variable {R : Type} [Reals R]

/-- Earth Rotation Angle in turns, `θ(Dᵤ) = frac(c₀ + (1 + c₁) Dᵤ)`, `Dᵤ = JD(UT1) − 2451545`. -/
noncomputable def era (c0 c1 du : R) : R := fract (c0 + (1 + c1) * du)

/-- Runtime form: whole days in the factor-one part are whole turns, so any integer `n` may be
dropped from (or added to) it: only the day fraction of the Julian Date enters exactly. -/
theorem era_whole_days (c0 c1 du : R) (n : Int) :
    era c0 c1 du = fract (c0 + du + n + c1 * du) := by
  unfold era fract
  have := floor_le (c0 + (1 + c1) * du); have := lt_floor_add_one (c0 + (1 + c1) * du)
  rw [floor_eq (x := c0 + du + n + c1 * du) (k := floor (c0 + (1 + c1) * du) + n) (by grind) (by grind)]
  grind

/-- Truncation of a periodic series `Σ aᵢ sin θᵢ + bᵢ cos θᵢ` (terms `(aᵢ, bᵢ, θᵢ)`): its value never
exceeds `Σ (|aᵢ| + |bᵢ|)`, whatever the arguments. The generator drops terms until this sum of the
dropped amplitudes is below the stated tolerance. -/
theorem truncation_bound (ts : List (R × R × R)) :
    abs (ts.map (fun t => t.1 * sin t.2.2 + t.2.1 * cos t.2.2)).sum
      ≤ (ts.map (fun t => abs t.1 + abs t.2.1)).sum := by
  induction ts with
  | nil => simp; rw [abs_of_nonneg (by grind)]; grind
  | cons t ts ih =>
    simp only [List.map_cons, List.sum_cons]
    have hs := abs_le.2 (sin_le_one t.2.2); have hc := abs_le.2 (cos_le_one t.2.2)
    have h1 := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left hs (abs_nonneg t.1)
    have h2 := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left hc (abs_nonneg t.2.1)
    rw [← abs_mul] at h1 h2
    have := abs_add_le (t.1 * sin t.2.2) (t.2.1 * cos t.2.2)
    have := abs_add_le (t.1 * sin t.2.2 + t.2.1 * cos t.2.2) (ts.map (fun t => t.1 * sin t.2.2 + t.2.1 * cos t.2.2)).sum
    grind

/-- `(sin kx, cos kx)` for an integer `k`: `sinCosMul` on `|k|`, sine negated for `k < 0`. -/
def sinCosInt (s c : R) (k : Int) : R × R :=
  let p := sinCosMul s c k.natAbs
  if k < 0 then (-p.1, p.2) else p

/-- `(sin, cos)` of `Σ kᵢ xᵢ` as a chain of complex products of the `sinCosInt` factors. -/
noncomputable def combine : List (Int × R) → R × R
  | [] => (0, 1)
  | (k, x) :: ts =>
    let p := sinCosInt (sin x) (cos x) k
    let q := combine ts
    (p.1 * q.2 + p.2 * q.1, p.2 * q.2 - p.1 * q.1)

/-- The runtime evaluates every term's argument `Σ kᵢ xᵢ` (integer multipliers, either sign) from
one sine and cosine per fundamental argument, with no further transcendental call. -/
theorem combination (ts : List (Int × R)) :
    combine ts = (sin (ts.map (fun t => (t.1 : R) * t.2)).sum,
      cos (ts.map (fun t => (t.1 : R) * t.2)).sum) := by
  induction ts with
  | nil => simp [combine, sin_zero, cos_zero]
  | cons t ts ih =>
    obtain ⟨k, x⟩ := t
    have hk : sinCosInt (sin x) (cos x) k = (sin ((k : R) * x), cos ((k : R) * x)) := by
      unfold sinCosInt; rw [sinCosMul_eq]
      have e := Lean.Grind.Ring.intCast_natCast (α := R) k.natAbs
      split
      · rw [Int.ofNat_natAbs_of_nonpos (by omega)] at e
        rw [show ((k.natAbs : Nat) : R) * x = -((k : R) * x) by grind, sin_neg, cos_neg]; grind
      · rw [Int.natAbs_of_nonneg (by omega)] at e
        rw [show ((k.natAbs : Nat) : R) * x = (k : R) * x by grind]
    simp only [combine, hk, ih, List.map_cons, List.sum_cons, sin_add, cos_add]

end Spec.Frames
