import Mathlib

/-!
# The Moon and the lunar points (modules 6 and 7)

The Moon's geocentric position uses the representation of `Spec.Ephemeris`. The base orbit is a
circle in the J2000 ecliptic at the mean longitude L(T), so ρ, ℓ, β are the classical lunar
series in log distance, longitude and latitude. The arguments are the Delaunay arguments D, l, l′,
F, which module 4 derives from the oracle, plus planetary mean longitudes. The amplitudes are
least squares against the oracle.

Apparent place: the Moon at t − τ seen from Earth at t, plus annual aberration τ v⊕. Since
P☾(t − τ) − P⊕(t) = G(t − τ) − τ v⊕ + O(τ²), the two τ v⊕ cancel and the apparent geocentric
vector is G − τ Ġ up to O(τ²) (τ ≈ 1.3 s). This is certified numerically in the tests.

Lunar points:
* **Mean node and mean apogee** come from the Delaunay polynomials of module 4: the node is Ω and
  the perigee ϖ = L − l with L = F + Ω (`mean_longitude`, `mean_perigee`). Lilith is ϖ + 180°.
* **True node and true apogee (true Lilith)** come from the osculating orbit of the geocentric
  state (r, v) with μ = G(M⊕ + M☾): angular momentum h = r × v and eccentricity vector
  e = (v × h)/μ − r/|r|. The ascending node lies along ẑ × h (`node_on_ecliptic`) and the apogee
  along −e.
* **Their rates** are exact given the perturbing acceleration a, with v̇ = −μ r/|r|³ + a. A
  central force adds nothing to ḣ (`momentum_rate`: ḣ = r × a). The Kepler part of d(v × h)/μ is
  exactly the rate of r/|r| (`kepler_unit_rate`), so ė = (a × h + v × (r × a))/μ
  (`eccentricity_rate`). The runtime evaluates a from the Sun's tidal acceleration on the
  Earth–Moon pair: no finite differences.

Adapted from attic/formal/Principles/LunarAxes.lean (tag rewrite-snapshot-2026-12-12).
-/

namespace Spec.Moon

open Matrix

/-- Ecliptic pole. -/
def zhat : Fin 3 → ℝ := ![0, 0, 1]

/-- The ascending node direction ẑ × h lies in the ecliptic (zero z-component) and in the orbit
    plane (orthogonal to h). -/
theorem node_on_ecliptic (h : Fin 3 → ℝ) :
    (zhat ⨯₃ h) 2 = 0 ∧ h ⬝ᵥ (zhat ⨯₃ h) = 0 := by
  refine ⟨by simp [zhat, cross_apply], ?_⟩
  exact dot_cross_self zhat h

/-- Product rule for the cross product. -/
theorem cross_hasDerivAt {u w : ℝ → Fin 3 → ℝ} {u' w' : Fin 3 → ℝ} {t : ℝ}
    (hu : HasDerivAt u u' t) (hw : HasDerivAt w w' t) :
    HasDerivAt (fun s => u s ⨯₃ w s) (u' ⨯₃ w t + u t ⨯₃ w') t := by
  rw [hasDerivAt_pi] at hu hw ⊢
  intro i
  fin_cases i
  · have := ((hu 1).mul (hw 2)).sub ((hu 2).mul (hw 1))
    convert this using 1; simp [cross_apply]; ring
  · have := ((hu 2).mul (hw 0)).sub ((hu 0).mul (hw 2))
    convert this using 1; simp [cross_apply]; ring
  · have := ((hu 0).mul (hw 1)).sub ((hu 1).mul (hw 0))
    convert this using 1; simp [cross_apply]; ring

/-- Angular momentum rate: with ṙ = v and v̇ = c r + a (any central term c r, e.g. −μ r/|r|³),
    ḣ = r × a. -/
theorem momentum_rate {r v : ℝ → Fin 3 → ℝ} {a : Fin 3 → ℝ} {c t : ℝ}
    (hr : HasDerivAt r (v t) t) (hv : HasDerivAt v (c • r t + a) t) :
    HasDerivAt (fun s => r s ⨯₃ v s) (r t ⨯₃ a) t := by
  have h := cross_hasDerivAt hr hv
  convert h using 1
  simp [map_add, map_smul, cross_self]

/-- Kepler identity: the central acceleration −μ r/ρ³ crossed with h = r × v, over μ, equals
    (v − (r̂·v) r̂)/ρ, the rate of the unit vector r̂ (ρ = |r| > 0). -/
theorem kepler_unit_rate (r v : Fin 3 → ℝ) (μ ρ : ℝ) (hμ : μ ≠ 0) (hρ : ρ ≠ 0)
    (hnorm : r ⬝ᵥ r = ρ ^ 2) :
    (1 / μ) • ((-(μ / ρ ^ 3)) • r ⨯₃ (r ⨯₃ v)) = (1 / ρ) • v - ((r ⬝ᵥ v) / ρ ^ 3) • r := by
  rw [cross_cross_eq_smul_sub_smul']
  ext i
  simp only [Pi.smul_apply, Pi.sub_apply, smul_eq_mul, hnorm]
  field_simp
  ring

/-- Rate of the eccentricity vector's dynamical part: with ṙ = v, v̇ = −(μ/ρ³) r + a and h = r × v,
    d/dt [(v × h)/μ] = (v − (r̂·v) r̂)/ρ + (a × h + v × (r × a))/μ. The first term is exactly the
    rate of r/|r|, so ė = (a × h + v × (r × a))/μ. -/
theorem eccentricity_rate {r v : ℝ → Fin 3 → ℝ} {a : Fin 3 → ℝ} {μ ρ t : ℝ}
    (hμ : μ ≠ 0) (hρ : ρ ≠ 0) (hnorm : r t ⬝ᵥ r t = ρ ^ 2)
    (hr : HasDerivAt r (v t) t) (hv : HasDerivAt v ((-(μ / ρ ^ 3)) • r t + a) t) :
    HasDerivAt (fun s => (1 / μ) • (v s ⨯₃ (r s ⨯₃ v s)))
      ((1 / ρ) • v t - ((r t ⬝ᵥ v t) / ρ ^ 3) • r t
        + (1 / μ) • (a ⨯₃ (r t ⨯₃ v t) + v t ⨯₃ (r t ⨯₃ a))) t := by
  have hh := momentum_rate hr hv
  have hc := (cross_hasDerivAt hv hh).const_smul (1 / μ)
  convert hc using 1
  rw [← kepler_unit_rate (r t) (v t) μ ρ hμ hρ hnorm, map_add, LinearMap.add_apply, smul_add, smul_add,
    smul_add]
  simp only [LinearMap.map_smul, LinearMap.smul_apply]
  abel

/-- Delaunay relations: F = L − Ω and l = L − ϖ, so L = F + Ω and ϖ = F + Ω − l. -/
theorem mean_longitude (L Ω : ℝ) : (L - Ω) + Ω = L := by ring
theorem mean_perigee (L ϖ Ω : ℝ) : ((L - Ω) + Ω) - (L - ϖ) = ϖ := by ring

end Spec.Moon
