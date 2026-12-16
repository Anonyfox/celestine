import Spec.Reals

/-!
# Solar-system dynamics (module 3, stage P)

The governing equations integrated by the test oracle (`ocaml/oracle/dynamics.ml`). AU, AU/day,
μ = GM in AU³/day², TDB days, fixed barycentric ICRF axes. Inputs: DE440 μ and constants
(header.440) and one barycentric state per body at JD 2451545.0 TDB
(`ocaml/gen/inputs/epoch_states.tsv`).

1. **Newton:** body i feels `Σⱼ μⱼ (pⱼ − pᵢ)/|pⱼ − pᵢ|³` (`pull`, `accel`). One reciprocal cube per
   pair serves both bodies (`pair_reaction`) and the barycentre moves uniformly
   (`total_force_zero`).
2. **Full 1PN (Einstein–Infeld–Hoffmann, Park et al. 2021 eq. 27)** from every major source
   (`eih`); its single static-source limit is the solar Schwarzschild term (`eih_schwarzschild`).
3. **Earth's J₂ and spin axis:** a body at geocentric r feels `quad` (Earth the reaction). The
   reaction torque turns the axis k (`quad_torque`), with the measured dynamical ellipticity H and
   the geodetic precession Ω × k; the rate is ⟂ k, so |k| = 1 is kept (`axis_rate_orthogonal`).
   Precession and nutation are outputs.
4. **Lagged Earth tides** raised by Moon and Sun (Park et al. 2021 eq. 35): the induced degree-2
   potential split by the addition theorem into zonal, diurnal and semidiurnal bands
   (`band0..2`, `addition_theorem`), each with its Love number, orbital lag and rotational lag. Each
   band is g(r)/r⁵ with g homogeneous of degree two; the force is its gradient
   (`homogeneous_gradient`). ṅ is an output, checked against LLR; for a circular orbit it
   corresponds to the along-track acceleration of `tidal_along_track`.
5. **The Moon's figure** (J₂, C₂₂) in the Cassini state, long axis on the mean Earth direction
   (`Figure.field`; with the long axis on the line of centres one radial term, `Figure.locked`),
   and tides raised on the Moon by Earth (the same potential with the lunar k₂).
6. **The Sun's J₂:** `quad` with μ☉, J₂☉, R☉ and the IAU solar pole; the Sun feels the reaction.

Not modelled: physical libration dynamics, the lunar core, Earth J₃/J₄, Lense–Thirring.
-/

namespace Spec.Dynamics

open Reals Reals.V3

variable {R : Type} [Reals R]

/-- |a|. -/
noncomputable def norm (a : V3 R) : R := sqrt (dot a a)

def zero : V3 R := ⟨0, 0, 0⟩

/-! ## Newton -/

/-- Acceleration of a body at `p` due to a body of parameter `μ` at `q` (zero for `q = p`). -/
noncomputable def pull (μ : R) (p q : V3 R) : V3 R := smul (μ / norm (sub q p) ^ 3) (sub q p)

/-- One shared reciprocal cube: the two pulls of a pair are opposite after weighting. -/
theorem pair_reaction (μi μj : R) (p q : V3 R) :
    add (smul μi (pull μj p q)) (smul μj (pull μi q p)) = zero := by
  have : norm (sub p q) = norm (sub q p) := by unfold norm; congr 1; simp only [dot, sub]; grind
  unfold pull; rw [this]; simp only [smul, add, sub, zero, V3.mk.injEq]; grind

/-- Sum of vectors. -/
def vsum {α : Type} : List α → (α → V3 R) → V3 R
  | [], _ => zero
  | a :: l, f => add (f a) (vsum l f)

/-- Acceleration of a body at `p` in a system of bodies `(μ, position)`. -/
noncomputable def accel (bs : List (R × V3 R)) (p : V3 R) : V3 R := vsum bs (fun b => pull b.1 p b.2)

/-- A double sum of an antisymmetric function vanishes. -/
theorem double_sum_antisymm {α : Type} (f : α → α → R) (h : ∀ a b, f a b + f b a = 0) (l : List α) :
    (l.map fun a => (l.map fun b => f a b).sum).sum = 0 := by
  have split : ∀ (g k : α → R) (m : List α),
      (m.map fun a => g a + k a).sum = (m.map g).sum + (m.map k).sum := by
    intro g k m; induction m with
    | nil => simp; grind
    | cons a m ih => simp only [List.map_cons, List.sum_cons, ih]; grind
  have cancel : ∀ x (m : List α), (m.map fun b => f x b).sum + (m.map fun a => f a x).sum = 0 := by
    intro x m; induction m with
    | nil => simp; grind
    | cons a m ih => simp only [List.map_cons, List.sum_cons]; have := h x a; grind
  induction l with
  | nil => simp
  | cons x l ih =>
    simp only [List.map_cons, List.sum_cons, split]
    have := h x x; have := cancel x l; grind

/-- The μ-weighted forces cancel: the barycentre has zero acceleration. -/
theorem total_force_zero (bs : List (R × V3 R)) :
    vsum bs (fun b => smul b.1 (accel bs b.2)) = zero := by
  have comp : ∀ (c : V3 R → R), (∀ u v, c (add u v) = c u + c v) → (∀ s u, c (smul s u) = s * c u) →
      c zero = 0 → c (vsum bs (fun b => smul b.1 (accel bs b.2))) = 0 := by
    intro c hadd hsmul hzero
    have hv : ∀ {α : Type} (m : List α) (f : α → V3 R), c (vsum m f) = (m.map fun a => c (f a)).sum := by
      intro α m f; induction m with
      | nil => simp [vsum, hzero]
      | cons a m ih => simp only [vsum, hadd, ih, List.map_cons, List.sum_cons]
    have hm : ∀ (s : R) (m : List (R × V3 R)) (g : R × V3 R → R),
        s * (m.map g).sum = (m.map fun b => s * g b).sum := by
      intro s m g; induction m with
      | nil => simp; grind
      | cons a m ih => simp only [List.map_cons, List.sum_cons, ← ih]; grind
    simp only [hv, hsmul, accel, hm]
    exact double_sum_antisymm (fun a b => a.1 * c (pull b.1 a.2 b.2)) (fun a b => by
      have := congrArg c (pair_reaction a.1 b.1 a.2 b.2); rw [hadd, hsmul, hsmul, hzero] at this
      exact this) bs
  have hx := comp V3.x (fun _ _ => rfl) (fun _ _ => rfl) rfl
  have hy := comp V3.y (fun _ _ => rfl) (fun _ _ => rfl) rfl
  have hz := comp V3.z (fun _ _ => rfl) (fun _ _ => rfl) rfl
  generalize vsum bs (fun b => smul b.1 (accel bs b.2)) = s at hx hy hz ⊢
  cases s; simp_all [zero]

/-! ## Full 1PN and its solar limit -/

/-- Leading solar relativistic acceleration (Schwarzschild, isotropic, γ = β = 1) for heliocentric
`p`, `v`; `c2` is c² in (AU/day)²: `μ/(c²|p|³) ((4μ/|p| − v·v) p + 4 (p·v) v)`. -/
noncomputable def schwarzschild (μ c2 : R) (p v : V3 R) : V3 R :=
  smul (μ / (c2 * norm p ^ 3)) (add (smul (4 * μ / norm p - dot v v) p) (smul (4 * dot p v) v))

/-- EIH correction to body i from source j, with r = pᵢ − pⱼ, y = vᵢ − vⱼ, Newtonian potentials
Uᵢ, Uⱼ and the source's Newtonian acceleration aⱼ:
`μⱼ/(c²|r|³) (H r + (4 r·y + r·vⱼ) y + 7/2 |r|² aⱼ)`,
`H = 4Uᵢ + Uⱼ + |vᵢ|² − 2|y|² + 3/2 (r·vⱼ)²/|r|² + (r·aⱼ)/2`. -/
noncomputable def eih (μj c2 Ui Uj : R) (r y vi vj aj : V3 R) : V3 R :=
  smul (μj / (c2 * norm r ^ 3))
    (add (add (smul (4 * Ui + Uj + dot vi vi - 2 * dot y y + 3 / 2 * dot r vj ^ 2 / dot r r
        + dot r aj / 2) r) (smul (4 * dot r y + dot r vj) y)) (smul (7 / 2 * dot r r) aj))

/-- A single source at rest and unaccelerated, with `Uᵢ = μ/|r|`, gives the Schwarzschild term. -/
theorem eih_schwarzschild (μ c2 : R) (r v : V3 R) :
    eih μ c2 (μ / norm r) 0 r v v zero zero = schwarzschild μ c2 r v := by
  simp only [eih, schwarzschild, smul, add, zero, dot, V3.mk.injEq]; grind

/-! ## Oblateness and the spin axis -/

/-- J₂ acceleration of a body at `r` about the unit axis `k` (`q = r·r`, `w = 1/|r|⁵`,
`K = 3μ J₂ R²/2`): `−K w ((1 − 5(k·r)²/q) r + 2(k·r) k)`. -/
noncomputable def quad (K w q : R) (k r : V3 R) : V3 R :=
  smul (-(K * w)) (add (smul (1 - 5 * dot k r ^ 2 / q) r) (smul (2 * dot k r) k))

/-- Its moment about Earth: only the axis term survives, `r × a = −2Kw (k·r)(r × k)`. The reaction
torque on Earth (its negative times the body's mass) turns the spin axis. -/
theorem quad_torque (K w q : R) (k r : V3 R) :
    cross r (quad K w q k r) = smul (-(2 * K * w * dot k r)) (cross r k) := by
  simp only [quad, cross, smul, add, V3.mk.injEq]; grind

/-- The axis rate `k̇ = s (r × k) + Ω × k` (torque, and geodetic precession with
`Ω = 3/2 μ☉ (r × v)/(c² r³)` for Earth's heliocentric r, v) is perpendicular to the axis, so the
axis stays a unit vector. -/
theorem axis_rate_orthogonal (s : R) (Ω r k : V3 R) :
    dot k (add (smul s (cross r k)) (cross Ω k)) = 0 := by
  simp only [dot, add, smul, cross]; grind

/-! ## Tides -/

/-- Kepler's law `n² a³ = μ` and Gauss's energy equation `μ ȧ/(2a²) = n a aₜ` (circular orbit,
power `v·aₜ`) give the along-track acceleration that produces a measured `ṅ`: `aₜ = −a ṅ / 3`.
`hk` is the time derivative of `n² a³ = μ`. -/
theorem tidal_along_track (n a μ at_ adot ndot : R) (hn : n ≠ 0) (ha : a ≠ 0)
    (hμ : μ = n ^ 2 * a ^ 3) (hk : 2 * n * ndot * a ^ 3 + n ^ 2 * (3 * a ^ 2 * adot) = 0)
    (hg : μ * adot / (2 * a ^ 2) = n * a * at_) : at_ = -a * ndot / 3 := by
  subst hμ
  have hna : n * a ≠ 0 := fun h => by
    rcases Classical.em (n = 0) with h' | h'
    · exact hn h'
    · exact ha (by have : a = n⁻¹ * (n * a) := by grind
                   rw [this, h]; grind)
  have h1 : adot = 2 * at_ / n := by
    have : n * a * (n * adot - 2 * at_) = 0 := by grind
    have : n * adot - 2 * at_ = 0 := by
      have e : n * adot - 2 * at_ = (n * a)⁻¹ * (n * a * (n * adot - 2 * at_)) := by grind
      rw [e, this]; grind
    grind
  have h2 : n * a ^ 2 * (2 * ndot * a + 3 * n * adot) = 0 := by grind
  have h3 : 2 * ndot * a + 3 * n * adot = 0 := by
    have hn2 : n * a ^ 2 ≠ 0 := by
      intro h; apply hna; have : n * a = (n * a ^ 2) * a⁻¹ := by grind
      rw [this, h]; grind
    have e : 2 * ndot * a + 3 * n * adot
        = (n * a ^ 2)⁻¹ * (n * a ^ 2 * (2 * ndot * a + 3 * n * adot)) := by grind
    rw [e, h2]; grind
  rw [h1] at h3; grind

/-- `D(g q^(−5/2)) = Dg q^(−5/2) − (5/2) g q^(−7/2) Dq`: the directional derivative of a band
`g(r)/r⁵` (`q = r·r`) along `r(t) = r₀ + t d`, with `g`, `q` moving at rates `dg`, `dq`. -/
theorem homogeneous_gradient (g q dg dq : R) (hq : 0 < q) :
    HasDeriv (fun t => (g + t * dg) * rpow (q + t * dq) (-(5 / 2)))
      (dg * rpow q (-(5 / 2)) - 5 / 2 * g * rpow q (-(7 / 2)) * dq) 0 := by
  have h1 : HasDeriv (fun t => g + t * dg) (0 + (1 * dg + 0 * 0)) 0 :=
    deriv_add (deriv_const g 0) (deriv_mul (deriv_id 0) (deriv_const dg 0))
  have h2 : HasDeriv (fun t => q + t * dq) (0 + (1 * dq + 0 * 0)) 0 :=
    deriv_add (deriv_const q 0) (deriv_mul (deriv_id 0) (deriv_const dq 0))
  have hr := deriv_rpow (-(5 / 2)) (q + 0 * dq) (by grind)
  have h := deriv_mul h1 (deriv_comp hr h2)
  have e1 : q + 0 * dq = q := by grind
  have e2 : -(5 / 2) - 1 = (-(7 / 2) : R) := by grind
  simp only [e1, e2] at h
  have e : (0 + (1 * dg + 0 * 0)) * rpow q (-(5 / 2)) + (g + 0 * dg) * (-(5 / 2) * rpow q (-(7 / 2))
      * (0 + (1 * dq + 0 * 0))) = dg * rpow q (-(5 / 2)) - 5 / 2 * g * rpow q (-(7 / 2)) * dq := by
    grind
  rw [e] at h; exact h

/-- Band numerators of the P₂ addition theorem in the Earth frame (`z`, `ρ` the polar and
equatorial parts of the Moon's position; starred the lagged tide-raiser, `s = r*·r*`): zonal
`¼(3z² − r²)(3z*²/s − 1)`, diurnal `3 z z* (ρ·ρ*)/s`, semidiurnal `¾(2(ρ·ρ*)² − ρ²ρ*²)/s`. -/
noncomputable def band0 (z rr zs s : R) : R := (3 * z ^ 2 - rr) * (3 * zs ^ 2 / s - 1) / 4
noncomputable def band1 (z zs dotρ s : R) : R := 3 * z * zs * dotρ / s
noncomputable def band2 (ρρ ρsρs dotρ s : R) : R := 3 / 4 * (2 * dotρ ^ 2 - ρρ * ρsρs) / s

/-- The bands add up to the Legendre term: with `r·r = z² + ρ·ρ`, `s = z*² + ρ*·ρ*` and
`cos γ · r r* = z z* + ρ·ρ*`, `Σ gⱼ = r² · ½(3 cos²γ − 1)`, so the unlagged sum is the classical
tide. -/
theorem addition_theorem (z zs ρρ ρsρs dotρ : R) (hs : zs ^ 2 + ρsρs ≠ 0) :
    band0 z (z ^ 2 + ρρ) zs (zs ^ 2 + ρsρs) + band1 z zs dotρ (zs ^ 2 + ρsρs)
      + band2 ρρ ρsρs dotρ (zs ^ 2 + ρsρs)
      = (3 * (z * zs + dotρ) ^ 2 - (z ^ 2 + ρρ) * (zs ^ 2 + ρsρs)) / (2 * (zs ^ 2 + ρsρs)) := by
  unfold band0 band1 band2; grind

/-! ## The Moon's figure -/

namespace Figure

/-- Degree-two potential `k/2 (1/r³ − 3h²/r⁵)` about the axis `z` (h = z·p/|p|), as an
acceleration field. -/
noncomputable def field (k : R) (z p : V3 R) : V3 R :=
  smul (3 * k / 2 / norm p ^ 7)
    (sub (smul (5 * dot z p ^ 2 - dot p p) p) (smul (2 * dot z p * dot p p) z))

/-- `J`, `C`: unnormalised J₂, C₂₂ times the squared reference radius; `x`, `y`, `z` the body axes.
With the long axis `x` along `p`, the figure acts as one radial term. -/
theorem locked (J C : R) (p x y z : V3 R) (long : smul (dot x p) x = p)
    (transverse : dot y p = 0) (polar : dot z p = 0) :
    add (add (field J z p) (field (-2 * C) x p)) (field (2 * C) y p)
      = smul (3 / 2 / norm p ^ 7 * (-(J + 6 * C) * dot p p)) p := by
  have sq : dot x p * dot x p = dot p p := by
    have : dot (smul (dot x p) x) p = dot x p * dot x p := by simp only [dot, smul]; grind
    rw [long] at this; exact this.symm
  have lx := congrArg V3.x long; have ly := congrArg V3.y long; have lz := congrArg V3.z long
  simp only [smul] at lx ly lz
  simp only [field, add, smul, sub, polar, transverse, V3.mk.injEq]
  refine ⟨?_, ?_, ?_⟩ <;> grind

end Figure

end Spec.Dynamics
