import Spec.Reals

/-!
# Two-body orbits in equinoctial elements (module 5)

Elements: a, h = e sin ϖ, k = e cos ϖ, p = tan(i/2) sin Ω, q = tan(i/2) cos Ω, λ (mean longitude).
The eccentric longitude F solves Kepler's equation `clock F = F + h cos F − k sin F = λ`, whose
derivative `radius F = 1 − h sin F − k cos F = r/a` is at least `1 − e > 0`:

* `kepler_eq`: a unique solution; `residual`: the a-posteriori certificate
  `|F − F*| ≤ |clock F − λ|/(1 − e)` for any approximation (starter, Newton or Halley result);
* `newton_step`: a Newton step from F lands within `e (F − F*)²/(2(1 − e))` of F*;
* `kepler_partials`: implicit differentiation of Kepler's equation (the slow elements' drift, and
  dF/dt = n/radius);
* `state`: the in-plane position has length a·radius, its time derivative is the runtime's
  velocity, which obeys vis-viva;
* `basis`, `basis_orthonormal`: the equinoctial frame from p, q; `elements_of_state`: p, q from the
  orbit pole and a from vis-viva, the runtime's inverse map.
-/

namespace Spec.Orbit

open Reals Classical

variable {R : Type} [Reals R]

/-- Eccentricity in equinoctial form: h² + k² = e², 0 ≤ e < 1. -/
structure Ecc (R : Type) [Reals R] where
  h : R
  k : R
  e : R
  nonneg : 0 ≤ e
  bound : e < 1
  norm : h * h + k * k = e * e

variable (o : Ecc R)

/-- Kepler's equation in equinoctial form: λ = clock F. -/
def clock (f : R) : R := f + o.h * cos f - o.k * sin f

/-- r/a at eccentric longitude F; also dλ/dF. -/
def radius (f : R) : R := 1 - o.h * sin f - o.k * cos f

theorem clock_rate (f : R) : HasDeriv (clock o) (radius o f) f := by
  have d := deriv_id (R := R) f
  have := deriv_add (deriv_add d (deriv_mul (deriv_const o.h f) (deriv_cos f)))
    (deriv_neg (deriv_mul (deriv_const o.k f) (deriv_sin f)))
  have e : 1 + (0 * cos f + o.h * -sin f) + -(0 * sin f + o.k * cos f) = radius o f := by
    unfold radius; grind
  rw [e] at this
  exact deriv_congr (fun t => by unfold clock; grind) this

theorem radius_rate (f : R) : HasDeriv (radius o) (-(o.h * cos f - o.k * sin f)) f := by
  have := deriv_add (deriv_add (deriv_const 1 f) (deriv_neg (deriv_mul (deriv_const o.h f)
    (deriv_sin f)))) (deriv_neg (deriv_mul (deriv_const o.k f) (deriv_cos f)))
  have e : 0 + -(0 * sin f + o.h * cos f) + -(0 * cos f + o.k * -sin f) =
      -(o.h * cos f - o.k * sin f) := by grind
  rw [e] at this
  exact deriv_congr (fun t => by unfold radius; grind) this

/-- `(h sin F + k cos F)² + (h cos F − k sin F)² = e²` bounds both by e. -/
theorem swing (f : R) : abs (o.h * sin f + o.k * cos f) ≤ o.e ∧
    abs (o.h * cos f - o.k * sin f) ≤ o.e := by
  have s := sin_sq_add_cos_sq f; have n := o.norm
  have hid : (o.h * sin f + o.k * cos f) * (o.h * sin f + o.k * cos f)
      + (o.h * cos f - o.k * sin f) * (o.h * cos f - o.k * sin f) = o.e * o.e := by
    rw [← n]; grind
  have a := sq_nonneg' (o.h * sin f + o.k * cos f)
  have b := sq_nonneg' (o.h * cos f - o.k * sin f)
  exact ⟨abs_le.mpr (abs_le_of_sq_le o.nonneg (by grind)),
    abs_le.mpr (abs_le_of_sq_le o.nonneg (by grind))⟩

theorem lower (f : R) : 1 - o.e ≤ radius o f := by
  have := abs_le.mp (swing o f).1; unfold radius; grind

theorem slope {a b : R} (ab : a ≤ b) : (1 - o.e) * (b - a) ≤ clock o b - clock o a :=
  slope_ge (fun x _ _ => clock_rate o x) (fun x _ _ => lower o x) ab

/-- A-posteriori certificate: any F is within `|clock F − λ|/(1 − e)` of a solution F*. -/
theorem residual (f l x : R) (hx : clock o x = l) :
    abs (f - x) ≤ abs (clock o f - l) / (1 - o.e) := by
  have pos : 0 < 1 - o.e := by have := o.bound; grind
  have le := le_abs (clock o f - l)
  rcases Std.le_total (a := f) (b := x) with h | h
  · have := div_le_div (show (1 - o.e) * (x - f) ≤ -(clock o f - l) by have := slope o h; grind) pos
    have e : (1 - o.e) * (x - f) / (1 - o.e) = x - f := by grind
    have := div_le_div le.2 pos
    rw [show abs (f - x) = x - f by unfold abs; split <;> grind]; grind
  · have := div_le_div (show (1 - o.e) * (f - x) ≤ clock o f - l by have := slope o h; grind) pos
    have e : (1 - o.e) * (f - x) / (1 - o.e) = f - x := by grind
    have := div_le_div le.1 pos
    rw [abs_of_nonneg (show 0 ≤ f - x by grind)]; grind

/-- Kepler's equation has exactly one solution. -/
theorem kepler_eq (l : R) : ∃ f, clock o f = l ∧ ∀ g, clock o g = l → g = f := by
  have t1 := abs_le.mp (swing o (l - o.e)).2
  have t2 := abs_le.mp (swing o (l + o.e)).2
  obtain ⟨x, _, _, hx⟩ := ivt (by have := o.nonneg; grind) (fun x _ _ => clock_rate o x)
    (show clock o (l - o.e) ≤ l by unfold clock; grind)
    (show l ≤ clock o (l + o.e) by unfold clock; grind)
  refine ⟨x, hx, fun g hg => ?_⟩
  have := residual o g l x hx
  rw [hg, show l - l = (0 : R) by grind, abs_of_nonneg (show (0 : R) ≤ 0 by grind),
    show (0 : R) / (1 - o.e) = 0 by grind] at this
  have := le_abs (g - x); grind

theorem radius_lipschitz (s t : R) : abs (radius o t - radius o s) ≤ o.e * abs (t - s) := by
  have bd := fun x => abs_le.mp (swing o x).2
  apply abs_le.mpr
  rcases Std.le_total (a := s) (b := t) with h | h
  · have a := slope_le (fun x _ _ => radius_rate o x) (m := o.e) (fun x _ _ => by have := bd x; grind) h
    have b := slope_ge (fun x _ _ => radius_rate o x) (m := -o.e) (fun x _ _ => by have := bd x; grind) h
    rw [abs_of_nonneg (show 0 ≤ t - s by grind)]; grind
  · have a := slope_le (fun x _ _ => radius_rate o x) (m := o.e) (fun x _ _ => by have := bd x; grind) h
    have b := slope_ge (fun x _ _ => radius_rate o x) (m := -o.e) (fun x _ _ => by have := bd x; grind) h
    rw [show abs (t - s) = s - t by unfold abs; split <;> grind]; grind

/-- Second-order Taylor bound: `|φ′(t)| ≤ m |t − a|` everywhere gives
    `|φ(b) − φ(a)| ≤ (m/2)(b − a)²`. -/
theorem taylor2 {φ φ' : R → R} {m a b : R} (hd : ∀ t, HasDeriv φ (φ' t) t)
    (hm : ∀ t, abs (φ' t) ≤ m * abs (t - a)) :
    abs (φ b - φ a) ≤ m / 2 * ((b - a) * (b - a)) := by
  have dq : ∀ c t, HasDeriv (fun s => φ s + c / 2 * ((s - a) * (s - a))) (φ' t + c * (t - a)) t :=
    fun c t => by
      have l := deriv_add (deriv_id t) (deriv_const (-a) t)
      have := deriv_add (hd t) (deriv_mul (deriv_const (c / 2) t) (deriv_mul l l))
      have e : φ' t + (0 * ((t + -a) * (t + -a)) + c / 2 * ((1 + 0) * (t + -a) + (t + -a) * (1 + 0))) =
          φ' t + c * (t - a) := by grind
      rw [e] at this; exact deriv_congr (fun s => by grind) this
  have bnd := fun t => le_abs (φ' t)
  apply abs_le.mpr
  rcases Std.le_total (a := a) (b := b) with h | h
  · have ab := fun t (h1 : a ≤ t) => abs_of_nonneg (show 0 ≤ t - a by grind)
    have u := slope_le (m := 0) (fun t _ _ => dq (-m) t)
      (fun t h1 _ => by have := hm t; have := (bnd t).1; have := (bnd t).2; rw [ab t h1] at *; grind) h
    have v := slope_ge (m := 0) (fun t _ _ => dq m t)
      (fun t h1 _ => by have := hm t; have := (bnd t).1; have := (bnd t).2; rw [ab t h1] at *; grind) h
    grind
  · have ab := fun t (h1 : t ≤ a) => show abs (t - a) = a - t by unfold abs; split <;> grind
    have u := slope_le (m := 0) (fun t _ _ => dq m t)
      (fun t _ h1 => by have := hm t; have := (bnd t).1; have := (bnd t).2; rw [ab t h1] at *; grind) h
    have v := slope_ge (m := 0) (fun t _ _ => dq (-m) t)
      (fun t _ h1 => by have := hm t; have := (bnd t).1; have := (bnd t).2; rw [ab t h1] at *; grind) h
    grind

/-- Newton's method converges quadratically: one step `F − (clock F − λ)/radius F` from any F
    lands within `e (F − F*)²/(2(1 − e))` of the solution F*. -/
theorem newton_step (f l x : R) (hx : clock o x = l) :
    abs (f - (clock o f - l) / radius o f - x) ≤ o.e / (2 * (1 - o.e)) * ((f - x) * (f - x)) := by
  have hφ : ∀ t, HasDeriv (fun s => clock o s - radius o f * s) (radius o t - radius o f) t := fun t => by
    have := deriv_add (clock_rate o t) (deriv_neg (deriv_mul (deriv_const (radius o f) t) (deriv_id t)))
    have e : radius o t + -(0 * t + radius o f * 1) = radius o t - radius o f := by grind
    rw [e] at this; exact deriv_congr (fun s => by grind) this
  have T := taylor2 (a := f) (b := x) (m := o.e) hφ (fun t => radius_lipschitz o f t)
  have r1 := lower o f; have eb := o.bound; have e0 := o.nonneg
  have rp : 0 < radius o f := by grind
  have q0 := sq_nonneg' (f - x)
  -- the step error is (φ x − φ f)/radius f
  have hD : f - (clock o f - l) / radius o f - x =
      (clock o x - radius o f * x - (clock o f - radius o f * f)) * (radius o f)⁻¹ := by
    rw [hx]; grind
  have ri := inv_pos' rp
  have ei := inv_pos' (show 0 < 1 - o.e by grind)
  rw [hD, abs_mul, abs_of_nonneg (Std.le_of_lt ri)]
  -- radius⁻¹ ≤ (1 − e)⁻¹
  have hinv : (radius o f)⁻¹ ≤ (1 - o.e)⁻¹ := by
    have := mul_nonneg' (show 0 ≤ radius o f - (1 - o.e) by grind) (mul_nonneg' (Std.le_of_lt ri) (Std.le_of_lt ei))
    have e : (1 - o.e)⁻¹ - (radius o f)⁻¹ =
        (radius o f - (1 - o.e)) * ((radius o f)⁻¹ * (1 - o.e)⁻¹) := by grind
    grind
  have k0 : 0 ≤ o.e / 2 * ((x - f) * (x - f)) :=
    mul_nonneg' (by have := div_le_div e0 (show (0 : R) < 2 by grind); grind) (sq_nonneg' _)
  have a1 := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_right T (Std.le_of_lt ri)
  have a2 := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left hinv k0
  have e : o.e / (2 * (1 - o.e)) * ((f - x) * (f - x)) = o.e / 2 * ((x - f) * (x - f)) * (1 - o.e)⁻¹ := by
    grind
  rw [e]; grind

/-- Implicit differentiation of Kepler's equation: if F(s) solves
    `F + H cos F − K sin F = L` for all s, then `F′ · radius = L′ − H′ cos F + K′ sin F`.
    At fixed λ this gives ∂F/∂h = −cos F/radius, ∂F/∂k = sin F/radius; along an orbit
    (L′ = n) it gives dF/dt = n/radius. -/
theorem kepler_partials {F H K L : R → R} {F' H' K' L' s : R} (hF : HasDeriv F F' s)
    (hH : HasDeriv H H' s) (hK : HasDeriv K K' s) (hL : HasDeriv L L' s)
    (hsol : ∀ t, F t + H t * cos (F t) - K t * sin (F t) = L t) :
    F' * (1 - H s * sin (F s) - K s * cos (F s)) = L' - H' * cos (F s) + K' * sin (F s) := by
  have := deriv_add (deriv_add hF (deriv_mul hH (deriv_comp (deriv_cos (F s)) hF)))
    (deriv_neg (deriv_mul hK (deriv_comp (deriv_sin (F s)) hF)))
  have := deriv_unique (deriv_congr (fun t => by have := hsol t; grind) this) hL
  grind

/-! ## State vectors and the equinoctial frame -/

/-- β = 1/(1 + √(1 − e²)). -/
noncomputable def beta : R := 1 / (1 + sqrt (1 - o.e * o.e))

/-- Position in the orbit plane (along f̂, ĝ) at eccentric longitude F. -/
noncomputable def pos (a f : R) : R × R :=
  (a * ((1 - o.h * o.h * beta o) * cos f + o.h * o.k * beta o * sin f - o.k),
   a * ((1 - o.k * o.k * beta o) * sin f + o.h * o.k * beta o * cos f - o.h))

/-- Velocity in the orbit plane, mean motion n. -/
noncomputable def vel (a n f : R) : R × R :=
  (n * a / radius o f * (o.h * o.k * beta o * cos f - (1 - o.h * o.h * beta o) * sin f),
   n * a / radius o f * ((1 - o.k * o.k * beta o) * cos f - o.h * o.k * beta o * sin f))

theorem beta_eq : beta o * beta o * (o.e * o.e) = 2 * beta o - 1 := by
  have e1 := o.bound; have e0 := o.nonneg
  have hs := sqrt_mul_self (1 - o.e * o.e) (by have := mul_nonneg' e0 (show 0 ≤ 1 - o.e by grind); grind)
  have := sqrt_nonneg (1 - o.e * o.e)
  unfold beta; grind

private theorem vis_viva_alg {a n r : R} (ha : a ≠ 0) (hr : r ≠ 0) :
    n * a / r * (n * a / r) * (r * (2 - r)) = n * n * (a * a * a) * (2 / (a * r) - 1 / a) := by
  grind

/-- The state of the Kepler orbit: |pos| = a·radius; along any F(t) with F′ · radius = n
    (`kepler_partials` with L′ = n) pos moves with velocity `vel`; and vis-viva holds,
    |vel|² = μ (2/r − 1/a) with μ = n² a³ and r = a·radius. -/
theorem state (a n : R) (F : R → R) (F' t : R) (hF : HasDeriv F F' t)
    (hn : F' * radius o (F t) = n) (ha : 0 < a) :
    let f := F t
    (pos o a f).1 * (pos o a f).1 + (pos o a f).2 * (pos o a f).2 = (a * radius o f) * (a * radius o f) ∧
    HasDeriv (fun s => (pos o a (F s)).1) (vel o a n f).1 t ∧
    HasDeriv (fun s => (pos o a (F s)).2) (vel o a n f).2 t ∧
    (vel o a n f).1 * (vel o a n f).1 + (vel o a n f).2 * (vel o a n f).2 =
      n * n * (a * a * a) * (2 / (a * radius o f) - 1 / a) := by
  intro f
  have b := beta_eq o; have n2 := o.norm; have sc := sin_sq_add_cos_sq f
  have rp : 0 < radius o f := by have := lower o f; have := o.bound; grind
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp only [pos, radius]; grind
  · have := deriv_comp (deriv_mul (deriv_const a (F t)) (deriv_add (deriv_add
      (deriv_mul (deriv_const (1 - o.h * o.h * beta o) (F t)) (deriv_cos (F t)))
      (deriv_mul (deriv_const (o.h * o.k * beta o) (F t)) (deriv_sin (F t))))
      (deriv_const (-o.k) (F t)))) hF
    have e : (0 * ((1 - o.h * o.h * beta o) * cos (F t) + o.h * o.k * beta o * sin (F t) + -o.k) +
        a * ((0 * cos (F t) + (1 - o.h * o.h * beta o) * -sin (F t)) +
          (0 * sin (F t) + o.h * o.k * beta o * cos (F t)) + 0)) * F' = (vel o a n f).1 := by
      simp only [vel, f]; rw [← hn]; grind
    rw [e] at this; exact deriv_congr (fun s => by simp only [pos]; grind) this
  · have := deriv_comp (deriv_mul (deriv_const a (F t)) (deriv_add (deriv_add
      (deriv_mul (deriv_const (1 - o.k * o.k * beta o) (F t)) (deriv_sin (F t)))
      (deriv_mul (deriv_const (o.h * o.k * beta o) (F t)) (deriv_cos (F t))))
      (deriv_const (-o.h) (F t)))) hF
    have e : (0 * ((1 - o.k * o.k * beta o) * sin (F t) + o.h * o.k * beta o * cos (F t) + -o.h) +
        a * ((0 * sin (F t) + (1 - o.k * o.k * beta o) * cos (F t)) +
          (0 * cos (F t) + o.h * o.k * beta o * -sin (F t)) + 0)) * F' = (vel o a n f).2 := by
      simp only [vel, f]; rw [← hn]; grind
    rw [e] at this; exact deriv_congr (fun s => by simp only [pos]; grind) this
  · -- |dpos/dF|² = a² (1 − (k cos F + h sin F)²) = a² radius (2 − radius)
    have u : (o.h * o.k * beta o * cos f - (1 - o.h * o.h * beta o) * sin f) *
          (o.h * o.k * beta o * cos f - (1 - o.h * o.h * beta o) * sin f) +
        ((1 - o.k * o.k * beta o) * cos f - o.h * o.k * beta o * sin f) *
          ((1 - o.k * o.k * beta o) * cos f - o.h * o.k * beta o * sin f) =
        radius o f * (2 - radius o f) := by unfold radius; grind
    simp only [vel]
    have e : n * a / radius o f * (n * a / radius o f) * (radius o f * (2 - radius o f)) =
        n * n * (a * a * a) * (2 / (a * radius o f) - 1 / a) := vis_viva_alg (by grind) (by grind)
    rw [← e, ← u]; grind

/-- Unit vectors f̂, ĝ of the equinoctial frame. -/
def basis (p q : R) : V3 R × V3 R :=
  let s := 1 / (1 + p * p + q * q)
  (⟨s * (1 - p * p + q * q), s * (2 * p * q), s * (-2 * p)⟩,
   ⟨s * (2 * p * q), s * (1 + p * p - q * q), s * (2 * q)⟩)

/-- The orbit pole ŵ. -/
def pole (p q : R) : V3 R :=
  let s := 1 / (1 + p * p + q * q)
  ⟨s * (2 * p), s * (-2 * q), s * (1 - p * p - q * q)⟩

theorem basis_orthonormal (p q : R) :
    V3.dot (basis p q).1 (basis p q).1 = 1 ∧ V3.dot (basis p q).2 (basis p q).2 = 1 ∧
    V3.dot (basis p q).1 (basis p q).2 = 0 ∧ V3.cross (basis p q).1 (basis p q).2 = pole p q := by
  have := sq_nonneg' p; have := sq_nonneg' q
  have : 1 + p * p + q * q ≠ 0 := by grind
  simp only [basis, pole, V3.dot, V3.cross, V3.mk.injEq]
  refine ⟨by grind, by grind, by grind, by grind, by grind, by grind⟩

/-- The runtime's inverse map: p, q from the pole ŵ = (r × v)/|r × v|, and a from vis-viva
    `v² = μ (2/r − 1/a)`. -/
theorem elements_of_state (p q a r v2 μ : R) (hμ : μ ≠ 0) (hv : v2 = μ * (2 / r - 1 / a)) :
    (pole p q).x / (1 + (pole p q).z) = p ∧ -(pole p q).y / (1 + (pole p q).z) = q ∧
      a = 1 / (2 / r - v2 / μ) := by
  have := sq_nonneg' p; have := sq_nonneg' q
  have : 1 + p * p + q * q ≠ 0 := by grind
  have : 2 / r - v2 / μ = 1 / a := by grind
  simp only [pole]; refine ⟨by grind, by grind, ?_⟩
  rw [this]; grind

end Spec.Orbit
