import Spec.Numerics

/-!
# Houses (rung 9)

Spherical geometry in radians (degrees at runtime, via `Spec.Numerics.rad`). Inputs: the sidereal
angle of the meridian θ (RAMC), the obliquity ε, the latitude φ. Equatorial unit vectors of date:
x toward the equinox, z toward the celestial north pole.

* An ecliptic point of longitude λ is `ecl ε λ = (cos λ, cos ε sin λ, sin ε sin λ)`. Every angle
  and quadrant cusp is the intersection of the ecliptic with a great circle of pole `p`, solved by
  one atan2: `lon A B` with `A = p.x`, `B = −(p.y cos ε + p.z sin ε)` (`dot_ecl_lon`); of the two
  antipodal intersections a side condition picks one (`cut_unique`).
* MC: upper meridian (`mc_spec`, `mc_unique`). ASC: horizon, on the side of the sign of
  `k = cos ε + tan φ sin ε sin θ` (`asc_east`); `k > 0` outside the polar circles (`nonpolar_k`),
  so there it is the rising point (`asc_spec`). Inside them the same formula (main's and ERFA's
  orientation) gives the western point.
* Regiomontanus, Campanus: circles through the north point and an anchor at angle `a` from the
  east point, one form `houseCusp` (`regio_pole`, `campanus_pole`); outside the polar circles
  every cusp is on its circle, on the anchor's side of the horizon (`regio_spec`, `campanus_spec`).
* Koch: the ascendant at θ + j·SA/3, SA the MC degree's diurnal semi-arc (`koch_runtime`).
* Placidus: the cusp's right ascension solves α = c + (m/3)·asin(q sin α), q = tan φ tan ε,
  |q| < 1 outside the polar circles (`nonpolar_q`). The map is a contraction
  (`placidus_lipschitz`), so the root is unique (`placidus_exists_unique`). The runtime solves
  the equivalent `sin 3u = q sin(c + m u)`, |u| ≤ π/6 (`placidus_u_iff`, `placidus_bracket`), by
  Newton in t = tan(u/2) with rational sin and cos (`sin_two_arctan`, `cos_two_arctan`).
* Equal, Whole Sign, Porphyry: closed forms on `Spec.Numerics.normDeg`.
-/

namespace Spec.Houses

open Reals Reals.V3 Classical

noncomputable section

variable {R : Type} [Reals R]

/-! ## Helpers -/

theorem pi_pos : (0 : R) < pi := by have := pi_gt_three (R := R); grind

theorem pos_of_mul_pos {d r : R} (hr : 0 < r) (h : 0 < d * r) : 0 < d :=
  Classical.byContradiction fun c => by
    have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_right (show d ≤ 0 by grind) (Std.le_of_lt hr)
    grind

theorem sq_pos {x : R} (h : x ≠ 0) : 0 < x * x := by
  have := sq_nonneg' x; have : x * x ≠ 0 := fun e => h (mul_self_eq_zero e); grind

theorem sin_nonneg {x : R} (h0 : 0 ≤ x) (h1 : x < pi) : 0 ≤ sin x := by
  by_cases h : x = 0
  · subst h; rw [sin_zero]; grind
  · have := sin_pos x (by grind) h1; grind

/-- sin vanishes on (−π, π) only at 0. -/
theorem eq_zero_of_sin {x : R} (h1 : -pi < x) (h2 : x < pi) (h : sin x = 0) : x = 0 :=
  Classical.byContradiction fun hx => by
    by_cases hp : 0 < x
    · have := sin_pos x hp h2; grind
    · have := sin_pos (-x) (by grind) (by grind); rw [sin_neg] at this; grind

/-- An angle in (−π, π] is determined by its cosine and sine. -/
theorem angle_eq {a b : R} (ha : -pi < a ∧ a ≤ pi) (hb : -pi < b ∧ b ≤ pi)
    (hc : cos a = cos b) (hs : sin a = sin b) : a = b := by
  have e := cos_sub a b
  have p := sin_sq_add_cos_sq a
  have h2 : (a - b) / 2 + (a - b) / 2 = a - b := by grind
  have c2 := cos_add ((a - b) / 2) ((a - b) / 2)
  have q := sin_sq_add_cos_sq ((a - b) / 2)
  rw [h2] at c2
  have : sin ((a - b) / 2) = 0 := mul_self_eq_zero (by grind)
  have := eq_zero_of_sin (by grind) (by grind) this
  grind

/-- sin is injective on [−π/2, π/2]: `sin(s+d) − sin(s−d) = 2 cos s sin d`. -/
theorem sin_inj {a b : R} (ha : -(pi / 2) ≤ a ∧ a ≤ pi / 2) (hb : -(pi / 2) ≤ b ∧ b ≤ pi / 2)
    (h : sin a = sin b) : a = b :=
  Classical.byContradiction fun hab => by
    have e1 := sin_add ((a + b) / 2) ((a - b) / 2)
    have e2 := sin_sub ((a + b) / 2) ((a - b) / 2)
    rw [show (a + b) / 2 + (a - b) / 2 = a by grind] at e1
    rw [show (a + b) / 2 - (a - b) / 2 = b by grind] at e2
    have := pi_pos (R := R)
    have : a + b = 2 * ((a + b) / 2) := by grind
    have : a - b = 2 * ((a - b) / 2) := by grind
    have : (pi : R) = 2 * (pi / 2) := by grind
    have hc : 0 < cos ((a + b) / 2) := by
      apply cos_pos <;> apply Classical.byContradiction <;> intro <;> apply hab <;> grind
    have hs : sin ((a - b) / 2) ≠ 0 := fun h0 => hab (by
      have := eq_zero_of_sin (x := (a - b) / 2) (by grind) (by grind) h0; grind)
    have : cos ((a + b) / 2) * sin ((a - b) / 2) = 0 := by grind
    have e : sin ((a - b) / 2) = cos ((a + b) / 2) * sin ((a - b) / 2) / cos ((a + b) / 2) := by
      grind
    exact hs (by rw [e, this]; grind)

theorem arcsin_sin {x : R} (h1 : -(pi / 2) ≤ x) (h2 : x ≤ pi / 2) : arcsin (sin x) = x :=
  sin_inj (arcsin_range _) ⟨h1, h2⟩ (sin_arcsin _ (sin_le_one x).1 (sin_le_one x).2)

theorem arctan_of_tan {x : R} (h1 : -(pi / 2) < x) (h2 : x < pi / 2) : arctan (tan x) = x := by
  have hc := cos_pos h1 h2
  have hy := arctan_range (tan x)
  have hcy := cos_pos hy.1 hy.2
  have e := arctan_tan (tan x)
  have h0 : sin (arctan (tan x) - x) = 0 := by rw [sin_sub, e]; unfold tan; grind
  have := pi_pos (R := R); have : (pi : R) = 2 * (pi / 2) := by grind
  have := eq_zero_of_sin (by grind) (by grind) h0
  grind

/-- `sin² x + cos² x = 1`, scaled. -/
theorem pyth_mul (x c : R) : sin x * sin x * c + cos x * cos x * c = c := by
  have := sin_sq_add_cos_sq x; grind

theorem abs_mul_sin (q x : R) : abs (q * sin x) ≤ abs q := by
  have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left (abs_le.mpr (sin_le_one x)) (abs_nonneg q)
  rw [abs_mul]; grind

/-! ## The ecliptic and great-circle intersections -/

/-- `atan2 y x`: the angle of the point (x, y), in (−π, π]. -/
def lon (y x : R) : R := arg x y

theorem norm_pos {A B : R} (h : B ≠ 0 ∨ A ≠ 0) : 0 < sqrt (B * B + A * A) := by
  apply sqrt_pos
  have := sq_nonneg' A; have := sq_nonneg' B
  rcases h with h | h
  · have := sq_pos h; grind
  · have := sq_pos h; grind

/-- atan2 is invariant under a positive common factor (the runtime drops such factors). -/
theorem lon_smul {c : R} (hc : 0 < c) (y x : R) : lon (c * y) (c * x) = lon y x := by
  unfold lon
  by_cases hz : x = 0 ∧ y = 0
  · rw [hz.1, hz.2, show c * 0 = 0 by grind]
  have h : x ≠ 0 ∨ y ≠ 0 := by grind
  have h' : c * x ≠ 0 ∨ c * y ≠ 0 := by
    rcases h with h | h
    · refine Or.inl fun e => h ?_
      have : x = c * x / c := by grind
      rw [this, e]; grind
    · refine Or.inr fun e => h ?_
      have : y = c * y / c := by grind
      rw [this, e]; grind
  have hr := norm_pos (B := x) (A := y) h
  have hs : sqrt (c * x * (c * x) + c * y * (c * y)) = c * sqrt (x * x + y * y) := by
    apply eq_of_sq_eq (sqrt_nonneg _) (mul_nonneg' (Std.le_of_lt hc) (sqrt_nonneg _))
    rw [sqrt_mul_self _ (by have := sq_nonneg' (c * x); have := sq_nonneg' (c * y); grind)]
    have := sqrt_mul_self (x * x + y * y) (by have := sq_nonneg' x; have := sq_nonneg' y; grind)
    grind
  have c1 := arg_cos _ _ h'; have s1 := arg_sin _ _ h'
  have c2 := arg_cos _ _ h; have s2 := arg_sin _ _ h
  rw [hs] at c1 s1
  apply angle_eq (arg_range _ _) (arg_range _ _)
  · have := mul_pos' hc hr
    have : (cos (arg (c * x) (c * y)) - cos (arg x y)) * (c * sqrt (x * x + y * y)) = 0 := by grind
    grind
  · have := mul_pos' hc hr
    have : (sin (arg (c * x) (c * y)) - sin (arg x y)) * (c * sqrt (x * x + y * y)) = 0 := by grind
    grind

/-- Equatorial unit vector of the ecliptic point at longitude `l`. -/
def ecl (ε l : R) : V3 R := ⟨cos l, cos ε * sin l, sin ε * sin l⟩

/-- The intersection's side, as algebra in `A`, `B`. -/
def side (ε : R) (w : V3 R) (A B : R) : R := w.x * B + (w.y * cos ε + w.z * sin ε) * A

/-- The key identity: for `l = atan2(A, B)`, `w · ecl ε l = side w A B / √(B² + A²)`. With
`w = p`, `A = p.x`, `B = −(p.y cos ε + p.z sin ε)` the side vanishes: `l` is on the plane. -/
theorem dot_ecl_lon (ε : R) (w : V3 R) {A B : R} (h : B ≠ 0 ∨ A ≠ 0) :
    dot w (ecl ε (lon A B)) * sqrt (B * B + A * A) = side ε w A B := by
  have := arg_cos B A h; have := arg_sin B A h
  simp only [dot, ecl, side, lon]; grind

theorem on_plane {ε : R} {p : V3 R} {A B : R} (h : B ≠ 0 ∨ A ≠ 0) (hs : side ε p A B = 0) :
    dot p (ecl ε (lon A B)) = 0 := by
  have := dot_ecl_lon ε p h; have := norm_pos h; grind

/-- A great circle other than the ecliptic meets it in two antipodal points; a side condition
`w · e > 0` keeps one. -/
theorem cut_unique (ε : R) (p w : V3 R) (μ ν : R)
    (hn : p.x ≠ 0 ∨ p.y * cos ε + p.z * sin ε ≠ 0)
    (hμ : dot p (ecl ε μ) = 0) (hν : dot p (ecl ε ν) = 0)
    (wμ : 0 < dot w (ecl ε μ)) (wν : 0 < dot w (ecl ε ν)) : cos μ = cos ν ∧ sin μ = sin ν := by
  simp only [dot, ecl] at hμ hν wμ wν
  have pμ := sin_sq_add_cos_sq μ; have pν := sin_sq_add_cos_sq ν
  have hX : cos μ * sin ν - sin μ * cos ν = 0 := by
    rcases hn with h | h
    · have : p.x * (cos μ * sin ν - sin μ * cos ν) = 0 := by grind
      exact Classical.byContradiction fun c => h (by
        have e : p.x = p.x * (cos μ * sin ν - sin μ * cos ν) / (cos μ * sin ν - sin μ * cos ν) := by
          grind
        rw [e, this]; grind)
    · have : (p.y * cos ε + p.z * sin ε) * (cos μ * sin ν - sin μ * cos ν) = 0 := by grind
      exact Classical.byContradiction fun c => h (by
        have e : p.y * cos ε + p.z * sin ε = (p.y * cos ε + p.z * sin ε) *
            (cos μ * sin ν - sin μ * cos ν) / (cos μ * sin ν - sin μ * cos ν) := by grind
        rw [e, this]; grind)
  obtain ⟨D, hD⟩ : ∃ D, D = cos μ * cos ν + sin μ * sin ν := ⟨_, rfl⟩
  have hc : cos ν = D * cos μ := by grind
  have hs : sin ν = D * sin μ := by grind
  rw [hc, hs] at wν pν
  have hD : 0 < D := pos_of_mul_pos wμ (by grind)
  have := eq_of_sq_eq (Std.le_of_lt hD) (show (0 : R) ≤ 1 by grind) (by grind)
  grind

/-! ## Local frame -/

def zenith (φ θ : R) : V3 R := ⟨cos φ * cos θ, cos φ * sin θ, sin φ⟩
/-- East point of the horizon; also the pole of the meridian. -/
def east (θ : R) : V3 R := ⟨-sin θ, cos θ, 0⟩
def north (φ θ : R) : V3 R := ⟨-(sin φ * cos θ), -(sin φ * sin θ), cos φ⟩
/-- Equator point on the upper meridian. -/
def upper (θ : R) : V3 R := ⟨cos θ, sin θ, 0⟩

/-- Outside the polar circles (`0 ≤ ε`, `|φ| < π/2 − ε`): `|sin φ sin ε| < cos φ cos ε`. -/
theorem nonpolar {ε φ : R} (hε0 : 0 ≤ ε) (hφ : abs φ < pi / 2 - ε) :
    0 < cos φ ∧ 0 < cos ε ∧ 0 ≤ sin ε ∧ -(cos φ * cos ε) < sin φ * sin ε ∧
      sin φ * sin ε < cos φ * cos ε := by
  have := le_abs φ; have := pi_pos (R := R); have : (pi : R) = 2 * (pi / 2) := by grind
  have h1 := cos_pos (x := φ + ε) (by grind) (by grind)
  have h2 := cos_pos (x := φ - ε) (by grind) (by grind)
  rw [cos_add] at h1; rw [cos_sub] at h2
  exact ⟨cos_pos (by grind) (by grind), cos_pos (by grind) (by grind), sin_nonneg hε0 (by grind),
    by grind, by grind⟩

/-! ## Midheaven -/

/-- MC: `atan2(sin θ, cos ε cos θ)` (Meeus 13). -/
def mc (ε θ : R) : R := lon (sin θ) (cos ε * cos θ)

theorem mc_nondeg {ε : R} (hε : 0 < cos ε) (θ : R) : cos ε * cos θ ≠ 0 ∨ sin θ ≠ 0 :=
  Classical.byContradiction fun h => by
    have := sin_sq_add_cos_sq θ
    have : cos θ = cos ε * cos θ / cos ε := by grind
    grind

/-- The MC is on the meridian, on its upper half. -/
theorem mc_spec {ε : R} (hε : 0 < cos ε) (θ : R) :
    dot (east θ) (ecl ε (mc ε θ)) = 0 ∧ 0 < dot (upper θ) (ecl ε (mc ε θ)) := by
  have h := mc_nondeg hε θ
  refine ⟨on_plane h (by simp only [side, east]; grind), pos_of_mul_pos (norm_pos h) ?_⟩
  have := pyth_mul θ (cos ε); rw [mc, dot_ecl_lon _ _ h]; simp only [side, upper]; grind

/-- Any longitude on the upper meridian is the MC (as a direction). -/
theorem mc_unique {ε : R} (hε : 0 < cos ε) (θ μ : R) (h0 : dot (east θ) (ecl ε μ) = 0)
    (h1 : 0 < dot (upper θ) (ecl ε μ)) : cos μ = cos (mc ε θ) ∧ sin μ = sin (mc ε θ) := by
  have hn : (east θ).x ≠ 0 ∨ (east θ).y * cos ε + (east θ).z * sin ε ≠ 0 := by
    simp only [east]
    rcases mc_nondeg hε θ with h | h
    · exact Or.inr (by grind)
    · exact Or.inl (by grind)
  exact cut_unique ε (east θ) (upper θ) μ (mc ε θ) hn h0 (mc_spec hε θ).1 h1 (mc_spec hε θ).2

/-- The right ascension of the MC is θ: `(cos mc, cos ε sin mc) = s (cos θ, sin θ)`, `s > 0`, so
(cos θ, sin θ) follows from a given MC by one normalisation. -/
theorem mc_ra {ε : R} (hε : 0 < cos ε) (θ : R) :
    ∃ s, 0 < s ∧ cos (mc ε θ) = s * cos θ ∧ cos ε * sin (mc ε θ) = s * sin θ := by
  have h := mc_nondeg hε θ
  have hr := norm_pos h
  have c := arg_cos _ _ h; have s := arg_sin _ _ h
  refine ⟨cos ε * (sqrt (cos ε * cos θ * (cos ε * cos θ) + sin θ * sin θ))⁻¹,
    mul_pos' hε (inv_pos' hr), ?_, ?_⟩ <;> unfold mc lon <;> grind

/-- Declination of an ecliptic point: tan δ = tan ε sin α (α its right ascension). -/
theorem ecl_decl {ε : R} (hε : cos ε ≠ 0) (l : R) : (ecl ε l).z = tan ε * (ecl ε l).y := by
  simp only [ecl, tan]; grind

/-! ## Ascendant -/

/-- ASC: `atan2(cos θ, −(sin θ cos ε + tan φ sin ε))` (Meeus 13). -/
def asc (ε φ θ : R) : R := lon (cos θ) (-(sin θ * cos ε + tan φ * sin ε))

/-- The east-side discriminant. -/
def k (ε φ θ : R) : R := cos ε + tan φ * sin ε * sin θ

theorem asc_nondeg {ε φ θ : R} (hk : k ε φ θ ≠ 0) :
    -(sin θ * cos ε + tan φ * sin ε) ≠ 0 ∨ cos θ ≠ 0 :=
  Classical.byContradiction fun h => hk (by
    have := sin_sq_add_cos_sq θ
    have e : tan φ * sin ε = -(sin θ * cos ε) := by grind
    unfold k; rw [e]; grind)

theorem asc_on_horizon {ε φ θ : R} (hφ : cos φ ≠ 0) (hk : k ε φ θ ≠ 0) :
    dot (zenith φ θ) (ecl ε (asc ε φ θ)) = 0 :=
  on_plane (asc_nondeg hk) (by simp only [side, zenith, tan]; grind)

/-- East or west: the side is `k` over a positive norm; east iff `k > 0` (the polar convention). -/
theorem asc_east {ε φ θ : R} (hk : k ε φ θ ≠ 0) :
    dot (east θ) (ecl ε (asc ε φ θ)) *
      sqrt (-(sin θ * cos ε + tan φ * sin ε) * -(sin θ * cos ε + tan φ * sin ε) + cos θ * cos θ) =
      k ε φ θ := by
  rw [asc, dot_ecl_lon _ _ (asc_nondeg hk)]
  have := sin_sq_add_cos_sq θ; simp only [side, east, k]; grind

/-- Outside the polar circles `k > 0`. -/
theorem nonpolar_k {ε φ : R} (hε0 : 0 ≤ ε) (hφ : abs φ < pi / 2 - ε) (θ : R) :
    0 < k ε φ θ ∧ 0 < cos φ * cos ε + sin φ * sin ε * sin θ := by
  obtain ⟨hcφ, -, -, h1, h2⟩ := nonpolar hε0 hφ
  have hs := sin_le_one θ
  have hK : 0 < cos φ * cos ε + sin φ * sin ε * sin θ := by
    rcases Std.le_total (a := 0) (b := sin φ * sin ε) with h | h
    · have := mul_nonneg' h (show 0 ≤ sin θ + 1 by grind); grind
    · have := mul_nonneg' (show 0 ≤ -(sin φ * sin ε) by grind) (show 0 ≤ 1 - sin θ by grind); grind
  have : cos φ ≠ 0 := by grind
  have e : k ε φ θ * cos φ = cos φ * cos ε + sin φ * sin ε * sin θ := by unfold k tan; grind
  exact ⟨pos_of_mul_pos hcφ (e ▸ hK), hK⟩

/-- Outside the polar circles the ASC is the rising (eastern) intersection with the horizon. -/
theorem asc_spec {ε φ : R} (hε0 : 0 ≤ ε) (hφ : abs φ < pi / 2 - ε) (θ : R) :
    dot (zenith φ θ) (ecl ε (asc ε φ θ)) = 0 ∧ 0 < dot (east θ) (ecl ε (asc ε φ θ)) := by
  have hk := (nonpolar_k hε0 hφ θ).1
  have hk0 : k ε φ θ ≠ 0 := by grind
  have hc := (nonpolar hε0 hφ).1
  refine ⟨asc_on_horizon (by grind) hk0, pos_of_mul_pos (norm_pos (asc_nondeg hk0)) ?_⟩
  rw [asc_east hk0]; exact hk

/-- Swiss/main `Asc1(x, f)`: the ascendant for sidereal angle `x − π/2` and pole height `f`. -/
theorem asc1_eq (ε f x : R) :
    asc ε f (x - pi / 2) = lon (sin x) (cos ε * cos x - tan f * sin ε) := by
  have c := cos_sub x (pi / 2); have s := sin_sub x (pi / 2)
  rw [sin_pi_div_two, cos_pi_div_two] at c s
  unfold asc; rw [c, s]; congr 1 <;> grind

/-! ## Regiomontanus and Campanus -/

/-- The common form `atan2(sin θ u + cos θ v, cos ε (cos θ u − sin θ v) − sin ε w)`. -/
def houseCusp (ε θ u v w : R) : R :=
  lon (sin θ * u + cos θ * v) (cos ε * (cos θ * u - sin θ * v) - sin ε * w)

/-- Its circle's pole. -/
def housePole (θ u v w : R) : V3 R := ⟨sin θ * u + cos θ * v, sin θ * v - cos θ * u, w⟩

/-- Altitude side, for circles through the north point (`sin φ v = cos φ w`). -/
theorem house_alt (ε φ θ u v w : R) (hN : sin φ * v = cos φ * w) :
    side ε (zenith φ θ) (sin θ * u + cos θ * v) (cos ε * (cos θ * u - sin θ * v) - sin ε * w) =
      u * (cos φ * cos ε + sin φ * sin ε * sin θ) := by
  have := sin_sq_add_cos_sq θ; simp only [side, zenith]; grind

/-- Azimuth side (east of the meridian). -/
theorem house_az (ε θ u v w : R) :
    side ε (east θ) (sin θ * u + cos θ * v) (cos ε * (cos θ * u - sin θ * v) - sin ε * w) =
      cos ε * v + sin θ * sin ε * w := by
  have := sin_sq_add_cos_sq θ; simp only [side, east]; grind

/-- Regiomontanus anchor: the equator point at angle `a` from the east point toward the upper
meridian; cusps 11, 12, 2, 3 are a = 60°, 30°, −30°, −60°. -/
def regioAnchor (θ a : R) : V3 R :=
  ⟨cos a * (-sin θ) + sin a * cos θ, cos a * cos θ + sin a * sin θ, 0⟩

/-- Campanus anchor: the prime-vertical point at altitude `a` in the east. -/
def campanusAnchor (φ θ a : R) : V3 R :=
  ⟨cos a * (-sin θ) + sin a * (cos φ * cos θ), cos a * cos θ + sin a * (cos φ * sin θ),
    sin a * sin φ⟩

theorem regio_pole (φ θ a : R) :
    housePole θ (cos φ * sin a) (cos φ * cos a) (sin φ * cos a) =
      cross (regioAnchor θ a) (north φ θ) := by
  have := sin_sq_add_cos_sq θ
  simp only [housePole, cross, north, regioAnchor, V3.mk.injEq]; exact ⟨by grind, by grind, by grind⟩

theorem campanus_pole (φ θ a : R) :
    housePole θ (sin a) (cos a * cos φ) (cos a * sin φ) =
      cross (campanusAnchor φ θ a) (north φ θ) := by
  have := sin_sq_add_cos_sq θ; have := sin_sq_add_cos_sq φ
  simp only [housePole, cross, north, campanusAnchor, V3.mk.injEq]; exact ⟨by grind, by grind, by grind⟩

/-- Regiomontanus cusp, main's `Asc1(θ + π/2 − a, atan(tan φ cos a))`. -/
def regio (ε φ θ a : R) : R := houseCusp ε θ (sin a) (cos a) (tan φ * cos a)

def campanus (ε φ θ a : R) : R := houseCusp ε θ (sin a) (cos a * cos φ) (cos a * sin φ)

theorem regio_eq {φ : R} (hφ : 0 < cos φ) (ε θ a : R) :
    regio ε φ θ a = houseCusp ε θ (cos φ * sin a) (cos φ * cos a) (sin φ * cos a) := by
  have : cos φ ≠ 0 := by grind
  unfold regio houseCusp; rw [← lon_smul hφ]; unfold tan; congr 1 <;> grind

/-- On the circle through the north point and the anchor, on the anchor's side of the horizon. -/
def IsHouseCusp (ε φ θ : R) (anchor : V3 R) (μ : R) : Prop :=
  dot (cross anchor (north φ θ)) (ecl ε μ) = 0 ∧
    0 < dot (zenith φ θ) anchor * dot (zenith φ θ) (ecl ε μ)

theorem house_spec_of {ε φ θ u v w : R} (anchor : V3 R)
    (hp : housePole θ u v w = cross anchor (north φ θ)) (hN : sin φ * v = cos φ * w)
    (hu : 0 < u * dot (zenith φ θ) anchor) (hk : 0 < cos φ * cos ε + sin φ * sin ε * sin θ) :
    IsHouseCusp ε φ θ anchor (houseCusp ε θ u v w) := by
  have ha := house_alt ε φ θ u v w hN
  have hu0 : u ≠ 0 := fun e => by rw [e] at hu; grind
  have hnd : cos ε * (cos θ * u - sin θ * v) - sin ε * w ≠ 0 ∨ sin θ * u + cos θ * v ≠ 0 :=
    Classical.byContradiction fun h => by
      have h0 : u * (cos φ * cos ε + sin φ * sin ε * sin θ) = 0 := by
        rw [← ha]; simp only [side]; grind
      have : u = u * (cos φ * cos ε + sin φ * sin ε * sin θ) / (cos φ * cos ε + sin φ * sin ε * sin θ) := by
        grind
      rw [h0] at this; grind
  refine ⟨hp ▸ on_plane hnd (by simp only [side, housePole]; grind), ?_⟩
  have e := dot_ecl_lon ε (zenith φ θ) hnd; rw [ha] at e
  unfold houseCusp
  apply pos_of_mul_pos (norm_pos hnd)
  have := mul_pos' hu hk; have := congrArg (dot (zenith φ θ) anchor * ·) e; grind

/-- Outside the polar circles every Regiomontanus cusp (sin a ≠ 0) is on its circle on the
anchor's side of the horizon; with `house_az` (side `cos a · k`) it is in its quadrant. -/
theorem regio_spec {ε φ : R} (hε0 : 0 ≤ ε) (hφ : abs φ < pi / 2 - ε) (θ a : R) (ha : sin a ≠ 0) :
    IsHouseCusp ε φ θ (regioAnchor θ a) (regio ε φ θ a) := by
  have hc := (nonpolar hε0 hφ).1
  have hk := (nonpolar_k hε0 hφ θ).2
  rw [regio_eq hc]
  apply house_spec_of _ (regio_pole φ θ a) (by grind)
  · have := sin_sq_add_cos_sq θ
    have e : dot (zenith φ θ) (regioAnchor θ a) = cos φ * sin a := by
      simp only [dot, zenith, regioAnchor]; grind
    rw [e]; have := mul_pos' (mul_pos' hc hc) (sq_pos ha); grind
  · exact hk

theorem campanus_spec {ε φ : R} (hε0 : 0 ≤ ε) (hφ : abs φ < pi / 2 - ε) (θ a : R) (ha : sin a ≠ 0) :
    IsHouseCusp ε φ θ (campanusAnchor φ θ a) (campanus ε φ θ a) := by
  have hc := (nonpolar hε0 hφ).1
  have hk := (nonpolar_k hε0 hφ θ).2
  apply house_spec_of _ (campanus_pole φ θ a) (by grind)
  · have := sin_sq_add_cos_sq θ; have := sin_sq_add_cos_sq φ
    have e : dot (zenith φ θ) (campanusAnchor φ θ a) = sin a := by
      simp only [dot, zenith, campanusAnchor]; grind
    rw [e]; exact sq_pos ha
  · exact hk

/-! ## Koch -/

/-- Diurnal semi-arc of the MC degree: `π/2 + asin(tan φ tan δ)`, tan δ = tan ε sin θ
(`ecl_decl`, `mc_ra`). -/
def semiArcMC (ε φ θ : R) : R := pi / 2 + arcsin (tan φ * tan ε * sin θ)

/-- Koch cusp `j` (j = −2, −1, 1, 2 for cusps 11, 12, 2, 3): the ascendant when the MC degree
stood `j` thirds of its diurnal semi-arc from culmination. -/
def koch (ε φ θ j : R) : R := asc ε φ (θ + j * semiArcMC ε φ θ / 3)

/-- Runtime form: one asin, then angle addition; Swiss/main `Asc1(θ + π/2 + j(π/6 + D), φ)`. -/
theorem koch_runtime (ε φ θ j : R) :
    koch ε φ θ j = lon (sin (θ + pi / 2 + j * (pi / 6 + arcsin (tan φ * tan ε * sin θ) / 3)))
      (cos ε * cos (θ + pi / 2 + j * (pi / 6 + arcsin (tan φ * tan ε * sin θ) / 3)) -
        tan φ * sin ε) := by
  rw [← asc1_eq, koch, semiArcMC]; congr 1; grind

/-! ## Placidus -/

/-- Outside the polar circles `|q| < 1` for `q = tan φ tan ε`. -/
theorem nonpolar_q {ε φ : R} (hε0 : 0 ≤ ε) (hφ : abs φ < pi / 2 - ε) : abs (tan φ * tan ε) < 1 := by
  obtain ⟨hcφ, hcε, -, h1, h2⟩ := nonpolar hε0 hφ
  have hC := mul_pos' hcφ hcε
  have e : tan φ * tan ε = sin φ * sin ε / (cos φ * cos ε) := by unfold tan; grind
  have a := div_lt_div h2 hC; have b := div_lt_div h1 hC
  rw [e]; unfold abs; split <;> grind

/-- The fixed-point map for a cusp's right ascension α: `c + (m/3) asin(q sin α)`, where
`asin(q sin α)` is the ascensional difference of the ecliptic point with right ascension α. -/
def placidusMap (q c m α : R) : R := c + m / 3 * arcsin (q * sin α)

/-- The cusps trisect the semi-arcs SA = π/2 + AD and NSA = π − SA: cusp 11 at hour angle −SA/3
(c = θ + π/6, m = 1), 12 at −2SA/3 (θ + π/3, 2), 2 at 2·NSA/3 before the lower meridian
(θ + 2π/3, 2), 3 at NSA/3 before it (θ + 5π/6, 1). -/
theorem placidus_trisection (θ AD : R) :
    θ + pi / 6 + 1 / 3 * AD = θ + (pi / 2 + AD) / 3 ∧
    θ + pi / 3 + 2 / 3 * AD = θ + 2 * (pi / 2 + AD) / 3 ∧
    θ + 2 * pi / 3 + 2 / 3 * AD = θ + pi - 2 * (pi - (pi / 2 + AD)) / 3 ∧
    θ + 5 * pi / 6 + 1 / 3 * AD = θ + pi - (pi - (pi / 2 + AD)) / 3 := by
  exact ⟨by grind, by grind, by grind, by grind⟩

theorem placidus_deriv {q : R} (hq : abs q < 1) (c m α : R) :
    HasDeriv (placidusMap q c m) (m / 3 * (q * cos α / sqrt (1 - q * sin α * (q * sin α)))) α := by
  have := abs_mul_sin q α; have := le_abs (q * sin α)
  have d := deriv_add (deriv_const c α) (deriv_mul (deriv_const (m / 3) α)
    (deriv_comp (f := fun t => q * sin t) (deriv_arcsin (q * sin α) (by grind) (by grind))
      (deriv_mul (deriv_const q α) (deriv_sin α))))
  have e : 0 + (0 * arcsin (q * sin α) + m / 3 * (1 / sqrt (1 - q * sin α * (q * sin α)) *
      (0 * sin α + q * cos α))) = m / 3 * (q * cos α / sqrt (1 - q * sin α * (q * sin α))) := by
    grind
  rw [e] at d; exact d

/-- `|d/dα asin(q sin α)| ≤ |q|`. -/
theorem placidus_deriv_le {q : R} (hq : abs q < 1) (α : R) :
    -abs q ≤ q * cos α / sqrt (1 - q * sin α * (q * sin α)) ∧
      q * cos α / sqrt (1 - q * sin α * (q * sin α)) ≤ abs q := by
  have := abs_mul_sin q α; have := le_abs (q * sin α)
  have h0 : 0 < 1 - q * sin α * (q * sin α) := by
    have := abs_mul_self (q * sin α); have := abs_nonneg (q * sin α)
    have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left (show abs (q * sin α) ≤ 1 by grind)
      this
    grind
  have hr := sqrt_pos h0; have r2 := sqrt_mul_self _ (Std.le_of_lt h0)
  apply abs_le_of_sq_le (abs_nonneg q)
  rw [abs_mul_self]
  apply Classical.byContradiction; intro hn
  generalize hd : q * cos α / sqrt (1 - q * sin α * (q * sin α)) = d at hn
  have hdr : d * sqrt (1 - q * sin α * (q * sin α)) = q * cos α := by rw [← hd]; grind
  have := Lean.Grind.OrderedRing.mul_lt_mul_of_pos_right (show q * q < d * d by grind)
    (mul_pos' hr hr)
  have hq2 : q * q < 1 := by
    have := abs_mul_self q; have := abs_nonneg q
    have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left (Std.le_of_lt hq) this; grind
  have := mul_nonneg' (sq_nonneg' (q * sin α)) (show 0 ≤ 1 - q * q by grind)
  have := pyth_mul α (q * q)
  have := congrArg (fun x => x * x) hdr
  have := congrArg (q * q * ·) r2
  grind

/-- A derivative bounded by `K` makes `f` `K`-Lipschitz. -/
theorem lipschitz {f f' : R → R} {K : R} (hd : ∀ t, HasDeriv f (f' t) t)
    (hb : ∀ t, -K ≤ f' t ∧ f' t ≤ K) (x y : R) : abs (f x - f y) ≤ K * abs (x - y) := by
  rcases Std.le_total (a := x) (b := y) with h | h
  · have a := slope_le (fun t _ _ => hd t) (fun t _ _ => (hb t).2) h
    have b := slope_ge (fun t _ _ => hd t) (fun t _ _ => (hb t).1) h
    have : abs (x - y) = y - x := by unfold abs; split <;> grind
    rw [this]; apply abs_le.mpr; grind
  · have a := slope_le (fun t _ _ => hd t) (fun t _ _ => (hb t).2) h
    have b := slope_ge (fun t _ _ => hd t) (fun t _ _ => (hb t).1) h
    have : abs (x - y) = x - y := by unfold abs; split <;> grind
    rw [this]; apply abs_le.mpr; grind

/-- Contraction: the map is Lipschitz with constant `m|q|/3` (≤ 2|q|/3 < 1 for m ≤ 2). -/
theorem placidus_lipschitz {q : R} (hq : abs q < 1) (c : R) {m : R} (hm : 0 ≤ m) (x y : R) :
    abs (placidusMap q c m x - placidusMap q c m y) ≤ m / 3 * abs q * abs (x - y) := by
  have : m = 3 * (m / 3) := by grind
  refine lipschitz (placidus_deriv hq c m) (fun t => ?_) x y
  have b := placidus_deriv_le hq t
  have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left b.1 (show 0 ≤ m / 3 by grind)
  have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left b.2 (show 0 ≤ m / 3 by grind)
  grind

/-- The cusp's right ascension exists and is unique, for `0 ≤ m ≤ 2`. -/
theorem placidus_exists_unique {q : R} (hq : abs q < 1) (c : R) {m : R} (hm : 0 ≤ m) (hm2 : m ≤ 2) :
    (∃ α, placidusMap q c m α = α) ∧
      ∀ α β, placidusMap q c m α = α → placidusMap q c m β = β → α = β := by
  have : m = 3 * (m / 3) := by grind
  have hm3 : 0 ≤ m / 3 := by grind
  constructor
  · -- intermediate values of α − g α on [c − (m/3)(π/2), c + (m/3)(π/2)]
    have hp := mul_nonneg' hm3 (Std.le_of_lt (show 0 < pi / 2 by
      have := pi_pos (R := R); have : (pi : R) = 2 * (pi / 2) := by grind
      grind))
    have ends : ∀ α, -(m / 3 * (pi / 2)) ≤ m / 3 * arcsin (q * sin α) ∧
        m / 3 * arcsin (q * sin α) ≤ m / 3 * (pi / 2) := fun α => by
      have r := arcsin_range (q * sin α)
      have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left r.1 hm3
      have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left r.2 hm3
      grind
    have ha := ends (c - m / 3 * (pi / 2)); have hb := ends (c + m / 3 * (pi / 2))
    obtain ⟨α, -, -, h⟩ := ivt (f := fun t => t + -placidusMap q c m t) (y := 0)
      (a := c - m / 3 * (pi / 2)) (b := c + m / 3 * (pi / 2)) (by grind)
      (fun t _ _ => deriv_add (deriv_id t) (deriv_neg (placidus_deriv hq c m t)))
      (by unfold placidusMap; grind) (by unfold placidusMap; grind)
    exact ⟨α, by grind⟩
  · intro α β hα hβ
    have h := placidus_lipschitz hq c hm α β
    rw [hα, hβ] at h
    have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left (Std.le_of_lt hq) hm3
    have := abs_nonneg (α - β)
    have : abs (α - β) = 0 := Classical.byContradiction fun hn => by
      have := mul_pos' (show 0 < abs (α - β) by grind) (show 0 < 1 - m / 3 * abs q by grind)
      grind
    have := abs_le.mp (show abs (α - β) ≤ 0 by grind); grind

/-- The bracketed runtime form: for |u| ≤ π/6, `sin 3u = q sin(c + m u)` holds exactly when
`c + m u` is a fixed point. -/
theorem placidus_u_iff {q : R} (hq : abs q ≤ 1) (c : R) {m : R} (hm : m ≠ 0) {u : R}
    (hu : abs u ≤ pi / 6) :
    sin (3 * u) = q * sin (c + m * u) ↔ placidusMap q c m (c + m * u) = c + m * u := by
  have := abs_le.mp hu; have : (pi : R) / 2 = 3 * (pi / 6) := by grind
  have := abs_mul_sin q (c + m * u); have := le_abs (q * sin (c + m * u))
  unfold placidusMap
  constructor
  · intro h; rw [← h, arcsin_sin (by grind) (by grind)]; grind
  · intro h
    have e : arcsin (q * sin (c + m * u)) = 3 * u := by
      have : m * (arcsin (q * sin (c + m * u)) - 3 * u) = 0 := by grind
      have : arcsin (q * sin (c + m * u)) - 3 * u =
          m * (arcsin (q * sin (c + m * u)) - 3 * u) / m := by grind
      grind
    rw [← e, sin_arcsin _ (by grind) (by grind)]

/-- The residual `sin 3u − q sin(c + m u)` changes sign across `[−π/6, π/6]`. -/
theorem placidus_bracket {q : R} (hq : abs q < 1) (c m : R) :
    sin (3 * (-(pi / 6))) - q * sin (c + m * (-(pi / 6))) < 0 ∧
      0 < sin (3 * (pi / 6)) - q * sin (c + m * (pi / 6)) := by
  have := abs_mul_sin q (c + m * (-(pi / 6))); have := le_abs (q * sin (c + m * (-(pi / 6))))
  have := abs_mul_sin q (c + m * (pi / 6)); have := le_abs (q * sin (c + m * (pi / 6)))
  rw [show 3 * (-(pi / 6)) = -(pi / 2 : R) by grind, sin_neg, show 3 * (pi / 6) = (pi / 2 : R) by grind,
    sin_pi_div_two]
  grind

/-- Half-angle parametrisation `u = 2 atan t`: rational sine and cosine, so a Newton step in `t`
needs no transcendental call. -/
theorem sin_two_arctan (t : R) : sin (2 * arctan t) = 2 * t / (1 + t * t) := by
  have e := arctan_tan t; have p := sin_sq_add_cos_sq (arctan t); have := sq_nonneg' t
  rw [e] at p
  rw [show 2 * arctan t = arctan t + arctan t by grind, sin_add, e]
  grind

theorem cos_two_arctan (t : R) : cos (2 * arctan t) = (1 - t * t) / (1 + t * t) := by
  have e := arctan_tan t; have p := sin_sq_add_cos_sq (arctan t); have := sq_nonneg' t
  rw [e] at p
  rw [show 2 * arctan t = arctan t + arctan t by grind, cos_add, e]
  grind

/-- The bracket in `t`: `u = ±π/6` at `t = ±tan(π/12)`. -/
theorem bracket_t : 2 * arctan (tan (pi / 12 : R)) = pi / 6 := by
  have := pi_pos (R := R); have : (pi : R) = 12 * (pi / 12) := by grind
  have : (pi : R) = 2 * (pi / 2) := by grind
  rw [arctan_of_tan (by grind) (by grind)]; grind

/-- The cusp longitude from its right ascension α: the ecliptic point of right ascension α is
`mc ε α` (`mc_ra`). -/
def placidusLon (ε α : R) : R := mc ε α

/-! ## Equal, Whole Sign, Porphyry (degrees) -/

open Spec.Numerics

/-- Equal houses: cusp `i` (0-based) at `ASC + 30 i`. -/
def equal (a : R) (i : Nat) : R := normDeg (a + 30 * i)

/-- Whole Sign: cusp `i` at the start of the ascendant's sign, plus `30 i`. -/
def wholeSign (a : R) (i : Nat) : R := normDeg (30 * (floor (normDeg a / 30) : R) + 30 * i)

/-- The first whole-sign cusp is the start of the ascendant's sign. -/
theorem wholeSign_first (a : R) : wholeSign a 0 ≤ normDeg a ∧ normDeg a < wholeSign a 0 + 30 := by
  have := normDeg_nonneg a; have := normDeg_lt a
  have f1 := floor_le (normDeg a / 30); have f2 := lt_floor_add_one (normDeg a / 30)
  have : normDeg a = 30 * (normDeg a / 30) := by grind
  have : (0 : R) ≤ (floor (normDeg a / 30) : R) := by
    have h : (0 : Int) ≤ floor (normDeg a / 30) := Classical.byContradiction fun h => by
      have := intCast_lt (R := R) (show floor (normDeg a / 30) < 0 by omega); grind
    have := intCast_le (R := R) h; grind
  have e : wholeSign a 0 = 30 * (floor (normDeg a / 30) : R) :=
    normDeg_unique _ _ 0 (by grind) (by grind) (by grind)
  rw [e]; grind

/-- Main's signed separation in `(−180, 180]`. -/
def sep (a b : R) : R :=
  let d := normDeg b - normDeg a
  if 180 < d then d - 360 else if d ≤ -180 then d + 360 else d

/-- Porphyry: each quadrant trisected in ecliptic longitude. Cusps 2, 3 from ASC toward IC;
11, 12 from MC toward ASC; the others opposite. -/
def porphyry (a m : R) : Fin 4 → R
  | 0 => normDeg (a + sep a (m + 180) / 3)
  | 1 => normDeg (a + 2 * sep a (m + 180) / 3)
  | 2 => normDeg (m + sep m a / 3)
  | 3 => normDeg (m + 2 * sep m a / 3)

end

end Spec.Houses
