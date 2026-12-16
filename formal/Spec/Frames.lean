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

/-! ## Non-rigid nutation (Mathews, Herring & Buffett 2002, "MHB2000")

The oracle turns the angular momentum axis of a rigid Earth (`Spec.Dynamics`, gyroscopic torque
with the VLBI dynamical ellipticity H). The generator maps each identified nutation term to the
figure axis of the real Earth in three exact steps, stated here on complex numbers as pairs
`(re, im)`:

1. split the term into its prograde and retrograde circular motions of the pole
   (`circular`); the pole offset is `X + iY = Δψ sin ε + i Δε`, prograde is the sense of the
   Earth's rotation;
2. multiply each circular amplitude by its complex factor at its own frequency ω (cycles per
   sidereal day in space, negative for retrograde): the rigid figure axis lies off the angular
   momentum axis by the kinematic factor `1 − (A/C) ω` (`figureFromMomentum`), and MHB's transfer
   function `T(σ)`, σ = ω − 1 (`transfer`, eq. 42), takes the rigid figure axis to the non-rigid
   one;
3. recombine into in-phase and out-of-phase coefficients of Δψ and Δε (`recombine`), which give
   exactly the scaled circular motions (`recombine_circular`). -/

/-- Complex product on pairs `(re, im)`. -/
def cmul (a b : R × R) : R × R := (a.1 * b.1 - a.2 * b.2, a.1 * b.2 + a.2 * b.1)

/-- Pole offset `(X, Y) = (Δψ sin ε, Δε)` of one term `Δψ = p_s sin θ + p_c cos θ`,
`Δε = e_c cos θ + e_s sin θ`, with `a = sin ε`, `s = sin θ`, `c = cos θ`. -/
def pole (a ps pc ec es s c : R) : R × R := (a * (ps * s + pc * c), ec * c + es * s)

/-- Prograde circular amplitude: the coefficient of `e^{iθ}` (θ increasing). -/
def prograde (a ps pc ec es : R) : R × R := ((es + a * pc) / 2, (ec - a * ps) / 2)

/-- Retrograde circular amplitude: the coefficient of `e^{−iθ}`. -/
def retrograde (a ps pc ec es : R) : R × R := ((a * pc - es) / 2, (a * ps + ec) / 2)

/-- Every term is the sum of its prograde and retrograde circular motions. -/
theorem circular (a ps pc ec es s c : R) :
    pole a ps pc ec es s c =
      ((cmul (prograde a ps pc ec es) (c, s)).1 + (cmul (retrograde a ps pc ec es) (c, -s)).1,
       (cmul (prograde a ps pc ec es) (c, s)).2 + (cmul (retrograde a ps pc ec es) (c, -s)).2) := by
  simp only [pole, cmul, prograde, retrograde, Prod.mk.injEq]
  constructor <;> grind

/-- Back from circular amplitudes `P₊`, `P₋` to `(p_s, p_c, e_c, e_s)`. -/
noncomputable def recombine (a : R) (pp pm : R × R) : R × R × R × R :=
  ((pm.2 - pp.2) / a, (pp.1 + pm.1) / a, pp.2 + pm.2, pp.1 - pm.1)

/-- The generator's identity: any pair of circular amplitudes (in particular the transferred
ones) recombines into real coefficients whose pole motion is exactly `P₊ e^{iθ} + P₋ e^{−iθ}`. -/
theorem recombine_circular (a s c : R) (pp pm : R × R) (ha : a ≠ 0) :
    let r := recombine a pp pm
    pole a r.1 r.2.1 r.2.2.1 r.2.2.2 s c =
      ((cmul pp (c, s)).1 + (cmul pm (c, -s)).1, (cmul pp (c, s)).2 + (cmul pm (c, -s)).2) := by
  simp only [pole, recombine, cmul, Prod.mk.injEq]
  have h1 : a * ((pm.2 - pp.2) / a) = pm.2 - pp.2 := by grind
  have h2 : a * ((pp.1 + pm.1) / a) = pp.1 + pm.1 := by grind
  constructor
  · rw [show a * ((pm.2 - pp.2) / a * s + (pp.1 + pm.1) / a * c)
        = a * ((pm.2 - pp.2) / a) * s + a * ((pp.1 + pm.1) / a) * c by grind, h1, h2]
    grind
  · grind

/-- Decomposing and recombining a term returns it unchanged (`a = sin ε ≠ 0`). -/
theorem recombine_decompose (a ps pc ec es : R) (ha : a ≠ 0) :
    recombine a (prograde a ps pc ec es) (retrograde a ps pc ec es) = (ps, pc, ec, es) := by
  simp only [recombine, prograde, retrograde, Prod.mk.injEq]
  refine ⟨?_, ?_, ?_, ?_⟩
  · rw [show (a * ps + ec) / 2 - (ec - a * ps) / 2 = a * ps by grind]; grind
  · rw [show (es + a * pc) / 2 + (a * pc - es) / 2 = a * pc by grind]; grind
  · grind
  · grind

/-- MHB eq. (42): `T(σ) = (e_R − σ)/(e_R + 1) · N₀ · [1 + (1 + σ) ρ(σ)]`, with the resonance sum
`ρ(σ) = Q₀ + Σ_α Q_α/(σ − s_α)` (complex) evaluated by the caller; `e_R` is the ellipticity
`(C − A)/A` of the rigid Earth whose amplitudes are transferred, `N₀ = H_d/H_dR` (eq. 15). -/
noncomputable def transfer (eR n0 σ : R) (ρ : R × R) : R × R :=
  let k := (eR - σ) / (eR + 1) * n0
  (k * (1 + (1 + σ) * ρ.1), k * ((1 + σ) * ρ.2))

/-- Zero frequency in space (σ = −1, the precession): the transfer is `N₀` whatever the
resonances; with the rigid Earth integrated at the real Earth's H it is one (MHB eq. 9,
Poincaré's gyrostatic rigidity), so the derived precession is untouched. -/
theorem transfer_zero_frequency (eR n0 : R) (ρ : R × R) (h : eR + 1 ≠ 0) :
    transfer eR n0 (-1) ρ = (n0, 0) := by
  have e : (eR - -1) / (eR + 1) = 1 := by
    rw [show eR - -1 = eR + 1 by grind, Lean.Grind.Field.div_eq_mul_inv]
    exact Lean.Grind.Field.mul_inv_cancel h
  simp only [transfer, e, Prod.mk.injEq]
  constructor <;> grind

/-- The figure axis of a rigid body turning at Ω about it moves with `ṗ = −iΩμ` (μ: offset of the
rotation axis), and the angular momentum axis is `p + (A/C) μ`. For a circular motion
`p = P e^{iωΩt}` that is `(1 − (A/C) ω) P`: the figure-axis amplitude is the momentum-axis one
divided by that factor. -/
noncomputable def figureFromMomentum (ac ω : R) (h : R × R) : R × R :=
  (h.1 / (1 - ac * ω), h.2 / (1 - ac * ω))

theorem figureFromMomentum_spec (ac ω : R) (h : R × R) (hne : 1 - ac * ω ≠ 0) :
    cmul (1 - ac * ω, 0) (figureFromMomentum ac ω h) = h := by
  have k := Lean.Grind.Field.mul_inv_cancel hne
  have e : ∀ x : R, (1 - ac * ω) * (x / (1 - ac * ω)) = x := fun x => by
    rw [Lean.Grind.Field.div_eq_mul_inv,
      show (1 - ac * ω) * (x * (1 - ac * ω)⁻¹) = x * ((1 - ac * ω) * (1 - ac * ω)⁻¹) by grind, k]
    grind
  obtain ⟨h1, h2⟩ := h
  simp only [cmul, figureFromMomentum, e]
  grind

end Spec.Frames
