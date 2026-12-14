import Mathlib

/-!
# Solar-system dynamics (module 3, stage P)

The governing equations integrated by the test oracle (`ocaml/test/oracle`). Positions in AU,
velocities in AU/day, gravitational parameters μ = GM in AU³/day², time in TDB days, fixed
barycentric ICRF axes. Inputs: DE440 μ and one barycentric state per body at JD 2451545.0 TDB
(`ocaml/gen/inputs/epoch_states.tsv`).

1. **Newton:** body `i` feels `Σ_{j≠i} μⱼ (pⱼ − pᵢ)/|pⱼ − pᵢ|³`. One reciprocal cube per pair serves
   both bodies (`pair_reaction`), and the μ-weighted total vanishes (`total_force_zero`), so the
   barycentre moves uniformly.
2. **Solar relativity (1PN, Schwarzschild, γ = β = 1):** for heliocentric p, v of a body,
   `δa = μ☉/(c²|p|³) · ((4μ☉/|p| − v·v) p + 4 (p·v) v)`.
3. **Tidal braking of the Moon:** the secular part of the Earth–Moon tidal torque, applied as an
   along-track acceleration of the relative orbit. For a circular orbit Gauss's energy equation and
   Kepler's third law give `aₜ = −a ṅ/3` from the measured ṅ (`tidal_along_track`), the same LLR
   input as module 2's ΔT physics.

4. **Earth's oblateness and spin axis:** a body at geocentric `r` feels Earth's J₂ field
   `a = −(3μ⊕J₂R²/(2r⁵)) ((1 − 5(k·r)²/r²) r + 2(k·r) k)` with `k` the unit spin axis; Earth feels
   the reaction. The torque of that reaction turns the axis: `k̇ = 3 μ J₂ (k·r)(r × k)/(c ω r⁵)`
   (`quad_torque`), with `c = C/(M R²)` and `ω` the spin rate, so precession and nutation are
   outputs of the model, not inputs. `k̇ ⊥ k` keeps `|k| = 1` (`axis_rate_orthogonal`). In the
   oracle `J₂/(C/MR²)` is the measured dynamical ellipticity H, and the axis also has the
   geodetic precession `Ω × k` (`geodetic_orthogonal`).

5. **Full 1PN (Einstein–Infeld–Hoffmann, Park et al. 2021 eq. 27)** from every major source j on
   every body i, replacing item 2 (which is its single stationary-source limit, `eih_schwarzschild`):
   with r = pᵢ − pⱼ, y = vᵢ − vⱼ, q = r·r, w = q^(−3/2), Newtonian potentials U and Newtonian
   accelerations aⱼ: `δaᵢⱼ = μⱼ w/c² (H r + (4 r·y + r·vⱼ) y + 7/2 q aⱼ)`,
   `H = 4Uᵢ + Uⱼ + |vᵢ|² − 2|y|² + 3/2 (r·vⱼ)²/q + (r·aⱼ)/2`.
6. **The Moon's locked figure:** with its long axis on the line of centres, its J₂ and C₂₂ act as
   one radial term `−3/2 (J₂ + 6 C₂₂) R² p/|p|⁵` per unit μ (`Figure.locked`, lifted from
   attic/formal/Principles/Locked.lean). Libration and tilt are omitted.

7. **Lagged Earth tides (replaces 3 in the oracle):** a tide-raiser T (Moon or Sun) at `r*` induces
   in Earth the degree-2 potential `U = k₂ G m_T R⁵ /(r*³ r³) P₂(cos γ)`, split by the addition
   theorem into zonal, diurnal and semidiurnal bands with Love numbers k₂₀, k₂₁, k₂₂. Each band uses
   r* delayed by its orbital lag and rotated ahead about Earth's pole by its rotational lag
   (Park et al. 2021 eq. 35). Writing `r = z p + ρ` (p the pole), each band is `g(r)/r⁵` with
   `g` homogeneous of degree two, and the Moon's acceleration is its gradient
   (`homogeneous_gradient`, `band0`, `band1`, `band2`). ṅ is then an output; module 2's LLR value
   checks it.
8. **The Moon's orientation in the Cassini state:** the long axis is on the mean Earth direction (the
   Earth direction turned by M − f, the optical libration). It is derived from the integrated
   orbit, so the figure stays locked without a spurious secular torque. The pole is tilted I to the
   ecliptic, opposite the orbit normal. The figure field is `Figure.field` for J₂ about the pole
   plus C₂₂ on the body axes, which reduces to `Figure.locked` when the long axis is on the
   Earth–Moon line.

9. **Tides raised on the Moon by Earth:** the same induced degree-2 potential with the lunar Love
   number k₂ₘ, the raiser (Earth) seen one lag earlier, and the bulge carried forward by the
   Moon's uniform rotation. It acts on Earth, with the reaction on the Moon. It vanishes for a
   circular synchronous orbit, so it acts through the eccentricity (optical libration).

10. **The Sun's oblateness:** every body at heliocentric `r` feels the Sun's J₂ field, the same
    `quad` as item 4 with `μ☉`, DE440's J₂☉ and R☉, and `k` the IAU solar pole (fixed in the ICRF).
    The Sun feels the reaction; its spin axis is not integrated.

Constants for items 4, 6, 7, 9 and 10 are DE440's own (header.440). Not modelled (to be added only if
the exam's model error shows they matter): free and forced physical libration dynamics, the lunar
core, Earth J₃/J₄ and Lense–Thirring.
-/

namespace Spec.Dynamics

variable {V : Type*} [NormedAddCommGroup V] [InnerProductSpace ℝ V]

/-- Acceleration of a body at `p` due to a body of parameter `μ` at `q`. -/
noncomputable def pull (μ : ℝ) (p q : V) : V := (μ / ‖q - p‖ ^ 3) • (q - p)

/-- One shared reciprocal cube: the two pulls of a pair are opposite after weighting. -/
theorem pair_reaction (μi μj : ℝ) (p q : V) :
    μi • pull μj p q + μj • pull μi q p = 0 := by
  unfold pull
  rw [norm_sub_rev p q, smul_smul, smul_smul, ← neg_sub q p, smul_neg]
  rw [show μi * (μj / ‖q - p‖ ^ 3) = μj * (μi / ‖q - p‖ ^ 3) by ring]
  exact add_neg_cancel _

/-- Total acceleration of body `i` in a finite system. -/
noncomputable def accel {ι : Type*} [Fintype ι] [DecidableEq ι] (μ : ι → ℝ) (p : ι → V) (i : ι) : V :=
  ∑ j ∈ Finset.univ.erase i, pull (μ j) (p i) (p j)

/-- The μ-weighted forces cancel: the barycentre has zero acceleration. -/
theorem total_force_zero {ι : Type*} [Fintype ι] [DecidableEq ι] (μ : ι → ℝ) (p : ι → V) :
    ∑ i, μ i • accel μ p i = 0 := by
  unfold accel
  simp_rw [Finset.smul_sum]
  have hdiag : ∀ i, μ i • pull (μ i) (p i) (p i) = 0 := by intro i; simp [pull]
  have full : ∀ i, ∑ j ∈ Finset.univ.erase i, μ i • pull (μ j) (p i) (p j)
      = ∑ j, μ i • pull (μ j) (p i) (p j) := by
    intro i
    rw [← Finset.add_sum_erase _ _ (Finset.mem_univ i), hdiag, zero_add]
  simp_rw [full]
  set S := ∑ i, ∑ j, μ i • pull (μ j) (p i) (p j)
  have hS : S = -S := by
    calc S = ∑ j, ∑ i, μ i • pull (μ j) (p i) (p j) := Finset.sum_comm
      _ = ∑ j, ∑ i, -(μ j • pull (μ i) (p j) (p i)) := by
          refine Finset.sum_congr rfl fun j _ => Finset.sum_congr rfl fun i _ => ?_
          exact eq_neg_of_add_eq_zero_left (pair_reaction (μ i) (μ j) (p i) (p j))
      _ = -S := by simp only [Finset.sum_neg_distrib]; rfl
  have : (2 : ℝ) • S = 0 := by rw [two_smul]; nth_rewrite 2 [hS]; exact add_neg_cancel S
  exact (smul_eq_zero.mp this).resolve_left (by norm_num)

/-- Leading solar relativistic acceleration (Schwarzschild, isotropic, γ = β = 1) for
heliocentric position `p` and velocity `v`; `c2` is c² in (AU/day)². -/
noncomputable def schwarzschild (μ c2 : ℝ) (p v : V) : V :=
  (μ / (c2 * ‖p‖ ^ 3)) • ((4 * μ / ‖p‖ - inner ℝ v v) • p + (4 * inner ℝ p v) • v)

/-- It vanishes as `c² → ∞` at fixed state: a pure correction. -/
theorem schwarzschild_scale (μ c2 k : ℝ) (p v : V) (hk : k ≠ 0) (hc : c2 ≠ 0) :
    schwarzschild μ (k * c2) p v = k⁻¹ • schwarzschild μ c2 p v := by
  unfold schwarzschild
  rw [smul_smul]
  congr 1
  field_simp

/-! ## Tidal braking from the measured ṅ -/

/-- Kepler's law `n² a³ = μ` held along the orbit: `ṅ = −(3/2) n ȧ / a`. -/
theorem kepler_rate (n a ndot adot : ℝ) (hn : n ≠ 0) (ha : a ≠ 0)
    (h : 2 * n * ndot * a ^ 3 + n ^ 2 * (3 * a ^ 2 * adot) = 0) :
    ndot = -(3 / 2) * n * adot / a := by
  field_simp
  have : a ^ 2 * n * (2 * ndot * a + 3 * n * adot) = 0 := by linear_combination h
  rcases mul_eq_zero.mp this with h1 | h1
  · exact absurd h1 (by positivity)
  · linarith

/-- Gauss, circular orbit: the energy `E = −μ/(2a)` changes at the power `v·aₜ = n a aₜ`, so with
`μ = n²a³`: `ȧ = 2 aₜ / n`. -/
theorem gauss_circular (n a at_ adot μ : ℝ) (hn : n ≠ 0) (ha : a ≠ 0) (hμ : μ = n ^ 2 * a ^ 3)
    (h : μ * adot / (2 * a ^ 2) = n * a * at_) : adot = 2 * at_ / n := by
  subst hμ
  rw [eq_div_iff hn]
  field_simp at h
  linarith

/-- The along-track tidal acceleration that produces a measured `ṅ`: `aₜ = −a ṅ / 3`. -/
theorem tidal_along_track (n a at_ adot ndot : ℝ) (hn : n ≠ 0) (ha : a ≠ 0)
    (hg : adot = 2 * at_ / n) (hk : ndot = -(3 / 2) * n * adot / a) : at_ = -a * ndot / 3 := by
  subst hg
  rw [hk]
  field_simp

/-! ## Earth's oblateness and the spin axis (ℝ³) -/

open Matrix

/-- J₂ acceleration of a body at geocentric `r` (`q = r·r`, `w = 1/r⁵`, `K = 3μ J₂ R²/2`). -/
noncomputable def quad (K w q : ℝ) (k r : Fin 3 → ℝ) : Fin 3 → ℝ :=
  (-(K * w)) • ((1 - 5 * (k ⬝ᵥ r) ^ 2 / q) • r + (2 * (k ⬝ᵥ r)) • k)

/-- The moment of that force about Earth: only the axis term survives, `r × a = −2Kw (k·r)(r × k)`.
The reaction torque on Earth is its negative times the body's mass, which turns the spin axis. -/
theorem quad_torque (K w q : ℝ) (k r : Fin 3 → ℝ) :
    crossProduct r (quad K w q k r) = (-(2 * K * w * (k ⬝ᵥ r))) • crossProduct r k := by
  unfold quad
  rw [LinearMap.map_smul, LinearMap.map_add, LinearMap.map_smul, LinearMap.map_smul,
    cross_self, smul_zero, zero_add, smul_smul]
  congr 1
  ring

/-- Geodetic (de Sitter) precession of the spin axis, `k̇ = Ω × k` with
`Ω = 3/2 μ☉ (r × v)/(c² r³)` for Earth's heliocentric `r`, `v`: also perpendicular to `k`. -/
theorem geodetic_orthogonal (Ω k : Fin 3 → ℝ) : k ⬝ᵥ crossProduct Ω k = 0 := dot_cross_self Ω k

/-- The axis rate is perpendicular to the axis, so the axis stays a unit vector. -/
theorem axis_rate_orthogonal (s : ℝ) (k r : Fin 3 → ℝ) : k ⬝ᵥ (s • crossProduct r k) = 0 := by
  rw [dotProduct_smul, dot_cross_self, smul_zero]

/-! ## Tidal bands: gradient of a degree-two homogeneous function over r⁵ -/

/-- `∇(g/r⁵) = ∇g/r⁵ − 5 g r/r⁷` along any direction `d` and curve `r(t) = r₀ + t d`, written for the
scalar directional derivative: if `g` is homogeneous of degree two its value and derivative
combine as below. Stated on reals: with `q = r·r`, `D(g q^(−5/2)) = Dg · q^(−5/2) − (5/2) g q^(−7/2) Dq`. -/
theorem homogeneous_gradient (g q dg dq : ℝ) (hq : 0 < q) :
    HasDerivAt (fun t => (g + t * dg) * (q + t * dq) ^ (-(5 / 2 : ℝ)))
      (dg * q ^ (-(5 / 2 : ℝ)) - 5 / 2 * g * q ^ (-(7 / 2 : ℝ)) * dq) 0 := by
  have h1 : HasDerivAt (fun t : ℝ => g + t * dg) dg 0 := by
    simpa using ((hasDerivAt_id (0 : ℝ)).mul_const dg).const_add g
  have h2 : HasDerivAt (fun t : ℝ => q + t * dq) dq 0 := by
    simpa using ((hasDerivAt_id (0 : ℝ)).mul_const dq).const_add q
  have h3 := h2.rpow_const (p := -(5 / 2 : ℝ)) (Or.inl (by simp; exact hq.ne'))
  convert h1.mul h3 using 1
  simp only [zero_mul, add_zero]
  rw [show -(5 / 2 : ℝ) - 1 = -(7 / 2) by norm_num]
  ring

/-- Band numerators `gⱼ` of the P₂ addition theorem in the Earth frame (`z`, `ρ` the polar and
equatorial parts of the Moon's position; starred: the lagged tide-raiser, `s = r*·r*`):
zonal `¼(3z² − r²)(3z*²/s − 1)`, diurnal `3 z z* (ρ·ρ*)/s`, semidiurnal `¾(2(ρ·ρ*)² − ρ²ρ*²)/s`.
Their sum over `r⁵` times `1/r*³` is `P₂(cos γ)/(r³ r*³)` (`addition_theorem`). -/
noncomputable def band0 (z rr zs s : ℝ) : ℝ := (3 * z ^ 2 - rr) * (3 * zs ^ 2 / s - 1) / 4
noncomputable def band1 (z zs dotρ s : ℝ) : ℝ := 3 * z * zs * dotρ / s
noncomputable def band2 (ρρ ρsρs dotρ s : ℝ) : ℝ := 3 / 4 * (2 * dotρ ^ 2 - ρρ * ρsρs) / s

/-- The three bands add up to the full Legendre term: with `r·r = z² + ρ·ρ`, `s = z*² + ρ*·ρ*` and
`cos γ · r r* = z z* + ρ·ρ*`, `Σ gⱼ = r² · ½(3 cos²γ − 1)` (so the unlagged sum is the classical
tide). -/
theorem addition_theorem (z zs ρρ ρsρs dotρ : ℝ) (hs' : zs ^ 2 + ρsρs ≠ 0) :
    band0 z (z ^ 2 + ρρ) zs (zs ^ 2 + ρsρs) + band1 z zs dotρ (zs ^ 2 + ρsρs)
      + band2 ρρ ρsρs dotρ (zs ^ 2 + ρsρs)
      = (3 * (z * zs + dotρ) ^ 2 - (z ^ 2 + ρρ) * (zs ^ 2 + ρsρs)) / (2 * (zs ^ 2 + ρsρs)) := by
  unfold band0 band1 band2
  field_simp
  ring

/-! ## Full 1PN and its solar limit -/

/-- EIH correction to body `i` from source `j` (see item 5 of the header). -/
noncomputable def eih (μj c2 Ui Uj : ℝ) (r y vi vj aj : V) : V :=
  (μj / (c2 * ‖r‖ ^ 3)) •
    ((4 * Ui + Uj + inner ℝ vi vi - 2 * inner ℝ y y + 3 / 2 * (inner ℝ r vj) ^ 2 / ‖r‖ ^ 2
        + inner ℝ r aj / 2) • r
      + (4 * inner ℝ r y + inner ℝ r vj) • y + (7 / 2 * ‖r‖ ^ 2) • aj)

/-- A single source at rest and unaccelerated, with `Uᵢ = μ/|r|`, gives item 2's term. -/
theorem eih_schwarzschild (μ c2 : ℝ) (r v : V) :
    eih μ c2 (μ / ‖r‖) 0 r v v 0 0 = schwarzschild μ c2 r v := by
  unfold eih schwarzschild
  simp only [inner_zero_right, add_zero, smul_zero, zero_pow two_ne_zero, mul_zero, zero_div]
  congr 1
  rw [show 4 * (μ / ‖r‖) + inner ℝ v v - 2 * inner ℝ v v = 4 * μ / ‖r‖ - inner ℝ v v by ring]

/-! ## The Moon's locked figure (lifted from attic/formal/Principles/Locked.lean) -/

namespace Figure

abbrev Vec := Fin 3 → ℝ
def dot (p q : Vec) : ℝ := ∑ i, p i * q i
noncomputable def length (p : Vec) := Real.sqrt (dot p p)

/-- Degree-two potential `k/2 (1/r³ − 3h²/r⁵)` about axis `z`, as an acceleration field. -/
noncomputable def field (k : ℝ) (z p : Vec) : Vec := fun i =>
  3 * k / 2 / length p ^ 7 * ((5 * dot z p ^ 2 - dot p p) * p i - 2 * dot z p * dot p p * z i)

/-- J and C are unnormalised J₂ and C₂₂ times the squared reference radius; x, y, z body axes.
With the long axis `x` along `p`, the figure acts as one radial term. -/
theorem locked (J C : ℝ) (p x y z : Vec)
    (long : ∀ i, dot x p * x i = p i)
    (transverse : dot y p = 0) (polar : dot z p = 0) (k : Fin 3) :
    field J z p k + field (-2 * C) x p k + field (2 * C) y p k =
      3 / 2 / length p ^ 7 * (-(J + 6 * C) * dot p p) * p k := by
  have sq : dot x p ^ 2 = dot p p := by
    rw [sq]
    conv_lhs => rhs; unfold dot
    rw [Finset.mul_sum]
    apply Finset.sum_congr rfl
    intro i _
    rw [← mul_assoc, long]
  simp only [field, sq, polar, transverse, zero_pow (by decide : 2 ≠ 0)]
  have eq : 2 * dot x p * dot p p * x k = 2 * dot p p * p k := by
    linear_combination 2 * dot p p * long k
  rw [eq]
  ring

end Figure

end Spec.Dynamics
