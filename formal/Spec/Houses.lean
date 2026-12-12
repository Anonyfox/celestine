import Mathlib
import Spec.Numerics

/-!
# Houses (rung 9)

Pure spherical geometry. Inputs: the sidereal angle of the meridian θ (RAMC = local sidereal
time), the obliquity ε and the geographic latitude φ, all in radians here (degrees at runtime,
converted by `Spec.Numerics.rad`). Equatorial unit vectors of date: x toward the equinox, z toward
the celestial north pole.

* An ecliptic point of longitude λ is `ecl ε λ = (cos λ, cos ε sin λ, sin ε sin λ)`.
* Every angle and every quadrant cusp is the intersection of the ecliptic with a great circle,
  given by its pole `p`. The plane condition `p · ecl ε λ = 0` is solved by one two-argument
  arctangent, `lon A B = atan2(A, B)` with `A = p.x`, `B = −(p.y cos ε + p.z sin ε)`
  (`dot_ecl_lon`). Of the two antipodal intersections it picks the one on a stated side
  (`cut_unique` makes the side the whole specification).
* MC: meridian, upper half (`mc_spec`, `mc_unique`). ASC: horizon, east half (`asc_spec`), the
  side being the sign of `k = cos ε + tan φ sin ε sin θ` (`asc_east`). `k > 0` outside the polar
  circles (`nonpolar_k`); inside them, where `k < 0`, the same formula (main's and ERFA's
  `pole × zenith` orientation) returns the western intersection: that is the polar convention,
  stated exactly by `asc_east`.
* Regiomontanus and Campanus: house circles through the north point of the horizon and an
  anchor on the equator (Regiomontanus) or on the prime vertical (Campanus) at angle `a` from the
  east point. One cheap form `houseCusp` with `(u, v, w)` covers both (`regio_pole`,
  `campanus_pole`); its altitude and azimuth signs are `sin a · k` and `cos a · k`
  (`house_alt`, `house_az`), so outside the polar circles every cusp lies in its quadrant
  (`regio_spec`, `campanus_spec`).
* Koch: the ascendant at the sidereal angles θ + j·SA/3, SA the MC degree's diurnal semi-arc
  (`koch`, `koch_runtime`, `asc1_eq`, `ecl_decl`).
* Placidus: the right ascension α of a cusp solves α = c + (m/3)·asin(q sin α), q = tan φ tan ε.
  For |q| < 1 the map is a contraction with constant m|q|/3 (`placidus_lipschitz`), so the root
  exists, is unique (`placidus_exists_unique`) and plain iteration has an a-priori bound
  (`placidus_iterate`). The runtime solves the equivalent bracketed form
  `sin 3u = q sin(c + m u)`, |u| ≤ π/6 (`placidus_u_iff`, `placidus_bracket`) by safeguarded
  Newton in t = tan(u/2), which needs no transcendental call per step (`sin_two_arctan`,
  `cos_two_arctan`).
* Equal, Whole Sign, Porphyry: closed forms on `Spec.Numerics.normDeg`.

Over ℝ; binary64 rounding is measured by the tests (ocaml/test/houses).
-/

namespace Spec.Houses

open Real

/-! ## Vectors and atan2 -/

structure V3 where
  x : ℝ
  y : ℝ
  z : ℝ

def dot (a b : V3) : ℝ := a.x * b.x + a.y * b.y + a.z * b.z

def cross (a b : V3) : V3 :=
  ⟨a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x⟩

def neg (a : V3) : V3 := ⟨-a.x, -a.y, -a.z⟩

theorem dot_neg (a b : V3) : dot (neg a) b = -dot a b := by simp [dot, neg]; ring

/-- `atan2 y x` as the argument of `x + i y`: range `(−π, π]`. -/
noncomputable def lon (y x : ℝ) : ℝ := Complex.arg ⟨x, y⟩

theorem norm_mk (x y : ℝ) : ‖(⟨x, y⟩ : ℂ)‖ = √(x ^ 2 + y ^ 2) := by
  rw [Complex.norm_def, Complex.normSq_mk]
  ring_nf

theorem sq_add_sq_pos {x y : ℝ} (h : x ≠ 0 ∨ y ≠ 0) : 0 < x ^ 2 + y ^ 2 := by
  rcases h with h | h
  · have := pow_pos (abs_pos.mpr h) 2
    rw [sq_abs] at this
    positivity
  · have := pow_pos (abs_pos.mpr h) 2
    rw [sq_abs] at this
    positivity

theorem cos_lon {x y : ℝ} (h : x ≠ 0 ∨ y ≠ 0) : cos (lon y x) = x / √(x ^ 2 + y ^ 2) := by
  have hz : (⟨x, y⟩ : ℂ) ≠ 0 := by
    intro hz
    rcases h with h | h
    · exact h (congrArg Complex.re hz)
    · exact h (congrArg Complex.im hz)
  rw [lon, Complex.cos_arg hz, norm_mk]

theorem sin_lon (x y : ℝ) : sin (lon y x) = y / √(x ^ 2 + y ^ 2) := by
  rw [lon, Complex.sin_arg, norm_mk]

/-- atan2 is invariant under a positive common factor (the runtime drops such factors). -/
theorem lon_smul {c : ℝ} (hc : 0 < c) (y x : ℝ) : lon (c * y) (c * x) = lon y x := by
  unfold lon
  have : (⟨c * x, c * y⟩ : ℂ) = (c : ℂ) * ⟨x, y⟩ := by
    apply Complex.ext <;> simp
  rw [this, Complex.arg_real_mul _ hc]

/-! ## The ecliptic and great-circle intersections -/

/-- Equatorial unit vector of the ecliptic point at longitude `l`. -/
noncomputable def ecl (ε l : ℝ) : V3 := ⟨cos l, cos ε * sin l, sin ε * sin l⟩

/-- The intersection's side, as pure algebra in `A`, `B`. -/
noncomputable def side (ε : ℝ) (w : V3) (A B : ℝ) : ℝ := w.x * B + (w.y * cos ε + w.z * sin ε) * A

/-- The key identity: for `l = atan2(A, B)`, `w · ecl ε l = side w A B / √(B² + A²)`. With
`w = p` and `A = p.x`, `B = −(p.y cos ε + p.z sin ε)` the side vanishes: `l` is on the plane. -/
theorem dot_ecl_lon (ε : ℝ) (w : V3) {A B : ℝ} (h : B ≠ 0 ∨ A ≠ 0) :
    dot w (ecl ε (lon A B)) * √(B ^ 2 + A ^ 2) = side ε w A B := by
  have hr : 0 < √(B ^ 2 + A ^ 2) := Real.sqrt_pos.mpr (sq_add_sq_pos h)
  unfold dot ecl side
  rw [cos_lon h, sin_lon]
  field_simp
  ring

theorem dot_ecl_lon_pos (ε : ℝ) (w : V3) {A B : ℝ} (h : B ≠ 0 ∨ A ≠ 0) :
    0 < dot w (ecl ε (lon A B)) ↔ 0 < side ε w A B := by
  have hr : 0 < √(B ^ 2 + A ^ 2) := Real.sqrt_pos.mpr (sq_add_sq_pos h)
  rw [← dot_ecl_lon ε w h]
  constructor
  · intro h1; positivity
  · intro h1; exact pos_of_mul_pos_left h1 hr.le

theorem on_plane_of_side (ε : ℝ) (p : V3) {A B : ℝ} (h : B ≠ 0 ∨ A ≠ 0)
    (hs : side ε p A B = 0) : dot p (ecl ε (lon A B)) = 0 := by
  have hr : 0 < √(B ^ 2 + A ^ 2) := Real.sqrt_pos.mpr (sq_add_sq_pos h)
  have := dot_ecl_lon ε p h
  rw [hs] at this
  rcases mul_eq_zero.mp this with h0 | h0
  · exact h0
  · exact absurd h0 hr.ne'

/-- The antipodal point. -/
theorem ecl_add_pi (ε l : ℝ) : ecl ε (l + π) = neg (ecl ε l) := by
  simp [ecl, neg, sin_add_pi, cos_add_pi]

/-- Uniqueness: a great circle not equal to the ecliptic meets it in two antipodal points, and a
side condition `w · e > 0` keeps exactly one of them. -/
theorem cut_unique (ε : ℝ) (p w : V3) (μ ν : ℝ)
    (hn : p.x ≠ 0 ∨ p.y * cos ε + p.z * sin ε ≠ 0)
    (hμ : dot p (ecl ε μ) = 0) (hν : dot p (ecl ε ν) = 0)
    (wμ : 0 < dot w (ecl ε μ)) (wν : 0 < dot w (ecl ε ν)) : cos μ = cos ν ∧ sin μ = sin ν := by
  set a := p.x
  set P := p.y * cos ε + p.z * sin ε
  have e1 : a * cos μ + P * sin μ = 0 := by
    have := hμ; simp only [dot, ecl] at this; simp only [a, P]; linarith
  have e2 : a * cos ν + P * sin ν = 0 := by
    have := hν; simp only [dot, ecl] at this; simp only [a, P]; linarith
  -- the two unit vectors are parallel
  have hX : cos μ * sin ν - sin μ * cos ν = 0 := by
    have ha : a * (cos μ * sin ν - sin μ * cos ν) = 0 := by linear_combination sin ν * e1 - sin μ * e2
    have hP : P * (cos μ * sin ν - sin μ * cos ν) = 0 := by linear_combination -cos ν * e1 + cos μ * e2
    rcases hn with h | h
    · exact (mul_eq_zero.mp ha).resolve_left h
    · exact (mul_eq_zero.mp hP).resolve_left h
  set D := cos μ * cos ν + sin μ * sin ν
  have hc : cos ν = D * cos μ := by
    have := sin_sq_add_cos_sq μ
    linear_combination (-sin μ) * hX - cos ν * this
  have hs : sin ν = D * sin μ := by
    have := sin_sq_add_cos_sq μ
    linear_combination cos μ * hX - sin ν * this
  have hD2 : D ^ 2 = 1 := by
    have h1 := sin_sq_add_cos_sq μ
    have h2 := sin_sq_add_cos_sq ν
    rw [hc, hs] at h2
    nlinarith [h1, h2]
  have hw : dot w (ecl ε ν) = D * dot w (ecl ε μ) := by
    simp only [dot, ecl]; rw [hc, hs]; ring
  have hDpos : 0 < D := by
    rw [hw] at wν
    exact pos_of_mul_pos_left wν wμ.le |> fun h => by nlinarith [wν, wμ, h]
  have hD : D = 1 := by nlinarith
  constructor
  · rw [hc, hD, one_mul]
  · rw [hs, hD, one_mul]

/-! ## Local frame -/

/-- Zenith of latitude `φ` at sidereal angle `θ`. -/
noncomputable def zenith (φ θ : ℝ) : V3 := ⟨cos φ * cos θ, cos φ * sin θ, sin φ⟩

/-- East point of the horizon; also the pole of the meridian plane. -/
noncomputable def east (θ : ℝ) : V3 := ⟨-sin θ, cos θ, 0⟩

/-- North point of the horizon. -/
noncomputable def north (φ θ : ℝ) : V3 := ⟨-(sin φ * cos θ), -(sin φ * sin θ), cos φ⟩

/-- Equator point on the upper meridian (hour angle 0). -/
noncomputable def upper (θ : ℝ) : V3 := ⟨cos θ, sin θ, 0⟩

theorem sin_cos_ne (θ : ℝ) : sin θ ≠ 0 ∨ cos θ ≠ 0 := by
  by_contra h
  push_neg at h
  have := sin_sq_add_cos_sq θ
  rw [h.1, h.2] at this
  norm_num at this

/-! ## Midheaven -/

/-- MC: `atan2(sin θ, cos ε cos θ)` (Meeus 13; main `calculateMidheaven`). -/
noncomputable def mc (ε θ : ℝ) : ℝ := lon (sin θ) (cos ε * cos θ)

theorem mc_nondeg {ε : ℝ} (hε : 0 < cos ε) (θ : ℝ) : cos ε * cos θ ≠ 0 ∨ sin θ ≠ 0 := by
  rcases sin_cos_ne θ with h | h
  · exact Or.inr h
  · exact Or.inl (mul_ne_zero hε.ne' h)

/-- The MC is on the meridian, on its upper half (hour angle 0, not 12h). -/
theorem mc_spec {ε : ℝ} (hε : 0 < cos ε) (θ : ℝ) :
    dot (east θ) (ecl ε (mc ε θ)) = 0 ∧ 0 < dot (upper θ) (ecl ε (mc ε θ)) := by
  constructor
  · apply on_plane_of_side ε _ (mc_nondeg hε θ)
    simp [side, east]; ring
  · rw [mc, dot_ecl_lon_pos ε _ (mc_nondeg hε θ)]
    have : side ε (upper θ) (sin θ) (cos ε * cos θ) = cos ε := by
      simp only [side, upper]
      linear_combination cos ε * sin_sq_add_cos_sq θ
    rw [this]; exact hε

/-- Any longitude on the upper meridian is the MC (as a direction). -/
theorem mc_unique {ε : ℝ} (hε : 0 < cos ε) (θ μ : ℝ) (h0 : dot (east θ) (ecl ε μ) = 0)
    (h1 : 0 < dot (upper θ) (ecl ε μ)) : cos μ = cos (mc ε θ) ∧ sin μ = sin (mc ε θ) := by
  have hn : (east θ).x ≠ 0 ∨ (east θ).y * cos ε + (east θ).z * sin ε ≠ 0 := by
    rcases sin_cos_ne θ with h | h
    · left; simp [east, h]
    · right; simp [east]; exact ⟨h, hε.ne'⟩
  obtain ⟨a, b⟩ := mc_spec hε θ
  exact cut_unique ε (east θ) (upper θ) μ (mc ε θ) hn h0 a h1 b

/-- The right ascension of the MC is θ: `(cos mc, cos ε sin mc) = s (cos θ, sin θ)`, `s > 0`.
Inverting it recovers (cos θ, sin θ) from a given MC by one normalisation (runtime `frame_of_mc`). -/
theorem mc_ra {ε : ℝ} (hε : 0 < cos ε) (θ : ℝ) :
    ∃ s > 0, cos (mc ε θ) = s * cos θ ∧ cos ε * sin (mc ε θ) = s * sin θ := by
  have h := mc_nondeg hε θ
  have hr : 0 < √((cos ε * cos θ) ^ 2 + sin θ ^ 2) := Real.sqrt_pos.mpr (sq_add_sq_pos h)
  refine ⟨cos ε / √((cos ε * cos θ) ^ 2 + sin θ ^ 2), by positivity, ?_, ?_⟩
  · rw [mc, cos_lon h]; field_simp
  · rw [mc, sin_lon]; field_simp

/-- Declination of an ecliptic point: `z = tan ε · y`, i.e. tan δ = tan ε sin α (α its right
ascension). For the MC (α = θ): tan δ = tan ε sin θ. -/
theorem ecl_decl {ε : ℝ} (hε : cos ε ≠ 0) (l : ℝ) : (ecl ε l).z = tan ε * (ecl ε l).y := by
  simp only [ecl, tan_eq_sin_div_cos]
  field_simp

/-! ## Ascendant -/

/-- ASC: `atan2(cos θ, −(sin θ cos ε + tan φ sin ε))` (Meeus 13; main `calculateAscendant`):
the ecliptic direction of `n_ecl × zenith`. -/
noncomputable def asc (ε φ θ : ℝ) : ℝ := lon (cos θ) (-(sin θ * cos ε + tan φ * sin ε))

/-- The east-side discriminant. -/
noncomputable def k (ε φ θ : ℝ) : ℝ := cos ε + tan φ * sin ε * sin θ

theorem asc_nondeg (ε φ θ : ℝ) (hk : k ε φ θ ≠ 0) :
    -(sin θ * cos ε + tan φ * sin ε) ≠ 0 ∨ cos θ ≠ 0 := by
  by_contra h
  push_neg at h
  apply hk
  have h1 := h.1
  have h2 := h.2
  have : sin θ ^ 2 = 1 := by nlinarith [sin_sq_add_cos_sq θ]
  unfold k
  have e : tan φ * sin ε = -(sin θ * cos ε) := by linarith
  calc cos ε + tan φ * sin ε * sin θ = cos ε - cos ε * sin θ ^ 2 := by rw [e]; ring
    _ = 0 := by rw [this]; ring

/-- On the horizon. -/
theorem asc_on_horizon {φ : ℝ} (hφ : cos φ ≠ 0) (ε θ : ℝ) (hk : k ε φ θ ≠ 0) :
    dot (zenith φ θ) (ecl ε (asc ε φ θ)) = 0 := by
  apply on_plane_of_side ε _ (asc_nondeg ε φ θ hk)
  simp only [side, zenith, tan_eq_sin_div_cos]
  field_simp
  ring

/-- East or west: the side is exactly `k` (over the positive norm). This is the polar
convention: east iff `k > 0`. -/
theorem asc_east (ε φ θ : ℝ) (hk : k ε φ θ ≠ 0) :
    dot (east θ) (ecl ε (asc ε φ θ)) * √((-(sin θ * cos ε + tan φ * sin ε)) ^ 2 + cos θ ^ 2) =
      k ε φ θ := by
  rw [asc, dot_ecl_lon ε _ (asc_nondeg ε φ θ hk)]
  simp only [side, east, k]
  linear_combination cos ε * sin_sq_add_cos_sq θ

/-- Outside the polar circles (|φ| < π/2 − ε, 0 ≤ ε < π/2), `k > 0`. -/
theorem nonpolar_k {ε φ : ℝ} (hε0 : 0 ≤ ε) (hφ : |φ| < π / 2 - ε) (θ : ℝ) : 0 < k ε φ θ := by
  have hφ2 : |φ| < π / 2 := by linarith
  have hcφ : 0 < cos φ := cos_pos_of_mem_Ioo ⟨by linarith [neg_abs_le φ], by linarith [le_abs_self φ]⟩
  have hsε : 0 ≤ sin ε := sin_nonneg_of_nonneg_of_le_pi hε0 (by linarith [abs_nonneg φ, pi_pos])
  have hs1 := neg_one_le_sin θ
  have hs2 := sin_le_one θ
  suffices 0 < cos φ * k ε φ θ from pos_of_mul_pos_right this hcφ.le
  have e : cos φ * k ε φ θ = cos φ * cos ε + sin φ * sin ε * sin θ := by
    simp only [k, tan_eq_sin_div_cos]; field_simp
  rw [e]
  rcases le_or_gt 0 φ with h | h
  · have h1 : φ < π / 2 - ε := by rw [abs_of_nonneg h] at hφ; exact hφ
    have hsφ : 0 ≤ sin φ := sin_nonneg_of_nonneg_of_le_pi h (by linarith [pi_pos])
    have hc : 0 < cos (φ + ε) := cos_pos_of_mem_Ioo ⟨by linarith [pi_pos], by linarith⟩
    rw [cos_add] at hc
    nlinarith [mul_nonneg hsφ hsε]
  · have h1 : -φ < π / 2 - ε := by rw [abs_of_neg h] at hφ; exact hφ
    have hsφ : sin φ ≤ 0 := sin_nonpos_of_nonpos_of_neg_pi_le h.le (by linarith [pi_pos])
    have hc : 0 < cos (φ - ε) := cos_pos_of_mem_Ioo ⟨by linarith, by linarith [pi_pos]⟩
    rw [cos_sub] at hc
    nlinarith [mul_nonpos_iff.mpr (Or.inr ⟨hsφ, hsε⟩)]

/-- Outside the polar circles the ASC is the rising (eastern) intersection with the horizon. -/
theorem asc_spec {ε φ : ℝ} (hε0 : 0 ≤ ε) (hφ : |φ| < π / 2 - ε) (θ : ℝ) :
    dot (zenith φ θ) (ecl ε (asc ε φ θ)) = 0 ∧ 0 < dot (east θ) (ecl ε (asc ε φ θ)) := by
  have hk := nonpolar_k hε0 hφ θ
  have hcφ : cos φ ≠ 0 := (cos_pos_of_mem_Ioo ⟨by linarith [neg_abs_le φ, abs_nonneg φ],
    by linarith [le_abs_self φ]⟩).ne'
  refine ⟨asc_on_horizon hcφ ε θ hk.ne', ?_⟩
  rw [asc, dot_ecl_lon_pos ε _ (asc_nondeg ε φ θ hk.ne')]
  have := asc_east ε φ θ hk.ne'
  rw [asc, dot_ecl_lon ε _ (asc_nondeg ε φ θ hk.ne')] at this
  rw [this]; exact hk

/-- Swiss/main `Asc1(x, f)`: the ascendant for sidereal angle `x − π/2` and pole height `f`. -/
theorem asc1_eq (ε f x : ℝ) :
    asc ε f (x - π / 2) = lon (sin x) (cos ε * cos x - tan f * sin ε) := by
  simp only [asc, cos_sub_pi_div_two, sin_sub_pi_div_two]
  congr 1
  ring

/-! ## Regiomontanus and Campanus -/

/-- The common cheap form: `atan2(sin θ u + cos θ v, cos ε (cos θ u − sin θ v) − sin ε w)`. -/
noncomputable def houseCusp (ε θ u v w : ℝ) : ℝ :=
  lon (sin θ * u + cos θ * v) (cos ε * (cos θ * u - sin θ * v) - sin ε * w)

/-- Its circle's pole. -/
noncomputable def housePole (θ u v w : ℝ) : V3 := ⟨sin θ * u + cos θ * v, sin θ * v - cos θ * u, w⟩

/-- Altitude side for circles through the north point (`sin φ v = cos φ w`). -/
theorem house_alt (ε φ θ u v w : ℝ) (hN : sin φ * v = cos φ * w) :
    side ε (zenith φ θ) (sin θ * u + cos θ * v) (cos ε * (cos θ * u - sin θ * v) - sin ε * w) =
      u * (cos φ * cos ε + sin φ * sin ε * sin θ) := by
  simp only [side, zenith]
  linear_combination (cos φ * cos ε * u) * sin_sq_add_cos_sq θ + (sin ε * cos θ) * hN

/-- Azimuth side (east of the meridian) for any circle. -/
theorem house_az (ε θ u v w : ℝ) :
    side ε (east θ) (sin θ * u + cos θ * v) (cos ε * (cos θ * u - sin θ * v) - sin ε * w) =
      cos ε * v + sin θ * sin ε * w := by
  simp only [side, east]
  linear_combination (cos ε * v) * sin_sq_add_cos_sq θ

theorem house_on (ε θ u v w : ℝ) (h : cos ε * (cos θ * u - sin θ * v) - sin ε * w ≠ 0 ∨
    sin θ * u + cos θ * v ≠ 0) : dot (housePole θ u v w) (ecl ε (houseCusp ε θ u v w)) = 0 := by
  apply on_plane_of_side ε _ h
  simp only [side, housePole]; ring

/-- Regiomontanus anchor: the equator point at angle `a` from the east point toward the upper
meridian (right ascension θ + π/2 − a): cusps 11, 12, 2, 3 are a = 60°, 30°, −30°, −60°. -/
noncomputable def regioAnchor (θ a : ℝ) : V3 :=
  ⟨cos a * (-sin θ) + sin a * cos θ, cos a * cos θ + sin a * sin θ, 0⟩

/-- Campanus anchor: the prime-vertical point at altitude `a` in the east. -/
noncomputable def campanusAnchor (φ θ a : ℝ) : V3 :=
  ⟨cos a * (-sin θ) + sin a * (cos φ * cos θ), cos a * cos θ + sin a * (cos φ * sin θ),
    sin a * sin φ⟩

/-- The Regiomontanus circle through the north point and its anchor has the pole
`housePole θ (cos φ sin a) (cos φ cos a) (sin φ cos a)`. -/
theorem regio_pole (φ θ a : ℝ) :
    housePole θ (cos φ * sin a) (cos φ * cos a) (sin φ * cos a) =
      neg (cross (north φ θ) (regioAnchor θ a)) := by
  simp only [housePole, neg, cross, north, regioAnchor, V3.mk.injEq]
  refine ⟨by ring, by ring, ?_⟩
  linear_combination (-(sin φ * cos a)) * sin_sq_add_cos_sq θ

theorem campanus_pole (φ θ a : ℝ) :
    housePole θ (sin a) (cos a * cos φ) (cos a * sin φ) =
      neg (cross (north φ θ) (campanusAnchor φ θ a)) := by
  simp only [housePole, neg, cross, north, campanusAnchor, V3.mk.injEq]
  refine ⟨?_, ?_, ?_⟩
  · linear_combination (-(sin a * sin θ)) * sin_sq_add_cos_sq φ
  · linear_combination (sin a * cos θ) * sin_sq_add_cos_sq φ
  · linear_combination (-(cos a * sin φ)) * sin_sq_add_cos_sq θ

/-- Runtime Regiomontanus cusp: `houseCusp ε θ (sin a) (cos a) (tan φ cos a)`, which is main's
`Asc1(θ + π/2 − a, atan(tan φ cos a))` (Swiss pole heights `atan(tan φ / 2)`, `atan(tan φ cos 30°)`). -/
noncomputable def regio (ε φ θ a : ℝ) : ℝ := houseCusp ε θ (sin a) (cos a) (tan φ * cos a)

/-- Runtime Campanus cusp: `houseCusp ε θ (sin a) (cos a cos φ) (cos a sin φ)`. -/
noncomputable def campanus (ε φ θ a : ℝ) : ℝ := houseCusp ε θ (sin a) (cos a * cos φ) (cos a * sin φ)

theorem regio_eq {φ : ℝ} (hφ : 0 < cos φ) (ε θ a : ℝ) :
    regio ε φ θ a = houseCusp ε θ (cos φ * sin a) (cos φ * cos a) (sin φ * cos a) := by
  unfold regio houseCusp
  rw [← lon_smul hφ]
  have e1 : cos φ * (sin θ * sin a + cos θ * cos a) = sin θ * (cos φ * sin a) + cos θ * (cos φ * cos a) := by
    ring
  have e2 : cos φ * (cos ε * (cos θ * sin a - sin θ * cos a) - sin ε * (tan φ * cos a)) =
      cos ε * (cos θ * (cos φ * sin a) - sin θ * (cos φ * cos a)) - sin ε * (sin φ * cos a) := by
    simp only [tan_eq_sin_div_cos]; field_simp
  rw [e1, e2]

/-- A house cusp: on the house circle through the north point and the anchor, on the anchor's
side of the horizon. -/
def IsHouseCusp (ε φ θ : ℝ) (anchor : V3) (μ : ℝ) : Prop :=
  dot (cross (north φ θ) anchor) (ecl ε μ) = 0 ∧
    0 < dot (zenith φ θ) anchor * dot (zenith φ θ) (ecl ε μ)

theorem house_spec_of {ε φ θ u v w : ℝ} (anchor : V3)
    (hp : housePole θ u v w = neg (cross (north φ θ) anchor)) (hN : sin φ * v = cos φ * w)
    (hu : 0 < u * dot (zenith φ θ) anchor) (hk : 0 < cos φ * cos ε + sin φ * sin ε * sin θ) :
    IsHouseCusp ε φ θ anchor (houseCusp ε θ u v w) := by
  have hnd : cos ε * (cos θ * u - sin θ * v) - sin ε * w ≠ 0 ∨ sin θ * u + cos θ * v ≠ 0 := by
    by_contra h
    push_neg at h
    have := house_alt ε φ θ u v w hN
    rw [h.1, h.2] at this
    simp [side] at this
    rcases this with h0 | h0
    · rw [h0] at hu; simp at hu
    · linarith
  constructor
  · have := house_on ε θ u v w hnd
    rw [hp, dot_neg] at this
    linarith
  · have hr : 0 < √((cos ε * (cos θ * u - sin θ * v) - sin ε * w) ^ 2 + (sin θ * u + cos θ * v) ^ 2) :=
      Real.sqrt_pos.mpr (sq_add_sq_pos hnd)
    have e := dot_ecl_lon ε (zenith φ θ) hnd
    rw [house_alt ε φ θ u v w hN] at e
    have hd := (eq_div_iff hr.ne').mpr e
    unfold houseCusp
    rw [hd]
    have : dot (zenith φ θ) anchor * (u * (cos φ * cos ε + sin φ * sin ε * sin θ) /
        √((cos ε * (cos θ * u - sin θ * v) - sin ε * w) ^ 2 + (sin θ * u + cos θ * v) ^ 2)) =
        (u * dot (zenith φ θ) anchor) * (cos φ * cos ε + sin φ * sin ε * sin θ) /
        √((cos ε * (cos θ * u - sin θ * v) - sin ε * w) ^ 2 + (sin θ * u + cos θ * v) ^ 2) := by ring
    rw [this]
    exact div_pos (mul_pos hu hk) hr

/-- Outside the polar circles every Regiomontanus cusp (a ≠ 0, |a| < π) lies on its circle on the
anchor's side of the horizon; with `house_az` (side `cos a · k`) it is in its quadrant. -/
theorem regio_spec {ε φ : ℝ} (hε0 : 0 ≤ ε) (hφ : |φ| < π / 2 - ε) (θ a : ℝ) (ha : sin a ≠ 0) :
    IsHouseCusp ε φ θ (regioAnchor θ a) (regio ε φ θ a) := by
  have hcφ : 0 < cos φ := cos_pos_of_mem_Ioo ⟨by linarith [neg_abs_le φ, abs_nonneg φ],
    by linarith [le_abs_self φ]⟩
  have hk := nonpolar_k hε0 hφ θ
  rw [regio_eq hcφ]
  apply house_spec_of _ (regio_pole φ θ a) (by ring)
  · have : dot (zenith φ θ) (regioAnchor θ a) = cos φ * sin a := by
      simp only [dot, zenith, regioAnchor]
      linear_combination (cos φ * sin a) * sin_sq_add_cos_sq θ
    rw [this]
    have := pow_pos (abs_pos.mpr ha) 2
    rw [sq_abs] at this
    nlinarith [mul_pos hcφ hcφ]
  · have e : cos φ * k ε φ θ = cos φ * cos ε + sin φ * sin ε * sin θ := by
      simp only [k, tan_eq_sin_div_cos]; field_simp
    rw [← e]; positivity

theorem campanus_spec {ε φ : ℝ} (hε0 : 0 ≤ ε) (hφ : |φ| < π / 2 - ε) (θ a : ℝ) (ha : sin a ≠ 0) :
    IsHouseCusp ε φ θ (campanusAnchor φ θ a) (campanus ε φ θ a) := by
  have hcφ : 0 < cos φ := cos_pos_of_mem_Ioo ⟨by linarith [neg_abs_le φ, abs_nonneg φ],
    by linarith [le_abs_self φ]⟩
  have hk := nonpolar_k hε0 hφ θ
  apply house_spec_of _ (campanus_pole φ θ a) (by ring)
  · have : dot (zenith φ θ) (campanusAnchor φ θ a) = sin a := by
      simp only [dot, zenith, campanusAnchor]
      linear_combination (sin a * cos φ ^ 2) * sin_sq_add_cos_sq θ + sin a * sin_sq_add_cos_sq φ
    rw [this]
    have := pow_pos (abs_pos.mpr ha) 2
    rw [sq_abs] at this
    nlinarith
  · have e : cos φ * k ε φ θ = cos φ * cos ε + sin φ * sin ε * sin θ := by
      simp only [k, tan_eq_sin_div_cos]; field_simp
    rw [← e]; positivity

/-! ## Koch -/

/-- Diurnal semi-arc of the MC degree: `π/2 + asin(tan φ tan δ)`, tan δ = tan ε sin θ
(`ecl_decl`, `mc_ra`). -/
noncomputable def semiArcMC (ε φ θ : ℝ) : ℝ := π / 2 + arcsin (tan φ * tan ε * sin θ)

/-- Koch (birthplace) cusp `j` (j = −2, −1, 1, 2 for cusps 11, 12, 2, 3): the ascendant at the
sidereal angle `θ + j · SA/3`, i.e. when the MC degree stood `j` thirds of its diurnal semi-arc
from culmination. -/
noncomputable def koch (ε φ θ j : ℝ) : ℝ := asc ε φ (θ + j * semiArcMC ε φ θ / 3)

/-- Runtime form: one `asin`, one `sin`/`cos` of `D = asin(q sin θ)/3`, then angle addition; it is
Swiss/main `Asc1(θ + π/2 + j(π/6 + D), φ)` (`asc1_eq`), with main's ad3 = D. -/
theorem koch_runtime (ε φ θ j : ℝ) :
    koch ε φ θ j = lon (sin (θ + π / 2 + j * (π / 6 + arcsin (tan φ * tan ε * sin θ) / 3)))
      (cos ε * cos (θ + π / 2 + j * (π / 6 + arcsin (tan φ * tan ε * sin θ) / 3)) -
        tan φ * sin ε) := by
  rw [← asc1_eq, koch, semiArcMC]
  congr 1
  ring

/-! ## Placidus -/

/-- Outside the polar circles `|q| < 1` for `q = tan φ tan ε`. -/
theorem nonpolar_q {ε φ : ℝ} (hε0 : 0 ≤ ε) (hφ : |φ| < π / 2 - ε) : |tan φ * tan ε| < 1 := by
  have hcφ : 0 < cos φ := cos_pos_of_mem_Ioo ⟨by linarith [neg_abs_le φ, abs_nonneg φ],
    by linarith [le_abs_self φ]⟩
  have hcε : 0 < cos ε := cos_pos_of_mem_Ioo ⟨by linarith [pi_pos], by linarith [abs_nonneg φ]⟩
  have hsε : 0 ≤ sin ε := sin_nonneg_of_nonneg_of_le_pi hε0 (by linarith [abs_nonneg φ, pi_pos])
  have key : |sin φ| * sin ε < cos φ * cos ε := by
    rcases le_or_gt 0 φ with h | h
    · have h1 : φ < π / 2 - ε := by rw [abs_of_nonneg h] at hφ; exact hφ
      have hsφ : 0 ≤ sin φ := sin_nonneg_of_nonneg_of_le_pi h (by linarith [pi_pos])
      have hc : 0 < cos (φ + ε) := cos_pos_of_mem_Ioo ⟨by linarith [pi_pos], by linarith⟩
      rw [cos_add] at hc
      rw [abs_of_nonneg hsφ]; linarith
    · have h1 : -φ < π / 2 - ε := by rw [abs_of_neg h] at hφ; exact hφ
      have hsφ : sin φ ≤ 0 := sin_nonpos_of_nonpos_of_neg_pi_le h.le (by linarith [pi_pos])
      have hc : 0 < cos (φ - ε) := cos_pos_of_mem_Ioo ⟨by linarith, by linarith [pi_pos]⟩
      rw [cos_sub] at hc
      rw [abs_of_nonpos hsφ]; linarith
  have e : |tan φ * tan ε| = |sin φ| * sin ε / (cos φ * cos ε) := by
    rw [tan_eq_sin_div_cos, tan_eq_sin_div_cos, abs_mul, abs_div, abs_div, abs_of_pos hcφ,
      abs_of_pos hcε, abs_of_nonneg hsε]
    field_simp
  rw [e, div_lt_one (mul_pos hcφ hcε)]
  exact key

/-- The Placidus fixed-point map for the right ascension α of a cusp:
`c + (m/3) asin(q sin α)` with `q = tan φ tan ε` (so `asin(q sin α)` is the ascensional difference
AD of the ecliptic point with right ascension α, by `ecl_decl`). -/
noncomputable def placidusMap (q c m α : ℝ) : ℝ := c + m / 3 * arcsin (q * sin α)

/-- The four cusps trisect the semi-arcs SA = π/2 + AD (diurnal) and NSA = π − SA (nocturnal):
cusp 11 at hour angle −SA/3 (c = θ + π/6, m = 1), cusp 12 at −2SA/3 (θ + π/3, 2), cusp 2 at
2·NSA/3 before the lower meridian (θ + 2π/3, 2), cusp 3 at NSA/3 before it (θ + 5π/6, 1). -/
theorem placidus_trisection (θ AD : ℝ) :
    θ + π / 6 + 1 / 3 * AD = θ + (π / 2 + AD) / 3 ∧
    θ + π / 3 + 2 / 3 * AD = θ + 2 * (π / 2 + AD) / 3 ∧
    θ + 2 * π / 3 + 2 / 3 * AD = θ + π - 2 * (π - (π / 2 + AD)) / 3 ∧
    θ + 5 * π / 6 + 1 / 3 * AD = θ + π - (π - (π / 2 + AD)) / 3 := by
  refine ⟨by ring, by ring, by ring, by ring⟩

theorem arcsin_q_sin_deriv {q : ℝ} (hq : |q| < 1) (α : ℝ) :
    HasDerivAt (fun x => arcsin (q * sin x)) (1 / √(1 - (q * sin α) ^ 2) * (q * cos α)) α := by
  have hb : |q * sin α| < 1 := by
    rw [abs_mul]
    calc |q| * |sin α| ≤ |q| * 1 := mul_le_mul_of_nonneg_left (abs_sin_le_one α) (abs_nonneg q)
      _ < 1 := by linarith
  have h1 : q * sin α ≠ -1 := by intro h; rw [h] at hb; norm_num at hb
  have h2 : q * sin α ≠ 1 := by intro h; rw [h] at hb; norm_num at hb
  exact (Real.hasDerivAt_arcsin h1 h2).comp α ((hasDerivAt_sin α).const_mul q)

/-- `|d/dα asin(q sin α)| ≤ |q|`. -/
theorem arcsin_q_sin_deriv_le {q : ℝ} (hq : |q| < 1) (α : ℝ) :
    |1 / √(1 - (q * sin α) ^ 2) * (q * cos α)| ≤ |q| := by
  have hq2 : q ^ 2 < 1 := by
    have := sq_abs q; nlinarith [abs_nonneg q]
  have hs := sin_sq_le_one α
  have hD : 0 < 1 - (q * sin α) ^ 2 := by nlinarith [sq_nonneg (sin α), sq_nonneg q]
  have hr : 0 < √(1 - (q * sin α) ^ 2) := Real.sqrt_pos.mpr hD
  rw [abs_mul, abs_div, abs_one, abs_of_pos hr, one_div_mul_eq_div, div_le_iff₀ hr]
  have e : |q| * √(1 - (q * sin α) ^ 2) = √(q ^ 2 * (1 - (q * sin α) ^ 2)) := by
    rw [Real.sqrt_mul (sq_nonneg q), Real.sqrt_sq_eq_abs]
  rw [e]
  apply Real.le_sqrt_of_sq_le
  rw [sq_abs, mul_pow]
  nlinarith [sin_sq_add_cos_sq α, sq_nonneg (q * sin α), sq_nonneg q, sq_nonneg (sin α)]

/-- Contraction: the map is Lipschitz with constant `m|q|/3` (≤ 2|q|/3 < 1 outside the polar
circles). -/
theorem placidus_lipschitz {q : ℝ} (hq : |q| < 1) (c : ℝ) {m : ℝ} (hm : 0 ≤ m) (x y : ℝ) :
    |placidusMap q c m x - placidusMap q c m y| ≤ m / 3 * |q| * |x - y| := by
  have hd : ∀ α ∈ (Set.univ : Set ℝ), HasDerivWithinAt (placidusMap q c m)
      (m / 3 * (1 / √(1 - (q * sin α) ^ 2) * (q * cos α))) Set.univ α := by
    intro α _
    exact (((arcsin_q_sin_deriv hq α).const_mul (m / 3)).const_add c).hasDerivWithinAt
  have hb : ∀ α ∈ (Set.univ : Set ℝ),
      ‖m / 3 * (1 / √(1 - (q * sin α) ^ 2) * (q * cos α))‖ ≤ m / 3 * |q| := by
    intro α _
    rw [Real.norm_eq_abs, abs_mul, abs_of_nonneg (by positivity : 0 ≤ m / 3)]
    exact mul_le_mul_of_nonneg_left (arcsin_q_sin_deriv_le hq α) (by positivity)
  have := convex_univ.norm_image_sub_le_of_norm_hasDerivWithin_le hd hb (Set.mem_univ y)
    (Set.mem_univ x)
  simpa [Real.norm_eq_abs] using this

/-- Existence and uniqueness of the cusp's right ascension (Banach), for `0 ≤ m ≤ 2`. -/
theorem placidus_exists_unique {q : ℝ} (hq : |q| < 1) (c : ℝ) {m : ℝ} (hm : 0 ≤ m) (hm2 : m ≤ 2) :
    ∃! α, placidusMap q c m α = α := by
  have hK : 0 ≤ m / 3 * |q| := by positivity
  have hK1 : m / 3 * |q| < 1 := by nlinarith [abs_nonneg q]
  have hlip : LipschitzWith ⟨m / 3 * |q|, hK⟩ (placidusMap q c m) := by
    apply LipschitzWith.of_dist_le_mul
    intro x y
    rw [Real.dist_eq, Real.dist_eq]
    exact placidus_lipschitz hq c hm x y
  have hc : ContractingWith ⟨m / 3 * |q|, hK⟩ (placidusMap q c m) :=
    ⟨by rw [← NNReal.coe_lt_coe]; exact hK1, hlip⟩
  refine ⟨ContractingWith.fixedPoint _ hc, ContractingWith.fixedPoint_isFixedPt hc, ?_⟩
  intro y hy
  exact ContractingWith.fixedPoint_unique hc hy

/-- A-priori bound for plain iteration from any start `x`: the error after `n` steps is at most
`|x − g x| · Kⁿ / (1 − K)`, `K = m|q|/3`. -/
theorem placidus_iterate {q : ℝ} (hq : |q| < 1) (c : ℝ) {m : ℝ} (hm : 0 ≤ m) (hm2 : m ≤ 2)
    {α : ℝ} (hα : placidusMap q c m α = α) (x : ℝ) (n : ℕ) :
    |(placidusMap q c m)^[n] x - α| ≤ |x - placidusMap q c m x| * (m / 3 * |q|) ^ n /
      (1 - m / 3 * |q|) := by
  have hK : 0 ≤ m / 3 * |q| := by positivity
  have hK1 : m / 3 * |q| < 1 := by nlinarith [abs_nonneg q]
  have hlip : LipschitzWith ⟨m / 3 * |q|, hK⟩ (placidusMap q c m) := by
    apply LipschitzWith.of_dist_le_mul
    intro x y
    rw [Real.dist_eq, Real.dist_eq]
    exact placidus_lipschitz hq c hm x y
  have hc : ContractingWith ⟨m / 3 * |q|, hK⟩ (placidusMap q c m) :=
    ⟨by rw [← NNReal.coe_lt_coe]; exact hK1, hlip⟩
  have hfix : α = ContractingWith.fixedPoint _ hc := ContractingWith.fixedPoint_unique hc hα
  have := ContractingWith.apriori_dist_iterate_fixedPoint_le hc x n
  rw [← hfix, Real.dist_eq, Real.dist_eq] at this
  simpa using this

/-- The bracketed form used at runtime: for |u| ≤ π/6, `sin 3u = q sin(c + m u)` holds exactly when
`c + m u` is the fixed point. -/
theorem placidus_u_iff {q : ℝ} (hq : |q| ≤ 1) (c : ℝ) {m : ℝ} (hm : m ≠ 0) {u : ℝ}
    (hu : |u| ≤ π / 6) :
    sin (3 * u) = q * sin (c + m * u) ↔ placidusMap q c m (c + m * u) = c + m * u := by
  have h3 : -(π / 2) ≤ 3 * u ∧ 3 * u ≤ π / 2 := by
    constructor <;> linarith [abs_le.mp hu |>.1, abs_le.mp hu |>.2]
  have hb : -1 ≤ q * sin (c + m * u) ∧ q * sin (c + m * u) ≤ 1 := by
    have : |q * sin (c + m * u)| ≤ 1 := by
      rw [abs_mul]
      calc |q| * |sin (c + m * u)| ≤ 1 * 1 :=
            mul_le_mul hq (abs_sin_le_one _) (abs_nonneg _) zero_le_one
        _ = 1 := by ring
    exact abs_le.mp this
  unfold placidusMap
  constructor
  · intro h
    rw [← h, arcsin_sin h3.1 h3.2]
    ring
  · intro h
    have : arcsin (q * sin (c + m * u)) = 3 * u := by
      have h' : m / 3 * arcsin (q * sin (c + m * u)) = m / 3 * (3 * u) := by linarith
      have hm3 : m / 3 ≠ 0 := by positivity
      exact mul_left_cancel₀ hm3 h'
    rw [← this, sin_arcsin hb.1 hb.2]

/-- Every fixed point has this form, with `u = asin(q sin α)/3`, |u| ≤ π/6. -/
theorem placidus_u_of_fixed {q c m α : ℝ} (hα : placidusMap q c m α = α) :
    |arcsin (q * sin α) / 3| ≤ π / 6 ∧ α = c + m * (arcsin (q * sin α) / 3) := by
  constructor
  · rw [abs_le]
    constructor <;> linarith [neg_pi_div_two_le_arcsin (q * sin α), arcsin_le_pi_div_two (q * sin α)]
  · unfold placidusMap at hα; linarith

/-- The residual `sin 3u − q sin(c + m u)` changes sign across the bracket `[−π/6, π/6]`, so
bisection always applies and (by `placidus_u_iff`, `placidus_exists_unique`) the sign change is the
unique root. -/
theorem placidus_bracket {q : ℝ} (hq : |q| < 1) (c m : ℝ) :
    sin (3 * (-(π / 6))) - q * sin (c + m * (-(π / 6))) < 0 ∧
      0 < sin (3 * (π / 6)) - q * sin (c + m * (π / 6)) := by
  have hb : ∀ x, |q * sin x| < 1 := fun x => by
    rw [abs_mul]
    calc |q| * |sin x| ≤ |q| * 1 := mul_le_mul_of_nonneg_left (abs_sin_le_one x) (abs_nonneg q)
      _ < 1 := by linarith
  have e1 : sin (3 * (-(π / 6))) = -1 := by
    rw [show 3 * (-(π / 6)) = -(π / 2) by ring, sin_neg, sin_pi_div_two]
  have e2 : sin (3 * (π / 6)) = 1 := by rw [show 3 * (π / 6) = π / 2 by ring, sin_pi_div_two]
  rw [e1, e2]
  constructor
  · linarith [(abs_lt.mp (hb (c + m * (-(π / 6))))).1]
  · linarith [(abs_lt.mp (hb (c + m * (π / 6)))).2]

/-- Half-angle parametrisation `u = 2 atan t`: rational sine and cosine, so a Newton step in `t`
needs no transcendental call. -/
theorem sin_two_arctan (t : ℝ) : sin (2 * arctan t) = 2 * t / (1 + t ^ 2) := by
  have h : 0 < 1 + t ^ 2 := by positivity
  rw [sin_two_mul, sin_arctan, cos_arctan]
  field_simp
  rw [Real.sq_sqrt h.le]

theorem cos_two_arctan (t : ℝ) : cos (2 * arctan t) = (1 - t ^ 2) / (1 + t ^ 2) := by
  have h : 0 < 1 + t ^ 2 := by positivity
  rw [cos_two_mul, cos_arctan]
  field_simp
  rw [Real.sq_sqrt h.le]
  ring

/-- The bracket in `t`: `u = ±π/6` at `t = ±tan(π/12)`, and `t ↦ 2 atan t` is increasing. -/
theorem bracket_t : 2 * arctan (tan (π / 12)) = π / 6 := by
  rw [arctan_tan (by linarith [pi_pos]) (by linarith [pi_pos])]
  ring

/-- The cusp longitude from its right ascension α: the ecliptic point with RA α is `mc ε α`
(`mc_ra`). -/
noncomputable def placidusLon (ε α : ℝ) : ℝ := mc ε α

/-! ## Equal, Whole Sign, Porphyry (degrees) -/

open Spec.Numerics in
/-- Equal houses: cusp `i` (0-based) at `ASC + 30 i`. -/
noncomputable def equal (a : ℝ) (i : ℕ) : ℝ := normDeg (a + 30 * i)

open Spec.Numerics in
/-- Whole Sign: cusp `i` at the start of the sign holding the ASC, plus `30 i`. -/
noncomputable def wholeSign (a : ℝ) (i : ℕ) : ℝ := normDeg (30 * ⌊normDeg a / 30⌋ + 30 * i)

open Spec.Numerics in
/-- The first whole-sign cusp is the start of the ascendant's sign. -/
theorem wholeSign_first (a : ℝ) :
    wholeSign a 0 ≤ normDeg a ∧ normDeg a < wholeSign a 0 + 30 := by
  have h0 := normDeg_nonneg a
  have h1 := normDeg_lt a
  have fl0 : (0 : ℝ) ≤ ⌊normDeg a / 30⌋ := by
    exact_mod_cast Int.floor_nonneg.mpr (by positivity)
  have fl1 := Int.floor_le (normDeg a / 30)
  have fl2 := Int.lt_floor_add_one (normDeg a / 30)
  have e : wholeSign a 0 = 30 * ⌊normDeg a / 30⌋ := by
    unfold wholeSign
    apply normDeg_unique _ _ 0 (by positivity) (by linarith) (by simp)
  rw [e]
  constructor <;> linarith

open Spec.Numerics in
/-- Main's signed separation in `(−180, 180]` (`signedAngularSeparation`). -/
noncomputable def sep (a b : ℝ) : ℝ :=
  let d := normDeg b - normDeg a
  if 180 < d then d - 360 else if d ≤ -180 then d + 360 else d

open Spec.Numerics in
/-- Porphyry: each quadrant between the angles trisected in ecliptic longitude. Cusps 2, 3 from
ASC toward IC; 11, 12 from MC toward ASC; the others opposite. -/
noncomputable def porphyry (a m : ℝ) : Fin 4 → ℝ := fun j =>
  match j with
  | 0 => normDeg (a + sep a (m + 180) / 3)
  | 1 => normDeg (a + 2 * sep a (m + 180) / 3)
  | 2 => normDeg (m + sep m a / 3)
  | 3 => normDeg (m + 2 * sep m a / 3)

end Spec.Houses
