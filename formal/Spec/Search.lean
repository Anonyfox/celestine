import Mathlib
import Spec.Numerics

/-!
# Event search (rung 11, the ephemeris-independent layer)

Every event of the later API (sign ingresses, aspect times, phases, seasons, stations) is a time
at which a continuous function of time given by the caller does something: an unwrapped
longitude `f` reaches a target `α + 360k`, a longitude difference reaches an aspect angle, a
speed changes sign. This file states what the runtime (`ocaml/lib/search.ml`) relies on. Each
kernel takes the function as a closure; the assumptions it is told (a bound on `|f''|`, a
separation of zeros) are its whole contract.

1. **Second-order Taylor bounds** with an inexact rate: `|f'' | ≤ M` on `[a, b]` and a rate `r`
   with `|f'(a) − r| ≤ er` enclose `f(a + h)` between two parabolas (`taylor_upper`,
   `taylor_lower`, `prediction`, `rate_lower`).
2. **Safe step.** `reach g s M` is the first time `h > 0` at which `s·h + M/2·h²` reaches `g`
   (`reach_eq`, runtime form `reach_stable`). Below it the parabola stays below `g`
   (`below_reach`), so no target at distance `g_up` above or `g_dn` below `f(a)` can be hit
   before `a + min(reach g_up (r+er) M, reach g_dn (−(r−er)) M)` (`safe_up`, `safe_down`,
   `safe_step`). This is the skip lemma in its forward form: one sample (value and rate) per
   step, no assumption on the number of extrema.
3. **Certified crossing without refinement.** When the lower parabola also reaches the target
   (`r − er > 0`, `2Mg ≤ (r − er)²`), the crossing is unique and lies in
   `[a + reach, a + enter]`; after it the function stays past the target until `a + leave`
   (`certify`, `enter_stable`, `lower_reach`). The width is `≈ M g²/r³ + 2 er g/r²`, so it
   shrinks quadratically with the gap: the runtime reports the midpoint once the width is
   below the tolerance (`window_mid`), with no further evaluation.
4. **Lifting** a computed longitude in `[0, 360)` to the unwrapped track: exact whenever the
   prediction error is below 180° (`lift`), which the runtime enforces by a step cap.
5. **The chord enclosure** (`chord_lower`, `crossing_at`, `first_lift`, `skip_interval`), lifted
   from the previous attempt (`attic/formal/Celestine.lean`): the value-only form of the skip
   lemma for a surrogate `f` within `E` of the longitude, for callers without a rate.
6. **Brackets.** A sign change has a root (`bracket_root`). If zeros are at least `Δ` apart
   (`Separated`), an interval shorter than `Δ` holds at most one (`one_zero`); then equal end
   signs exclude any crossing (`same_sign`) and opposite end signs give exactly one sign change
   with known direction (`sign_change`). Applied to a speed this gives stations and their kind
   (`station_kind`: speed − → + is a minimum of the longitude, a direct station).
7. **Refinement bound.** A safeguarded bracket method that, in every group of `H + 1`
   evaluations, bisects last unless its `H` free trials already halved the bracket halves the
   width every group (`group_halving`), so `(H + 1) k` evaluations reach width `δ` once
   `w₀ ≤ δ·2^k` (`halvings_enough`), whatever the free trials (Newton, Hermite) do.
8. **Timing error.** A residual `|f(t) − u| ≤ ε` with `f' ≥ m > 0` on the bracket puts `t`
   within `ε/m` of the crossing (`time_from_residual`, `timing_error`).

Over ℝ. The runtime treats the closure as the exact function; its binary64 rounding (and the
error of an approximate rate, covered by `er`) is the caller's model error, measured by the tests.
-/

namespace Spec.Search

open Real Set

/-! ## 1. Taylor bounds -/

private theorem mono_of_deriv {g g' : ℝ → ℝ} {a b : ℝ}
    (hd : ∀ x ∈ Icc a b, HasDerivAt g (g' x) x) (hn : ∀ x ∈ Icc a b, 0 ≤ g' x) :
    MonotoneOn g (Icc a b) := by
  apply monotoneOn_of_deriv_nonneg (convex_Icc a b)
  · exact fun x hx => (hd x hx).continuousAt.continuousWithinAt
  · exact fun x hx => (hd x (interior_subset hx)).differentiableAt.differentiableWithinAt
  · intro x hx
    rw [(hd x (interior_subset hx)).deriv]
    exact hn x (interior_subset hx)

/-- `f` is twice differentiable on `[a, b]` with derivatives `f'`, `f''` and `|f''| ≤ M`. -/
structure Curved (f f' f'' : ℝ → ℝ) (a b M : ℝ) : Prop where
  d1 : ∀ x ∈ Icc a b, HasDerivAt f (f' x) x
  d2 : ∀ x ∈ Icc a b, HasDerivAt f' (f'' x) x
  bound : ∀ x ∈ Icc a b, |f'' x| ≤ M

variable {f f' f'' : ℝ → ℝ} {a b M : ℝ}

theorem Curved.neg (h : Curved f f' f'' a b M) :
    Curved (fun x => -f x) (fun x => -f' x) (fun x => -f'' x) a b M :=
  ⟨fun x hx => (h.d1 x hx).neg, fun x hx => (h.d2 x hx).neg,
    fun x hx => by rw [abs_neg]; exact h.bound x hx⟩

theorem rate_upper (h : Curved f f' f'' a b M) : ∀ x ∈ Icc a b, f' x ≤ f' a + M * (x - a) := by
  have hm : MonotoneOn (fun x => M * (x - a) - f' x) (Icc a b) := by
    apply mono_of_deriv (g' := fun x => M - f'' x)
    · intro x hx
      have := (((hasDerivAt_id' x).sub_const a).const_mul M).sub (h.d2 x hx)
      simpa using this
    · intro x hx
      linarith [(abs_le.mp (h.bound x hx)).2]
  intro x hx
  have := hm ⟨le_refl a, hx.1.trans hx.2⟩ hx hx.1
  simp only [sub_self, mul_zero, zero_sub] at this
  linarith

theorem rate_lower (h : Curved f f' f'' a b M) : ∀ x ∈ Icc a b, f' a - M * (x - a) ≤ f' x := by
  intro x hx
  have := rate_upper h.neg x hx
  linarith

/-- The upper parabola: `f(x) ≤ f(a) + (r + er)(x − a) + M/2 (x − a)²`. -/
theorem taylor_upper (h : Curved f f' f'' a b M) {r er : ℝ} (hr : |f' a - r| ≤ er) :
    ∀ x ∈ Icc a b, f x ≤ f a + (r + er) * (x - a) + M / 2 * (x - a) ^ 2 := by
  have hm : MonotoneOn (fun x => (r + er) * (x - a) + M / 2 * (x - a) ^ 2 - f x) (Icc a b) := by
    apply mono_of_deriv (g' := fun x => (r + er) + M * (x - a) - f' x)
    · intro x hx
      have h1 := (hasDerivAt_id' x).sub_const a
      have := ((h1.const_mul (r + er)).add ((h1.pow 2).const_mul (M / 2))).sub (h.d1 x hx)
      convert this using 1
      simp only [Nat.cast_ofNat, mul_one]
      ring
    · intro x hx
      have := rate_upper h x hx
      have := (abs_le.mp hr).2
      linarith
  intro x hx
  have := hm ⟨le_refl a, hx.1.trans hx.2⟩ hx hx.1
  simp only [sub_self, mul_zero, ne_eq, OfNat.ofNat_ne_zero, not_false_eq_true, zero_pow,
    add_zero, zero_sub] at this
  linarith

/-- The lower parabola: `f(a) + (r − er)(x − a) − M/2 (x − a)² ≤ f(x)`. -/
theorem taylor_lower (h : Curved f f' f'' a b M) {r er : ℝ} (hr : |f' a - r| ≤ er) :
    ∀ x ∈ Icc a b, f a + (r - er) * (x - a) - M / 2 * (x - a) ^ 2 ≤ f x := by
  intro x hx
  have hr' : |-f' a - -r| ≤ er := by rw [show -f' a - -r = -(f' a - r) by ring, abs_neg]; exact hr
  have := taylor_upper h.neg hr' x hx
  linarith

/-- The linear prediction `f(a) + r (x − a)` is off by at most `er (x − a) + M/2 (x − a)²`. -/
theorem prediction (h : Curved f f' f'' a b M) {r er : ℝ} (hr : |f' a - r| ≤ er) :
    ∀ x ∈ Icc a b, |f x - (f a + r * (x - a))| ≤ er * (x - a) + M / 2 * (x - a) ^ 2 := by
  intro x hx
  have u := taylor_upper h hr x hx
  have l := taylor_lower h hr x hx
  rw [abs_le]
  constructor <;> linarith

/-! ## 2. Safe steps -/

/-- First `h > 0` with `s·h + M/2·h² = g` (`g > 0`, `M > 0`). -/
noncomputable def reach (g s M : ℝ) : ℝ := (-s + √(s ^ 2 + 2 * M * g)) / M

variable {g s : ℝ}

private theorem disc_sq (hg : 0 < g) (hM : 0 < M) :
    √(s ^ 2 + 2 * M * g) ^ 2 = s ^ 2 + 2 * M * g :=
  sq_sqrt (by nlinarith [sq_nonneg s, mul_pos hM hg])

private theorem disc_gt (hg : 0 < g) (hM : 0 < M) : |s| < √(s ^ 2 + 2 * M * g) := by
  rw [← sqrt_sq_eq_abs]
  exact sqrt_lt_sqrt (sq_nonneg _) (by nlinarith [mul_pos hM hg])

theorem reach_pos (hg : 0 < g) (hM : 0 < M) : 0 < reach g s M := by
  unfold reach
  apply div_pos _ hM
  linarith [le_abs_self s, disc_gt (s := s) hg hM]

theorem reach_eq (hg : 0 < g) (hM : 0 < M) : s * reach g s M + M / 2 * reach g s M ^ 2 = g := by
  have hq := disc_sq (s := s) hg hM
  have key : M * reach g s M = √(s ^ 2 + 2 * M * g) - s := by
    unfold reach; field_simp; ring
  have e : 2 * M * (s * reach g s M + M / 2 * reach g s M ^ 2) = 2 * M * g := by
    have r : 2 * M * (s * reach g s M + M / 2 * reach g s M ^ 2) =
        2 * s * (M * reach g s M) + (M * reach g s M) ^ 2 := by ring
    rw [r, key]
    linear_combination hq
  exact mul_left_cancel₀ (mul_pos two_pos hM).ne' e

/-- The runtime form without cancellation for `s ≥ 0`. -/
theorem reach_stable (hg : 0 < g) (hM : 0 < M) (hs : 0 ≤ s) :
    reach g s M = 2 * g / (s + √(s ^ 2 + 2 * M * g)) := by
  have hq := disc_sq (s := s) hg hM
  have hp : 0 < s + √(s ^ 2 + 2 * M * g) := by linarith [disc_gt (s := s) hg hM, abs_nonneg s]
  unfold reach
  rw [div_eq_div_iff hM.ne' hp.ne']
  linear_combination hq

theorem below_reach (hg : 0 < g) (hM : 0 < M) {h : ℝ} (h0 : 0 ≤ h) (hlt : h < reach g s M) :
    s * h + M / 2 * h ^ 2 < g := by
  have hR := reach_pos (s := s) hg hM
  have he := reach_eq (s := s) hg hM
  have hp : 0 < (reach g s M - h) * (g + M / 2 * reach g s M * h) := by
    apply mul_pos (by linarith)
    have := mul_nonneg (mul_nonneg (half_pos hM).le hR.le) h0
    linarith
  have hid : reach g s M * (g - (s * h + M / 2 * h ^ 2)) =
      (reach g s M - h) * (g + M / 2 * reach g s M * h) := by
    linear_combination (-h) * he
  rw [← hid] at hp
  linarith [(mul_pos_iff_of_pos_left hR).mp hp]

variable {r er : ℝ}

/-- No value `≥ f(a) + g` is reached before `a + reach g (r + er) M`. -/
theorem safe_up (h : Curved f f' f'' a b M) (hr : |f' a - r| ≤ er) (hg : 0 < g) (hM : 0 < M) :
    ∀ x ∈ Icc a b, x - a < reach g (r + er) M → f x < f a + g := by
  intro x hx hlt
  have := taylor_upper h hr x hx
  have := below_reach hg hM (sub_nonneg.mpr hx.1) hlt
  linarith

/-- No value `≤ f(a) − g` is reached before `a + reach g (−(r − er)) M`. -/
theorem safe_down (h : Curved f f' f'' a b M) (hr : |f' a - r| ≤ er) (hg : 0 < g) (hM : 0 < M) :
    ∀ x ∈ Icc a b, x - a < reach g (-(r - er)) M → f a - g < f x := by
  intro x hx hlt
  have := taylor_lower h hr x hx
  have := below_reach hg hM (sub_nonneg.mpr hx.1) hlt
  linarith

/-- The safe step: with every target `u` at least `gu` above or `gd` below `f(a)`, no target is
hit before `a + min (reach gu (r+er) M) (reach gd (−(r−er)) M)`. -/
theorem safe_step (h : Curved f f' f'' a b M) (hr : |f' a - r| ≤ er) (hM : 0 < M) {gu gd : ℝ}
    (hu : 0 < gu) (hd : 0 < gd) (u : ℝ) (far : f a + gu ≤ u ∨ u ≤ f a - gd) :
    ∀ x ∈ Icc a b, x - a < min (reach gu (r + er) M) (reach gd (-(r - er)) M) → f x ≠ u := by
  intro x hx hlt
  rcases far with far | far
  · have := safe_up h hr hu hM x hx (lt_of_lt_of_le hlt (min_le_left _ _))
    exact ne_of_lt (by linarith)
  · have := safe_down h hr hd hM x hx (lt_of_lt_of_le hlt (min_le_right _ _))
    exact ne_of_gt (by linarith)

/-! ## 3. Certified crossing -/

/-- First time the lower parabola `r h − M/2 h²` reaches `g`. -/
noncomputable def enter (g r M : ℝ) : ℝ := (r - √(r ^ 2 - 2 * M * g)) / M

/-- Last time the lower parabola is at or above `g`. -/
noncomputable def leave (g r M : ℝ) : ℝ := (r + √(r ^ 2 - 2 * M * g)) / M

section certify

set_option linter.unusedSectionVars false

variable (hg : 0 < g) (hM : 0 < M) (hr0 : 0 < r) (hd : 2 * M * g ≤ r ^ 2)
include hg hM hr0 hd

private theorem cdisc : √(r ^ 2 - 2 * M * g) ^ 2 = r ^ 2 - 2 * M * g := sq_sqrt (by linarith)

private theorem cdisc_lt : √(r ^ 2 - 2 * M * g) < r := by
  rw [show r = √(r ^ 2) from (sqrt_sq hr0.le).symm]
  rw [sqrt_sq hr0.le]
  have : r ^ 2 - 2 * M * g < r ^ 2 := by nlinarith [mul_pos hM hg]
  calc √(r ^ 2 - 2 * M * g) < √(r ^ 2) := sqrt_lt_sqrt (by linarith) this
    _ = r := sqrt_sq hr0.le

theorem enter_stable : enter g r M = 2 * g / (r + √(r ^ 2 - 2 * M * g)) := by
  have hq := cdisc hg hM hr0 hd
  have hp : 0 < r + √(r ^ 2 - 2 * M * g) := by positivity
  unfold enter
  rw [div_eq_div_iff hM.ne' hp.ne']
  linear_combination -hq

theorem enter_pos : 0 < enter g r M := by
  unfold enter
  exact div_pos (by linarith [cdisc_lt hg hM hr0 hd]) hM

theorem enter_le_leave : enter g r M ≤ leave g r M := by
  unfold enter leave
  apply div_le_div_of_nonneg_right _ hM.le
  linarith [sqrt_nonneg (r ^ 2 - 2 * M * g)]

theorem enter_le_rate : M * enter g r M ≤ r := by
  unfold enter
  rw [mul_div_cancel₀ _ hM.ne']
  linarith [sqrt_nonneg (r ^ 2 - 2 * M * g)]

theorem lower_reach : ∀ h ∈ Icc (enter g r M) (leave g r M), g ≤ r * h - M / 2 * h ^ 2 := by
  intro h hh
  have hq := cdisc hg hM hr0 hd
  have e1 : M * enter g r M = r - √(r ^ 2 - 2 * M * g) := by unfold enter; field_simp
  have e2 : M * leave g r M = r + √(r ^ 2 - 2 * M * g) := by unfold leave; field_simp
  have p1 : 0 ≤ M * h - (r - √(r ^ 2 - 2 * M * g)) := by
    rw [← e1, ← mul_sub]; exact mul_nonneg hM.le (by linarith [hh.1])
  have p2 : M * h - (r + √(r ^ 2 - 2 * M * g)) ≤ 0 := by
    rw [← e2, ← mul_sub]; exact mul_nonpos_of_nonneg_of_nonpos hM.le (by linarith [hh.2])
  have prod := mul_nonpos_of_nonneg_of_nonpos p1 p2
  have : 2 * M * (r * h - M / 2 * h ^ 2 - g) =
      -((M * h - (r - √(r ^ 2 - 2 * M * g))) * (M * h - (r + √(r ^ 2 - 2 * M * g)))) := by
    linear_combination -hq
  have : 0 ≤ 2 * M * (r * h - M / 2 * h ^ 2 - g) := by rw [this]; linarith
  have := (mul_nonneg_iff_of_pos_left (mul_pos two_pos hM)).mp this
  linarith

end certify

/-- **Certified crossing.** With `r − er > 0` and `2Mg ≤ (r − er)²`, the level `u = f(a) + g`
is crossed exactly once: at some `τ ∈ [a + reach g (r+er) M, a + enter g (r−er) M]`, with `f < u`
before `τ`, `f > u` from `τ` to `a + enter`, and `f ≥ u` up to `a + leave`. -/
theorem certify (h : Curved f f' f'' a b M) (hr : |f' a - r| ≤ er) (hg : 0 < g) (hM : 0 < M)
    (hpos : 0 < r - er) (hd : 2 * M * g ≤ (r - er) ^ 2) (hb : a + leave g (r - er) M ≤ b) :
    ∃ τ ∈ Icc (a + reach g (r + er) M) (a + enter g (r - er) M), f τ = f a + g ∧
      (∀ x ∈ Icc a (a + leave g (r - er) M), x < τ → f x < f a + g) ∧
      (∀ x ∈ Icc a (a + enter g (r - er) M), τ < x → f a + g < f x) ∧
      (∀ x ∈ Icc (a + enter g (r - er) M) (a + leave g (r - er) M), f a + g ≤ f x) := by
  set e := enter g (r - er) M
  set l := leave g (r - er) M
  have he := enter_pos hg hM hpos hd
  have hel := enter_le_leave hg hM hpos hd
  have hMe := enter_le_rate hg hM hpos hd
  have hlr := lower_reach hg hM hpos hd
  have sub : Icc a (a + e) ⊆ Icc a b := Icc_subset_Icc le_rfl (by linarith)
  have subl : Icc (a + e) (a + l) ⊆ Icc a b := Icc_subset_Icc (by linarith) hb
  -- past the level on [a + e, a + l]
  have past : ∀ x ∈ Icc (a + e) (a + l), f a + g ≤ f x := by
    intro x hx
    have t := taylor_lower h hr x (subl hx)
    have q := hlr (x - a) ⟨by linarith [hx.1], by linarith [hx.2]⟩
    linarith
  -- strictly increasing on [a, a + e]
  have mono : StrictMonoOn f (Icc a (a + e)) := by
    apply strictMonoOn_of_deriv_pos (convex_Icc a (a + e))
    · exact fun x hx => (h.d1 x (sub hx)).continuousAt.continuousWithinAt
    · intro x hx
      rw [interior_Icc] at hx
      have hx' : x ∈ Icc a (a + e) := Ioo_subset_Icc_self hx
      rw [(h.d1 x (sub hx')).deriv]
      have := rate_lower h x (sub hx')
      have := (abs_le.mp hr).1
      have : M * (x - a) < M * e := mul_lt_mul_of_pos_left (by linarith [hx.2]) hM
      linarith
  -- the crossing
  have hfa : f a < f a + g := by linarith
  have hfe : f a + g ≤ f (a + e) := past (a + e) ⟨le_rfl, by linarith⟩
  obtain ⟨τ, hτ, hfτ⟩ := intermediate_value_Icc (by linarith : a ≤ a + e)
    (fun x hx => (h.d1 x (sub hx)).continuousAt.continuousWithinAt) ⟨hfa.le, hfe⟩
  have hτb : τ ∈ Icc a b := sub hτ
  have late : a + reach g (r + er) M ≤ τ := by
    by_contra hc
    push_neg at hc
    have := safe_up h hr hg hM τ hτb (by linarith)
    linarith
  refine ⟨τ, ⟨late, hτ.2⟩, hfτ, ?_, ?_, past⟩
  · intro x hx hlt
    have hx' : x ∈ Icc a (a + e) := ⟨hx.1, by linarith [hτ.2]⟩
    rw [← hfτ]
    exact mono hx' hτ hlt
  · intro x hx hlt
    rw [← hfτ]
    exact mono hτ hx hlt

/-- The midpoint of a certified window is within half its width of the crossing. -/
theorem window_mid {lo hi τ : ℝ} (hτ : τ ∈ Icc lo hi) : |(lo + hi) / 2 - τ| ≤ (hi - lo) / 2 := by
  rw [abs_le]; constructor <;> linarith [hτ.1, hτ.2]

/-! ## 4. Lifting a reduced longitude -/

/-- A computed longitude `x ≡ y (mod 360)` lifts to the unwrapped `y` from any prediction `c`
within 180° of it: `y = c + signedDeg (x − c)`. -/
theorem lift (y c x : ℝ) (k : ℤ) (hx : x = y + 360 * k) (hy : |y - c| < 180) :
    c + Spec.Numerics.signedDeg (x - c) = y := by
  unfold Spec.Numerics.signedDeg
  have hy' := abs_lt.mp hy
  rw [Spec.Numerics.normDeg_unique (x - c + 180) (y - c + 180) k (by linarith) (by linarith)
    (by rw [hx]; ring)]
  ring

/-! ## 5. The chord enclosure (value-only skip lemma) -/

/-- If `f'' ≤ M` then `f` stays above its endpoint chord minus `M (b − a)²/8`; `u`, `v` are the
barycentric weights of the query time. -/
theorem chord_lower (f d dd : ℝ → ℝ) (a b M u v : ℝ)
    (hab : a ≤ b) (hu : 0 ≤ u) (hv : 0 ≤ v) (hs : u + v = 1) (hM : 0 ≤ M)
    (hd : ∀ x ∈ Icc a b, HasDerivAt f (d x) x)
    (hdd : ∀ x ∈ Icc a b, HasDerivAt d (dd x) x)
    (hbound : ∀ x ∈ Icc a b, dd x ≤ M) :
    u * f a + v * f b - M * (b - a) ^ 2 / 8 ≤ f (u * a + v * b) := by
  let g := fun x => f x - M * x ^ 2 / 2
  let dg := fun x => d x - M * x
  have hg (x) (hx : x ∈ Icc a b) : HasDerivAt g (dg x) x := by
    dsimp [g, dg]
    convert (hd x hx).sub ((((hasDerivAt_id x).pow 2).const_mul M).div_const 2) using 1
    simp
    ring
  have hdg (x) (hx : x ∈ Icc a b) : HasDerivAt dg (dd x - M) x := by
    dsimp [dg]
    simpa using (hdd x hx).sub ((hasDerivAt_id x).const_mul M)
  have hc : ConcaveOn ℝ (Icc a b) g :=
    concaveOn_of_hasDerivWithinAt2_nonpos (convex_Icc a b)
      (fun x hx => (hg x hx).continuousAt.continuousWithinAt)
      (fun x hx => (hg x (interior_subset hx)).hasDerivWithinAt)
      (fun x hx => (hdg x (interior_subset hx)).hasDerivWithinAt)
      (fun x hx => sub_nonpos.mpr (hbound x (interior_subset hx)))
  have hc' := hc.2 (left_mem_Icc.mpr hab) (right_mem_Icc.mpr hab) hu hv hs
  simp only [smul_eq_mul, g] at hc'
  have he : u * a ^ 2 + v * b ^ 2 - (u * a + v * b) ^ 2 = u * v * (b - a) ^ 2 := by
    rw [show u = 1 - v by linarith]; ring
  have hp : u * v ≤ 1 / 4 := by nlinarith [sq_nonneg (u - v), congrArg (fun x : ℝ => x ^ 2) hs]
  have hh := mul_le_mul_of_nonneg_right hp (mul_nonneg hM (sq_nonneg (b - a)))
  nlinarith [congrArg (fun x : ℝ => M * x) he]

/-- Every value `target` that a surrogate-tracked function (`|target − f t| ≤ E`) takes at a time
in `[a, b]` lies in the closed band `[min f(a) f(b) − margin, max f(a) f(b) + margin]`,
`margin = E + M (b − a)²/8`. -/
theorem crossing_at (f d dd : ℝ → ℝ) (a b t M E target : ℝ)
    (ht : t ∈ Icc a b) (hM : 0 ≤ M)
    (hd : ∀ x ∈ Icc a b, HasDerivAt f (d x) x)
    (hdd : ∀ x ∈ Icc a b, HasDerivAt d (dd x) x)
    (hb : ∀ x ∈ Icc a b, |dd x| ≤ M) (hit : |target - f t| ≤ E) :
    min (f a) (f b) - (E + M * (b - a) ^ 2 / 8) ≤ target ∧
    target ≤ max (f a) (f b) + (E + M * (b - a) ^ 2 / 8) := by
  have hab := ht.1.trans ht.2
  obtain ⟨u, v, hu, hv, hs, hx⟩ : t ∈ segment ℝ a b := by rwa [segment_eq_Icc hab]
  simp only [smul_eq_mul] at hx
  subst hx
  have lower := chord_lower f d dd a b M u v hab hu hv hs hM hd hdd
    (fun x hx => (abs_le.mp (hb x hx)).2)
  have upper := chord_lower (fun x => -f x) (fun x => -d x) (fun x => -dd x)
    a b M u v hab hu hv hs hM (fun x hx => (hd x hx).neg) (fun x hx => (hdd x hx).neg)
    (fun x hx => by have h := (abs_le.mp (hb x hx)).1; linarith)
  have hh := abs_le.mp hit
  constructor
  · have h₁ := mul_le_mul_of_nonneg_left (min_le_left (f a) (f b)) hu
    have h₂ := mul_le_mul_of_nonneg_left (min_le_right (f a) (f b)) hv
    nlinarith [show (u + v) * min (f a) (f b) = min (f a) (f b) by rw [hs, one_mul]]
  · have h₁ := mul_le_mul_of_nonneg_left (le_max_left (f a) (f b)) hu
    have h₂ := mul_le_mul_of_nonneg_left (le_max_right (f a) (f b)) hv
    nlinarith [show (u + v) * max (f a) (f b) = max (f a) (f b) by rw [hs, one_mul]]

/-- Only the first lift of a target at or above `lo` needs testing. -/
theorem first_lift (lo hi α : ℝ) :
    (∃ k : ℤ, lo ≤ α + 360 * k ∧ α + 360 * k ≤ hi) ↔ α + 360 * (⌈(lo - α) / 360⌉ : ℤ) ≤ hi := by
  constructor
  · rintro ⟨k, hl, hr⟩
    have hc : ⌈(lo - α) / 360⌉ ≤ k := Int.ceil_le.mpr (by linarith)
    have h : (⌈(lo - α) / 360⌉ : ℝ) ≤ k := by exact_mod_cast hc
    linarith
  · intro h
    refine ⟨_, ?_, h⟩
    have hl := Int.le_ceil ((lo - α) / 360)
    linarith

/-- **Skip lemma.** If the first lift of `α` above the band lies strictly above it, the lifted
longitude `L` (within `E` of the surrogate `f`) takes no value `α + 360k` on `[a, b]`. -/
theorem skip_interval (L f d dd : ℝ → ℝ) (a b M E α : ℝ)
    (hM : 0 ≤ M) (hd : ∀ x ∈ Icc a b, HasDerivAt f (d x) x)
    (hdd : ∀ x ∈ Icc a b, HasDerivAt d (dd x) x)
    (hb : ∀ x ∈ Icc a b, |dd x| ≤ M)
    (error : ∀ x ∈ Icc a b, |L x - f x| ≤ E)
    (skip : max (f a) (f b) + (E + M * (b - a) ^ 2 / 8) <
      α + 360 * (⌈(min (f a) (f b) - (E + M * (b - a) ^ 2 / 8) - α) / 360⌉ : ℤ)) :
    ∀ t ∈ Icc a b, ∀ k : ℤ, L t ≠ α + 360 * k := by
  intro t ht k hit
  have bounds := crossing_at f d dd a b t M E (L t) ht hM hd hdd hb (error t ht)
  rw [hit] at bounds
  exact skip.not_ge ((first_lift _ _ α).mp ⟨k, bounds⟩)

/-! ## 6. Brackets and separated zeros -/

theorem bracket_root {φ : ℝ → ℝ} (hab : a ≤ b) (hc : ContinuousOn φ (Icc a b)) (ha : φ a < 0)
    (hb : 0 < φ b) : ∃ z ∈ Ioo a b, φ z = 0 := by
  obtain ⟨z, hz, e⟩ := intermediate_value_Ioo hab hc ⟨ha, hb⟩
  exact ⟨z, hz, e⟩

/-- Zeros of `φ` at least `Δ` apart. -/
def Separated (φ : ℝ → ℝ) (Δ : ℝ) : Prop := ∀ x y, φ x = 0 → φ y = 0 → x ≠ y → Δ ≤ |x - y|

/-- An interval shorter than the separation holds at most one zero: the step rule of the
sign-change scans (`roots`, `extrema`). -/
theorem one_zero {φ : ℝ → ℝ} {Δ : ℝ} (hs : Separated φ Δ) (hab : b - a < Δ) :
    ∀ x ∈ Icc a b, ∀ y ∈ Icc a b, φ x = 0 → φ y = 0 → x = y := by
  intro x hx y hy ex ey
  by_contra hne
  have := hs x y ex ey hne
  have : |x - y| ≤ b - a :=
    abs_sub_le_iff.mpr ⟨by linarith [hx.2, hy.1], by linarith [hx.1, hy.2]⟩
  linarith

/-- With at most one zero, equal end signs exclude any sign change: `φ ≥ 0` throughout
(a touching zero is not an event). -/
theorem same_sign {φ : ℝ → ℝ} (hc : ContinuousOn φ (Icc a b))
    (one : ∀ x ∈ Icc a b, ∀ y ∈ Icc a b, φ x = 0 → φ y = 0 → x = y)
    (ha : 0 < φ a) (hb : 0 < φ b) : ∀ x ∈ Icc a b, 0 ≤ φ x := by
  intro x hx
  by_contra hneg
  push_neg at hneg
  obtain ⟨z1, hz1, e1⟩ := intermediate_value_Icc' hx.1 (hc.mono (Icc_subset_Icc le_rfl hx.2))
    ⟨hneg.le, ha.le⟩
  obtain ⟨z2, hz2, e2⟩ := intermediate_value_Icc hx.2 (hc.mono (Icc_subset_Icc hx.1 le_rfl))
    ⟨hneg.le, hb.le⟩
  have := one z1 ⟨hz1.1, hz1.2.trans hx.2⟩ z2 ⟨hx.1.trans hz2.1, hz2.2⟩ e1 e2
  have hz : z1 = x := le_antisymm hz1.2 (this ▸ hz2.1)
  rw [hz] at e1
  linarith

/-- With at most one zero, opposite end signs give exactly one sign change, from `−` to `+`. -/
theorem sign_change {φ : ℝ → ℝ} (hab : a ≤ b) (hc : ContinuousOn φ (Icc a b))
    (one : ∀ x ∈ Icc a b, ∀ y ∈ Icc a b, φ x = 0 → φ y = 0 → x = y)
    (ha : φ a < 0) (hb : 0 < φ b) :
    ∃ z ∈ Ioo a b, φ z = 0 ∧ (∀ x ∈ Ico a z, φ x < 0) ∧ (∀ x ∈ Ioc z b, 0 < φ x) := by
  obtain ⟨z, hz, ez⟩ := bracket_root hab hc ha hb
  have hzI : z ∈ Icc a b := Ioo_subset_Icc_self hz
  refine ⟨z, hz, ez, ?_, ?_⟩
  · intro x hx
    have hxI : x ∈ Icc a b := ⟨hx.1, hx.2.le.trans hz.2.le⟩
    by_contra hpos
    push_neg at hpos
    rcases hpos.eq_or_lt with e | p
    · exact absurd (one x hxI z hzI e.symm ez) hx.2.ne
    · obtain ⟨w, hw, ew⟩ := intermediate_value_Icc hx.1 (hc.mono (Icc_subset_Icc le_rfl hxI.2))
        ⟨ha.le, p.le⟩
      have := one w ⟨hw.1, hw.2.trans hxI.2⟩ z hzI ew ez
      linarith [hw.2, hx.2]
  · intro x hx
    have hxI : x ∈ Icc a b := ⟨hz.1.le.trans hx.1.le, hx.2⟩
    by_contra hneg
    push_neg at hneg
    rcases hneg.eq_or_lt with e | p
    · exact absurd (one x hxI z hzI e ez) hx.1.ne'
    · obtain ⟨w, hw, ew⟩ := intermediate_value_Icc hx.2 (hc.mono (Icc_subset_Icc hxI.1 le_rfl))
        ⟨p.le, hb.le⟩
      have := one w ⟨hxI.1.trans hw.1, hw.2⟩ z hzI ew ez
      linarith [hw.1, hx.1]

/-- **Station kind.** A speed `L'` going from `−` to `+` at `z` makes `z` a strict minimum of the
longitude `L` on the bracket (a direct station); `+` to `−` (apply to `−L`) is a retrograde one. -/
theorem station_kind {L L' : ℝ → ℝ} {z : ℝ} (hd : ∀ x ∈ Icc a b, HasDerivAt L (L' x) x)
    (hz : z ∈ Icc a b) (hneg : ∀ x ∈ Ico a z, L' x < 0) (hpos : ∀ x ∈ Ioc z b, 0 < L' x) :
    StrictAntiOn L (Icc a z) ∧ StrictMonoOn L (Icc z b) := by
  constructor
  · apply strictAntiOn_of_deriv_neg (convex_Icc a z)
    · exact fun x hx => (hd x ⟨hx.1, hx.2.trans hz.2⟩).continuousAt.continuousWithinAt
    · intro x hx
      rw [interior_Icc] at hx
      rw [(hd x ⟨hx.1.le, hx.2.le.trans hz.2⟩).deriv]
      exact hneg x ⟨hx.1.le, hx.2⟩
  · apply strictMonoOn_of_deriv_pos (convex_Icc z b)
    · exact fun x hx => (hd x ⟨hz.1.trans hx.1, hx.2⟩).continuousAt.continuousWithinAt
    · intro x hx
      rw [interior_Icc] at hx
      rw [(hd x ⟨hz.1.trans hx.1.le, hx.2.le⟩).deriv]
      exact hpos x ⟨hx.1, hx.2.le⟩

/-! ## 7. Refinement bound -/

private theorem antitone_chain (w : ℕ → ℝ) (mono : ∀ n, w (n + 1) ≤ w n) :
    ∀ n j, w (n + j) ≤ w n := by
  intro n j
  induction j with
  | zero => simp
  | succ j ih => exact (mono (n + j)).trans ih

/-- **Group rule.** Bracket widths `w n` never grow, and evaluations come in groups of `H + 1`:
`H` free trials (Newton, Hermite, a tolerance step: anything inside the bracket), then, unless the
free trials already halved the width, one bisection. Then every group halves the width. The
runtime uses `H = 3`. -/
theorem group_halving (H : ℕ) (w : ℕ → ℝ) (mono : ∀ n, w (n + 1) ≤ w n)
    (rule : ∀ k, w ((H + 1) * k + H) ≤ w ((H + 1) * k) / 2 ∨
      w ((H + 1) * k + H + 1) ≤ w ((H + 1) * k + H) / 2) :
    ∀ k, w ((H + 1) * k) ≤ w 0 / 2 ^ k := by
  intro k
  induction k with
  | zero => simp
  | succ k ih =>
    have m1 : w ((H + 1) * k + H + 1) ≤ w ((H + 1) * k + H) := mono _
    have m0 : w ((H + 1) * k + H) ≤ w ((H + 1) * k) := antitone_chain w mono _ _
    have step : w ((H + 1) * k + H + 1) ≤ w ((H + 1) * k) / 2 := by
      rcases rule k with h | h <;> linarith
    rw [show (H + 1) * (k + 1) = (H + 1) * k + H + 1 by ring, pow_succ]
    calc w ((H + 1) * k + H + 1) ≤ w ((H + 1) * k) / 2 := step
      _ ≤ w 0 / 2 ^ k / 2 := by linarith
      _ = w 0 / (2 ^ k * 2) := by ring

/-- `(H + 1) k` evaluations reach width `δ` once `w₀ ≤ δ · 2^k`: at most
`(H + 1) ⌈log₂ (w₀/δ)⌉` evaluations. -/
theorem halvings_enough (H : ℕ) (w : ℕ → ℝ) (mono : ∀ n, w (n + 1) ≤ w n)
    (rule : ∀ k, w ((H + 1) * k + H) ≤ w ((H + 1) * k) / 2 ∨
      w ((H + 1) * k + H + 1) ≤ w ((H + 1) * k + H) / 2)
    {δ : ℝ} (k : ℕ) (hk : w 0 ≤ δ * 2 ^ k) : w ((H + 1) * k) ≤ δ := by
  have := group_halving H w mono rule k
  have hp : (0 : ℝ) < 2 ^ k := by positivity
  calc w ((H + 1) * k) ≤ w 0 / 2 ^ k := this
    _ ≤ δ := by rw [div_le_iff₀ hp]; exact hk

/-! ## 8. Timing error -/

/-- For an increasing crossing with lower speed `m`, a residual difference across two times
bounds their separation (previous attempt's `timing_error`). -/
theorem timing_error (f : ℝ → ℝ) {a b m ε : ℝ} (hab : a ≤ b) (hm : 0 < m)
    (hc : ContinuousOn f (Icc a b))
    (hd : DifferentiableOn ℝ f (interior (Icc a b)))
    (hs : ∀ x ∈ interior (Icc a b), m ≤ deriv f x)
    (residual : f b - f a ≤ ε) : b - a ≤ ε / m := by
  have h := (convex_Icc a b).mul_sub_le_image_sub_of_le_deriv hc hd hs
    a (left_mem_Icc.mpr hab) b (right_mem_Icc.mpr hab) hab
  exact (le_div_iff₀ hm).mpr (by linarith)

/-- A computed time `t` with residual `|f(t) − u| ≤ ε` is within `ε/m` of the crossing `τ` when
`f' ≥ m > 0` on the bracket (for a decreasing crossing apply it to `−f`). -/
theorem time_from_residual {f f' : ℝ → ℝ} {m ε t τ u : ℝ} (hm : 0 < m)
    (hd : ∀ x ∈ Icc a b, HasDerivAt f (f' x) x) (hs : ∀ x ∈ Icc a b, m ≤ f' x)
    (ht : t ∈ Icc a b) (hτ : τ ∈ Icc a b) (root : f τ = u) (res : |f t - u| ≤ ε) :
    |t - τ| ≤ ε / m := by
  have mono : MonotoneOn (fun x => f x - m * x) (Icc a b) := by
    apply mono_of_deriv (g' := fun x => f' x - m)
    · intro x hx
      simpa using (hd x hx).sub ((hasDerivAt_id' x).const_mul m)
    · intro x hx; linarith [hs x hx]
  have hr := abs_le.mp res
  rw [le_div_iff₀ hm]
  rcases le_total t τ with h | h
  · have := mono ht hτ h
    simp only at this
    rw [abs_of_nonpos (by linarith)]
    linarith
  · have := mono hτ ht h
    simp only at this
    rw [abs_of_nonneg (by linarith)]
    linarith

end Spec.Search
