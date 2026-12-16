import Spec.Reals

/-!
# The Moon and the lunar points (modules 6 and 7)

The Moon's geocentric position uses the representation of `Spec.Ephemeris`: the base orbit is a
circle in the J2000 ecliptic at the mean longitude L(T), so ρ, ℓ, β are the classical lunar series
in the Delaunay arguments D, l, l′, F (module 4) and planetary mean longitudes, with amplitudes by
least squares against the oracle. The apparent geocentric vector is G − τ Ġ up to O(τ²) (the two
τ v⊕ of light time and annual aberration cancel); certified numerically in the tests.

Lunar points:
* mean node Ω and mean perigee ϖ = F + Ω − l from the Delaunay polynomials (`mean_perigee`);
  Lilith is ϖ + 180°;
* true node and true apogee from the osculating orbit of the geocentric state (r, v),
  μ = G(M⊕ + M☾): h = r × v, e = (v × h)/μ − r/|r|; the ascending node lies along ẑ × h
  (`node_on_ecliptic`), the apogee along −e;
* their rates, exact given the perturbing acceleration a in v̇ = −μ r/|r|³ + a:
  ḣ = r × a (`momentum_rate`) and ė = (a × h + v × (r × a))/μ (`eccentricity_rate`).

Vectors are `Reals.V3`; `HasDerivV` is the componentwise derivative.
-/

namespace Spec.Moon

open Reals Reals.V3

variable {R : Type} [Reals R]

/-- Ecliptic pole. -/
def zhat : V3 R := ⟨0, 0, 1⟩

/-- The ascending node direction ẑ × h lies in the ecliptic and in the orbit plane. -/
theorem node_on_ecliptic (h : V3 R) : (cross zhat h).z = 0 ∧ dot h (cross zhat h) = 0 :=
  ⟨by simp only [cross, zhat]; grind, dot_cross_self zhat h⟩

/-! ## Vector calculus -/

/-- `u` has derivative `d` at `t`, componentwise. -/
def HasDerivV (u : R → V3 R) (d : V3 R) (t : R) : Prop :=
  HasDeriv (fun s => (u s).x) d.x t ∧ HasDeriv (fun s => (u s).y) d.y t ∧
    HasDeriv (fun s => (u s).z) d.z t

/-- Change the function and the value of a derivative to equal ones. -/
theorem deriv_of {f g : R → R} {d d' t : R} (h : HasDeriv f d t) (hf : ∀ s, f s = g s)
    (hd : d = d') : HasDeriv g d' t := hd ▸ deriv_congr hf h

theorem deriv_minor {a b c d : R → R} {a' b' c' d' t : R} (ha : HasDeriv a a' t)
    (hb : HasDeriv b b' t) (hc : HasDeriv c c' t) (hd : HasDeriv d d' t) :
    HasDeriv (fun s => a s * b s - c s * d s) (a' * b t + a t * b' - (c' * d t + c t * d')) t :=
  deriv_of (deriv_add (deriv_mul ha hb) (deriv_neg (deriv_mul hc hd))) (fun s => by grind) (by grind)

/-- Product rule for the cross product. -/
theorem deriv_cross {u w : R → V3 R} {u' w' : V3 R} {t : R} (hu : HasDerivV u u' t)
    (hw : HasDerivV w w' t) :
    HasDerivV (fun s => cross (u s) (w s)) (add (cross u' (w t)) (cross (u t) w')) t := by
  obtain ⟨ux, uy, uz⟩ := hu; obtain ⟨wx, wy, wz⟩ := hw
  exact ⟨deriv_of (deriv_minor uy wz uz wy) (fun s => rfl) (by simp only [add, cross]; grind),
    deriv_of (deriv_minor uz wx ux wz) (fun s => rfl) (by simp only [add, cross]; grind),
    deriv_of (deriv_minor ux wy uy wx) (fun s => rfl) (by simp only [add, cross]; grind)⟩

/-- Product rule for the dot product. -/
theorem deriv_dot {u w : R → V3 R} {u' w' : V3 R} {t : R} (hu : HasDerivV u u' t)
    (hw : HasDerivV w w' t) :
    HasDeriv (fun s => dot (u s) (w s)) (dot u' (w t) + dot (u t) w') t := by
  obtain ⟨ux, uy, uz⟩ := hu; obtain ⟨wx, wy, wz⟩ := hw
  exact deriv_of (deriv_add (deriv_add (deriv_mul ux wx) (deriv_mul uy wy)) (deriv_mul uz wz))
    (fun s => rfl) (by simp only [dot]; grind)

/-- Scaling by a differentiable function. -/
theorem deriv_smul {c : R → R} {u : R → V3 R} {c' : R} {u' : V3 R} {t : R} (hc : HasDeriv c c' t)
    (hu : HasDerivV u u' t) :
    HasDerivV (fun s => smul (c s) (u s)) (add (smul c' (u t)) (smul (c t) u')) t := by
  obtain ⟨ux, uy, uz⟩ := hu
  exact ⟨deriv_mul hc ux, deriv_mul hc uy, deriv_mul hc uz⟩

theorem HasDerivV.congr {u : R → V3 R} {d d' : V3 R} {t : R} (h : HasDerivV u d t) (e : d = d') :
    HasDerivV u d' t := e ▸ h

/-! ## Osculating orbit rates -/

/-- Angular momentum rate: with ṙ = v and v̇ = c r + a (any central term c r), ḣ = r × a. -/
theorem momentum_rate {r v : R → V3 R} {a : V3 R} {c t : R} (hr : HasDerivV r (v t) t)
    (hv : HasDerivV v (add (smul c (r t)) a) t) :
    HasDerivV (fun s => cross (r s) (v s)) (cross (r t) a) t :=
  (deriv_cross hr hv).congr (by simp only [add, cross, smul, V3.mk.injEq]; grind)

/-- Rate of the eccentricity vector e = (v × h)/μ − r/|r|: with ṙ = v and
    v̇ = −μ r/|r|³ + a, ė = (a × h + v × (r × a))/μ. The Kepler part of d(v × h)/μ is exactly the
    rate of r/|r|. -/
theorem eccentricity_rate {r v : R → V3 R} {a : V3 R} {μ t : R} (hμ : μ ≠ 0)
    (hr0 : 0 < dot (r t) (r t)) (hr : HasDerivV r (v t) t)
    (hv : HasDerivV v (add (smul (-(μ / (dot (r t) (r t) * sqrt (dot (r t) (r t))))) (r t)) a) t) :
    HasDerivV (fun s => sub (smul (1 / μ) (cross (v s) (cross (r s) (v s))))
        (smul (sqrt (dot (r s) (r s)))⁻¹ (r s)))
      (smul (1 / μ) (add (cross a (cross (r t) (v t))) (cross (v t) (cross (r t) a)))) t := by
  -- d|r|⁻¹ = −(r·v)/(|r|² |r|)
  have hD := deriv_dot hr hr
  have hρ := sqrt_pos hr0
  have hs := sqrt_mul_self _ (Std.le_of_lt hr0)
  have hi := deriv_inv (deriv_comp (f := fun s => dot (r s) (r s)) (deriv_sqrt _ hr0) hD)
    (by grind)
  have hu := deriv_smul hi hr
  have hw := deriv_smul (deriv_const (1 / μ) t) (deriv_cross hv (momentum_rate hr hv))
  obtain ⟨ux, uy, uz⟩ := hu; obtain ⟨wx, wy, wz⟩ := hw
  generalize sqrt (dot (r t) (r t)) = ρ at *
  have hρ0 : ρ ≠ 0 := by grind
  simp only [dot] at hs
  exact ⟨deriv_of (deriv_add wx (deriv_neg ux)) (fun s => by simp only [sub, smul]; grind)
      (by simp only [dot, add, smul, cross]; grind),
    deriv_of (deriv_add wy (deriv_neg uy)) (fun s => by simp only [sub, smul]; grind)
      (by simp only [dot, add, smul, cross]; grind),
    deriv_of (deriv_add wz (deriv_neg uz)) (fun s => by simp only [sub, smul]; grind)
      (by simp only [dot, add, smul, cross]; grind)⟩

/-- Delaunay relations F = L − Ω, l = L − ϖ give the mean perigee ϖ = F + Ω − l. -/
theorem mean_perigee (L ϖ Ω : R) : ((L - Ω) + Ω) - (L - ϖ) = ϖ := by grind

end Spec.Moon
