import Spec.Numerics

/-!
# Event search (rung 11, the ephemeris-independent layer)

Every event (ingress, aspect, phase, season, station) is a time at which a function of time given
by the caller does something: an unwrapped longitude `f` reaches a level `α + 360k`, or a speed
changes sign. This file states what the runtime (`ocaml/lib/search.ml`) relies on; the
assumptions each kernel is told (a bound on `|f''|`, a separation of zeros) are its whole
contract.

1. **Prediction.** `|f''| ≤ M` on `[a, b]` and a rate `r` with `|f'(a) − r| ≤ er` enclose
   `f(a + h)` between the parabolas `f(a) + (r ± er)h ± M/2·h²` (`prediction`).
2. **Safe step.** `reach g s M`, the first `h > 0` with `s·h + M/2·h² = g` (`reach_eq`, runtime
   form `reach_stable`): no level `g_up` above or `g_dn` below `f(a)` is hit before
   `a + reach g_up (r+er) M` resp. `a + reach g_dn (−(r−er)) M` (`safe_up`, `safe_down`,
   `safe_step`). One sample per step, no assumption on the number of extrema.
3. **Certified crossing.** With `r − er > 0` and `2Mg ≤ (r − er)²` the crossing is unique and lies
   in `[a + reach, a + enter]`; `f` stays past the level until `a + leave` (`certify`). The runtime
   reports the window's midpoint (`window_mid`) once the window is below the tolerance.
4. **Lifting** a longitude in `[0, 360)` to the unwrapped track is exact when the prediction is
   within 180° (`lift`).
5. **Brackets.** Zeros at least `Δ` apart (`Separated`): an interval shorter than `Δ` holds at most
   one (`one_zero`); equal end signs then exclude a sign change (`same_sign`), opposite ones give
   exactly one (`sign_change`), and for a speed its kind (`station_kind`).
6. **Refinement.** Groups of `H` free trials plus a bisection halve the bracket every group
   (`group_halving`, `halvings_enough`).
7. **Timing.** A residual `ε` with `f' ≥ m > 0` puts the time within `ε/m` of the crossing
   (`time_from_residual`).

The runtime treats the closure as exact; its rounding and rate error (covered by `er`) are the
caller's model error, measured by the tests.
-/

namespace Spec.Search

open Reals Classical

variable {R : Type} [Reals R]

/-! ## Helpers -/

private theorem deriv_eq {f : R → R} {d d' x : R} (h : HasDeriv f d x) (e : d = d') :
    HasDeriv f d' x := e ▸ h

private theorem deriv_parab (p q a x : R) :
    HasDeriv (fun t => p * (t - a) + q * (t - a) ^ 2) (p + 2 * q * (x - a)) x := by
  have l : HasDeriv (fun t => t - a) 1 x :=
    deriv_eq (deriv_congr (fun t => by grind) (deriv_add (deriv_id x) (deriv_const (-a) x)))
      (by grind)
  exact deriv_eq (deriv_congr (fun t => by grind)
    (deriv_add (deriv_mul (deriv_const p x) l) (deriv_mul (deriv_const q x) (deriv_mul l l))))
    (by grind)

/-- A derivative bounded by a line integrates to a parabola, from above … -/
private theorem parab_le {f f' : R → R} {a b p q : R}
    (hd : ∀ x, a ≤ x → x ≤ b → HasDeriv f (f' x) x)
    (hb : ∀ x, a ≤ x → x ≤ b → f' x ≤ p + 2 * q * (x - a)) {x : R} (h1 : a ≤ x) (h2 : x ≤ b) :
    f x - f a ≤ p * (x - a) + q * (x - a) ^ 2 := by
  have := slope_le (f := fun t => f t + -(p * (t - a) + q * (t - a) ^ 2))
    (f' := fun t => f' t + -(p + 2 * q * (t - a))) (m := 0) (a := a) (b := x)
    (fun t t1 t2 => deriv_add (hd t t1 (by grind)) (deriv_neg (deriv_parab p q a t)))
    (fun t t1 t2 => by have := hb t t1 (by grind); grind) h1
  grind

/-- … and from below. -/
private theorem parab_ge {f f' : R → R} {a b p q : R}
    (hd : ∀ x, a ≤ x → x ≤ b → HasDeriv f (f' x) x)
    (hb : ∀ x, a ≤ x → x ≤ b → p + 2 * q * (x - a) ≤ f' x) {x : R} (h1 : a ≤ x) (h2 : x ≤ b) :
    p * (x - a) + q * (x - a) ^ 2 ≤ f x - f a := by
  have := slope_ge (f := fun t => f t + -(p * (t - a) + q * (t - a) ^ 2))
    (f' := fun t => f' t + -(p + 2 * q * (t - a))) (m := 0) (a := a) (b := x)
    (fun t t1 t2 => deriv_add (hd t t1 (by grind)) (deriv_neg (deriv_parab p q a t)))
    (fun t t1 t2 => by have := hb t t1 (by grind); grind) h1
  grind

/-- A positive derivative inside `(x, y)` makes `f x < f y`. -/
private theorem rise {f f' : R → R} {x y : R} (xy : x < y)
    (hd : ∀ t, x ≤ t → t ≤ y → HasDeriv f (f' t) t) (hp : ∀ c, x < c → c < y → 0 < f' c) :
    f x < f y := by
  obtain ⟨c, h1, h2, hc⟩ := mvt xy hd
  have := mul_pos' (hp c h1 h2) (show 0 < y - x by grind); grind

private theorem lt_sqrt {x y : R} (hy : 0 ≤ y) (h : x * x < y) : x < sqrt y := by
  have := sqrt_nonneg y; have := sqrt_mul_self y hy
  apply Classical.byContradiction; intro hn
  have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_right (show sqrt y ≤ x by grind)
    (sqrt_nonneg y)
  have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left (show sqrt y ≤ x by grind)
    (show 0 ≤ x by grind)
  grind

/-- `M x < M y` from `x < y`, `M > 0`. -/
private theorem mul_lt_left {M x y : R} (hM : 0 < M) (h : x < y) : M * x < M * y := by
  have := mul_pos' hM (show 0 < y - x by grind); grind

/-! ## 1. Prediction -/

/-- `f` is twice differentiable on `[a, b]` with derivatives `f'`, `f''` and `|f''| ≤ M`. -/
structure Curved (f f' f'' : R → R) (a b M : R) : Prop where
  d1 : ∀ x, a ≤ x → x ≤ b → HasDeriv f (f' x) x
  d2 : ∀ x, a ≤ x → x ≤ b → HasDeriv f' (f'' x) x
  bound : ∀ x, a ≤ x → x ≤ b → abs (f'' x) ≤ M

variable {f f' f'' : R → R} {a b M : R}

/-- The rate drifts by at most `M (x − a)`. -/
theorem rate (h : Curved f f' f'' a b M) {x : R} (h1 : a ≤ x) (h2 : x ≤ b) :
    f' a - M * (x - a) ≤ f' x ∧ f' x ≤ f' a + M * (x - a) := by
  have u := slope_le (m := M) (fun t t1 t2 => h.d2 t t1 (by grind))
    (fun t t1 t2 => (abs_le.mp (h.bound t t1 (by grind))).2) h1
  have l := slope_ge (m := -M) (fun t t1 t2 => h.d2 t t1 (by grind))
    (fun t t1 t2 => (abs_le.mp (h.bound t t1 (by grind))).1) h1
  grind

/-- The linear prediction `f(a) + r (x − a)` is off by at most `er (x − a) + M/2 (x − a)²`:
the upper and lower parabolas. -/
theorem prediction (h : Curved f f' f'' a b M) {r er : R} (hr : abs (f' a - r) ≤ er)
    {x : R} (h1 : a ≤ x) (h2 : x ≤ b) :
    abs (f x - (f a + r * (x - a))) ≤ er * (x - a) + M / 2 * (x - a) ^ 2 := by
  have hr' := abs_le.mp hr
  have u := parab_le (p := r + er) (q := M / 2) h.d1 (fun t t1 t2 => by
    have := (rate h t1 t2).2; have : 2 * (M / 2) * (t - a) = M * (t - a) := by grind
    grind) h1 h2
  have l := parab_ge (p := r - er) (q := -(M / 2)) h.d1 (fun t t1 t2 => by
    have := (rate h t1 t2).1; have : 2 * -(M / 2) * (t - a) = -(M * (t - a)) := by grind
    grind) h1 h2
  exact abs_le.mpr ⟨by grind, by grind⟩

/-! ## 2. Safe steps -/

/-- First `h > 0` with `s·h + M/2·h² = g` (`g > 0`, `M > 0`). -/
def reach (g s M : R) : R := (sqrt (s ^ 2 + 2 * M * g) - s) / M

variable {g s : R}

private theorem disc (hg : 0 < g) (hM : 0 < M) :
    sqrt (s ^ 2 + 2 * M * g) * sqrt (s ^ 2 + 2 * M * g) = s ^ 2 + 2 * M * g ∧
      s < sqrt (s ^ 2 + 2 * M * g) ∧ 0 < s + sqrt (s ^ 2 + 2 * M * g) := by
  have := sq_nonneg' s; have := mul_pos' hM hg
  have h0 : 0 ≤ s ^ 2 + 2 * M * g := by grind
  have := lt_sqrt (x := -s) h0 (by grind)
  exact ⟨sqrt_mul_self _ h0, lt_sqrt h0 (by grind), by grind⟩

theorem reach_pos (hg : 0 < g) (hM : 0 < M) : 0 < reach g s M := by
  have := (disc (s := s) hg hM).2.1
  have := div_lt_div (show 0 < sqrt (s ^ 2 + 2 * M * g) - s by grind) hM
  unfold reach; grind

/-- `reach` solves the quadratic. -/
theorem reach_eq (hg : 0 < g) (hM : 0 < M) : s * reach g s M + M / 2 * reach g s M ^ 2 = g := by
  have hq := (disc (s := s) hg hM).1
  unfold reach
  generalize sqrt (s ^ 2 + 2 * M * g) = S at *
  have : M ≠ 0 := by grind
  grind

/-- The runtime form, free of cancellation for `s ≥ 0`. -/
theorem reach_stable (hg : 0 < g) (hM : 0 < M) :
    reach g s M = 2 * g / (s + sqrt (s ^ 2 + 2 * M * g)) := by
  obtain ⟨hq, h1, h2⟩ := disc (s := s) hg hM
  unfold reach
  generalize sqrt (s ^ 2 + 2 * M * g) = S at *
  have : s + S ≠ 0 := by grind
  have : M ≠ 0 := by grind
  grind

/-- Below `reach` the parabola stays below `g`. -/
theorem below_reach (hg : 0 < g) (hM : 0 < M) {h : R} (h0 : 0 ≤ h) (hlt : h < reach g s M) :
    s * h + M / 2 * h ^ 2 < g := by
  have hR := reach_pos (s := s) hg hM
  have he := reach_eq (s := s) hg hM
  generalize reach g s M = ρ at *
  have : M = 2 * (M / 2) := by grind
  have := mul_nonneg' (mul_nonneg' (show 0 ≤ M / 2 by grind) (Std.le_of_lt hR)) h0
  have hp := mul_pos' (show 0 < ρ - h by grind) (show 0 < g + M / 2 * ρ * h by grind)
  have hid : ρ * (g - (s * h + M / 2 * h ^ 2)) = (ρ - h) * (g + M / 2 * ρ * h) := by grind
  apply Classical.byContradiction; intro hn
  have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left
    (show g - (s * h + M / 2 * h ^ 2) ≤ 0 by grind) (Std.le_of_lt hR)
  grind

variable {r er : R}

/-- No value `≥ f(a) + g` is reached before `a + reach g (r + er) M`. -/
theorem safe_up (h : Curved f f' f'' a b M) (hr : abs (f' a - r) ≤ er) (hg : 0 < g) (hM : 0 < M)
    {x : R} (h1 : a ≤ x) (h2 : x ≤ b) (hlt : x - a < reach g (r + er) M) : f x < f a + g := by
  have := abs_le.mp (prediction h hr h1 h2)
  have := below_reach hg hM (show 0 ≤ x - a by grind) hlt
  grind

/-- No value `≤ f(a) − g` is reached before `a + reach g (−(r − er)) M`. -/
theorem safe_down (h : Curved f f' f'' a b M) (hr : abs (f' a - r) ≤ er) (hg : 0 < g)
    (hM : 0 < M) {x : R} (h1 : a ≤ x) (h2 : x ≤ b) (hlt : x - a < reach g (-(r - er)) M) :
    f a - g < f x := by
  have := abs_le.mp (prediction h hr h1 h2)
  have := below_reach hg hM (show 0 ≤ x - a by grind) hlt
  grind

/-- **Safe step.** With every level `u` at least `gu` above or `gd` below `f(a)`, none is hit
before `a + min (reach gu (r+er) M) (reach gd (−(r−er)) M)`. -/
theorem safe_step (h : Curved f f' f'' a b M) (hr : abs (f' a - r) ≤ er) (hM : 0 < M)
    {gu gd u : R} (hu : 0 < gu) (hd : 0 < gd) (far : f a + gu ≤ u ∨ u ≤ f a - gd) {x : R}
    (h1 : a ≤ x) (h2 : x ≤ b) (hup : x - a < reach gu (r + er) M)
    (hdn : x - a < reach gd (-(r - er)) M) : f x ≠ u := by
  have := safe_up h hr hu hM h1 h2 hup
  have := safe_down h hr hd hM h1 h2 hdn
  grind

/-! ## 3. Certified crossing -/

/-- First time the lower parabola `r h − M/2 h²` reaches `g`. -/
def enter (g r M : R) : R := (r - sqrt (r ^ 2 - 2 * M * g)) / M

/-- Last time the lower parabola is at or above `g`. -/
def leave (g r M : R) : R := (r + sqrt (r ^ 2 - 2 * M * g)) / M

private theorem cdisc (hd : 2 * M * g ≤ r ^ 2) :
    sqrt (r ^ 2 - 2 * M * g) * sqrt (r ^ 2 - 2 * M * g) = r ^ 2 - 2 * M * g ∧
      0 ≤ sqrt (r ^ 2 - 2 * M * g) :=
  ⟨sqrt_mul_self _ (by grind), sqrt_nonneg _⟩

/-- The runtime form of `enter`. -/
theorem enter_stable (hM : 0 < M) (hr0 : 0 < r) (hd : 2 * M * g ≤ r ^ 2) :
    enter g r M = 2 * g / (r + sqrt (r ^ 2 - 2 * M * g)) := by
  obtain ⟨hq, h0⟩ := cdisc hd
  unfold enter
  generalize sqrt (r ^ 2 - 2 * M * g) = S at *
  have : r + S ≠ 0 := by grind
  have : M ≠ 0 := by grind
  grind

/-- The window `[enter, leave]`: positive, ordered, `M·enter ≤ r`, and the lower parabola is at
or above `g` throughout. -/
private theorem window (hg : 0 < g) (hM : 0 < M) (hr0 : 0 < r) (hd : 2 * M * g ≤ r ^ 2) :
    0 < enter g r M ∧ enter g r M ≤ leave g r M ∧ M * enter g r M ≤ r ∧
      ∀ h, enter g r M ≤ h → h ≤ leave g r M → g ≤ r * h - M / 2 * h ^ 2 := by
  obtain ⟨hq, h0⟩ := cdisc hd
  have hlt : sqrt (r ^ 2 - 2 * M * g) < r := by
    have := mul_pos' hM hg
    apply Classical.byContradiction; intro hn
    have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_right (show r ≤ sqrt (r ^ 2 - 2 * M * g) by grind) (Std.le_of_lt hr0)
    have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left (show r ≤ sqrt (r ^ 2 - 2 * M * g) by grind) h0
    grind
  have e1 : M * enter g r M = r - sqrt (r ^ 2 - 2 * M * g) := by unfold enter; grind
  have e2 : M * leave g r M = r + sqrt (r ^ 2 - 2 * M * g) := by unfold leave; grind
  have pos : 0 / M < enter g r M := div_lt_div (by grind) hM
  have ord : enter g r M ≤ leave g r M := div_le_div (by grind) hM
  generalize sqrt (r ^ 2 - 2 * M * g) = S at *
  refine ⟨by grind, ord, by grind, fun h l u => ?_⟩
  have p1 := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left l (Std.le_of_lt hM)
  have p2 := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left u (Std.le_of_lt hM)
  have prod := mul_nonneg' (show 0 ≤ M * h - (r - S) by grind) (show 0 ≤ (r + S) - M * h by grind)
  have hid : 2 * M * (r * h - M / 2 * h ^ 2 - g) = (M * h - (r - S)) * ((r + S) - M * h) := by
    grind
  apply Classical.byContradiction; intro hn
  have := Lean.Grind.OrderedRing.mul_lt_mul_of_pos_left
    (show r * h - M / 2 * h ^ 2 - g < 0 by grind) (show 0 < 2 * M by grind)
  grind

/-- **Certified crossing.** With `r − er > 0` and `2Mg ≤ (r − er)²`, the level `u = f(a) + g`
is crossed exactly once: at some `τ ∈ [a + reach g (r+er) M, a + enter g (r−er) M]`, with `f < u`
before `τ`, `f > u` from `τ` to `a + enter`, and `f ≥ u` up to `a + leave`. -/
theorem certify (h : Curved f f' f'' a b M) (hr : abs (f' a - r) ≤ er) (hg : 0 < g) (hM : 0 < M)
    (hpos : 0 < r - er) (hd : 2 * M * g ≤ (r - er) ^ 2) (hb : a + leave g (r - er) M ≤ b) :
    ∃ τ, a + reach g (r + er) M ≤ τ ∧ τ ≤ a + enter g (r - er) M ∧ f τ = f a + g ∧
      (∀ x, a ≤ x → x < τ → f x < f a + g) ∧
      (∀ x, τ < x → x ≤ a + enter g (r - er) M → f a + g < f x) ∧
      (∀ x, a + enter g (r - er) M ≤ x → x ≤ a + leave g (r - er) M → f a + g ≤ f x) := by
  obtain ⟨he, hel, hMe, hlr⟩ := window hg hM hpos hd
  generalize hE : enter g (r - er) M = e at *
  generalize leave g (r - er) M = l at *
  have hr' := abs_le.mp hr
  have past : ∀ x, a + e ≤ x → x ≤ a + l → f a + g ≤ f x := fun x x1 x2 => by
    have := abs_le.mp (prediction h hr (show a ≤ x by grind) (show x ≤ b by grind))
    have := hlr (x - a) (by grind) (by grind)
    have : 0 ≤ er * (x - a) := mul_nonneg' (by grind) (by grind)
    grind
  -- f' > 0 on [a, a + e)
  have up : ∀ c, a ≤ c → c < a + e → 0 < f' c := fun c c1 c2 => by
    have := (rate h c1 (show c ≤ b by grind)).1
    have := mul_lt_left hM (show c - a < e by grind)
    grind
  have d1 : ∀ x y, a ≤ x → y ≤ a + e → ∀ t, x ≤ t → t ≤ y → HasDeriv f (f' t) t :=
    fun x y x1 y1 t t1 t2 => h.d1 t (by grind) (by grind)
  obtain ⟨τ, τ1, τ2, hτ⟩ := ivt (y := f a + g) (show a ≤ a + e by grind)
    (d1 a (a + e) (by grind) (by grind)) (by grind) (past (a + e) (by grind) (by grind))
  refine ⟨τ, ?_, τ2, hτ, fun x x1 x2 => ?_, fun x x1 x2 => ?_, past⟩
  · apply Classical.byContradiction; intro hn
    have := safe_up h hr hg hM τ1 (show τ ≤ b by grind) (by grind)
    grind
  · have := rise x2 (d1 x τ x1 τ2) (fun c c1 c2 => up c (by grind) (by grind)); grind
  · have := rise x1 (d1 τ x τ1 x2) (fun c c1 c2 => up c (by grind) (by grind)); grind

/-- The midpoint of a certified window is within half its width of the crossing. -/
theorem window_mid {lo hi τ : R} (h1 : lo ≤ τ) (h2 : τ ≤ hi) :
    abs ((lo + hi) / 2 - τ) ≤ (hi - lo) / 2 := by
  have : lo + hi = 2 * ((lo + hi) / 2) := by grind
  have : hi - lo = 2 * ((hi - lo) / 2) := by grind
  exact abs_le.mpr ⟨by grind, by grind⟩

/-! ## 4. Lifting a reduced longitude -/

/-- A computed longitude `x ≡ y (mod 360)` lifts to the unwrapped `y` from any prediction `c`
within 180° of it: `y = c + signedDeg (x − c)`. -/
theorem lift (y c x : R) (k : Int) (hx : x = y + 360 * k) (hy : abs (y - c) < 180) :
    c + Spec.Numerics.signedDeg (x - c) = y := by
  have := le_abs (y - c)
  unfold Spec.Numerics.signedDeg
  rw [Spec.Numerics.normDeg_unique (x - c + 180) (y - c + 180) k (by grind) (by grind)
    (by rw [hx]; grind)]
  grind

/-! ## 5. Brackets and separated zeros -/

/-- Zeros of `φ` at least `Δ` apart. -/
def Separated (φ : R → R) (Δ : R) : Prop := ∀ x y, φ x = 0 → φ y = 0 → x < y → Δ ≤ y - x

/-- An interval shorter than the separation holds at most one zero: the step rule of the
sign-change scans (`roots`, `extrema`). -/
theorem one_zero {φ : R → R} {Δ : R} (hs : Separated φ Δ) (hab : b - a < Δ) {x y : R}
    (x1 : a ≤ x) (x2 : x ≤ b) (y1 : a ≤ y) (y2 : y ≤ b) (ex : φ x = 0) (ey : φ y = 0) : x = y := by
  apply Classical.byContradiction; intro hne
  rcases Std.le_total (a := x) (b := y) with h | h
  · have := hs x y ex ey (by grind); grind
  · have := hs y x ey ex (by grind); grind

variable {φ φ' : R → R}

/-- With at most one zero, equal end signs exclude a sign change: `φ ≥ 0` throughout (a touching
zero is not an event). -/
theorem same_sign (hd : ∀ x, a ≤ x → x ≤ b → HasDeriv φ (φ' x) x)
    (one : ∀ x y, a ≤ x → x ≤ b → a ≤ y → y ≤ b → φ x = 0 → φ y = 0 → x = y)
    (ha : 0 < φ a) (hb : 0 < φ b) {x : R} (x1 : a ≤ x) (x2 : x ≤ b) : 0 ≤ φ x := by
  apply Classical.byContradiction; intro hn
  obtain ⟨z1, h1, h2, e1⟩ := ivt (f := fun t => -φ t) (f' := fun t => -φ' t) (y := 0) x1
    (fun t t1 t2 => deriv_neg (hd t t1 (by grind))) (by grind) (by grind)
  obtain ⟨z2, k1, k2, e2⟩ := ivt (y := 0) x2 (fun t t1 t2 => hd t (by grind) t2) (by grind)
    (by grind)
  have := one z1 z2 h1 (by grind) (by grind) k2 (by grind) e2
  have : z1 = x := by grind
  grind

/-- With at most one zero, opposite end signs give exactly one sign change, from `−` to `+`. -/
theorem sign_change (hab : a ≤ b) (hd : ∀ x, a ≤ x → x ≤ b → HasDeriv φ (φ' x) x)
    (one : ∀ x y, a ≤ x → x ≤ b → a ≤ y → y ≤ b → φ x = 0 → φ y = 0 → x = y)
    (ha : φ a < 0) (hb : 0 < φ b) :
    ∃ z, a < z ∧ z < b ∧ φ z = 0 ∧ (∀ x, a ≤ x → x < z → φ x < 0) ∧
      (∀ x, z < x → x ≤ b → 0 < φ x) := by
  obtain ⟨z, z1, z2, ez⟩ := ivt (y := 0) hab hd (by grind) (by grind)
  have za : z ≠ a := fun e => by grind
  have zb : z ≠ b := fun e => by grind
  refine ⟨z, by grind, by grind, ez, fun x x1 x2 => ?_, fun x x1 x2 => ?_⟩
  · apply Classical.byContradiction; intro hn
    obtain ⟨w, w1, w2, ew⟩ := ivt (y := 0) x1 (fun t t1 t2 => hd t t1 (by grind)) (by grind)
      (by grind)
    have := one w z w1 (by grind) z1 z2 ew ez; grind
  · apply Classical.byContradiction; intro hn
    obtain ⟨w, w1, w2, ew⟩ := ivt (y := 0) x2 (fun t t1 t2 => hd t (by grind) t2) (by grind)
      (by grind)
    have := one w z (by grind) w2 z1 z2 ew ez; grind

/-- **Station kind.** A speed `L'` going from `−` to `+` at `z` makes the longitude `L` strictly
fall on `[a, z]` and rise on `[z, b]`: `z` is a direct station (`+` to `−`, a retrograde one,
is this for `−L`). -/
theorem station_kind {L L' : R → R} {z : R} (hd : ∀ x, a ≤ x → x ≤ b → HasDeriv L (L' x) x)
    (z1 : a ≤ z) (z2 : z ≤ b) (hneg : ∀ x, a ≤ x → x < z → L' x < 0)
    (hpos : ∀ x, z < x → x ≤ b → 0 < L' x) :
    (∀ x y, a ≤ x → x < y → y ≤ z → L y < L x) ∧ (∀ x y, z ≤ x → x < y → y ≤ b → L x < L y) := by
  refine ⟨fun x y x1 xy y2 => ?_, fun x y x1 xy y2 => ?_⟩
  · have := rise (f := fun t => -L t) (f' := fun t => -L' t) xy
      (fun t t1 t2 => deriv_neg (hd t (by grind) (by grind)))
      (fun c c1 c2 => by have := hneg c (by grind) (by grind); grind)
    grind
  · exact rise xy (fun t t1 t2 => hd t (by grind) (by grind)) (fun c c1 c2 => hpos c (by grind) (by grind))

/-! ## 6. Refinement bound -/

private theorem pow_two_pos (k : Nat) : (0 : R) < 2 ^ k := by
  induction k with
  | zero => grind
  | succ k ih => have := mul_pos' ih (show (0 : R) < 2 by grind); grind

/-- **Group rule.** Bracket widths `w n` never grow, and evaluations come in groups of `H + 1`:
`H` free trials (Newton, Hermite, a tolerance step: anything inside the bracket), then, unless the
free trials already halved the width, one bisection. Then every group halves the width. -/
theorem group_halving (H : Nat) (w : Nat → R) (mono : ∀ n, w (n + 1) ≤ w n)
    (rule : ∀ k, w ((H + 1) * k + H) ≤ w ((H + 1) * k) / 2 ∨
      w ((H + 1) * k + H + 1) ≤ w ((H + 1) * k + H) / 2) :
    ∀ k, w ((H + 1) * k) * 2 ^ k ≤ w 0 := by
  have chain : ∀ n j, w (n + j) ≤ w n := fun n j => by
    induction j with
    | zero => grind
    | succ j ih => have := mono (n + j); grind
  intro k
  induction k with
  | zero => grind
  | succ k ih =>
    have m1 := mono ((H + 1) * k + H)
    have m0 := chain ((H + 1) * k) H
    have step : 2 * w ((H + 1) * k + H + 1) ≤ w ((H + 1) * k) := by
      rcases rule k with h | h
      · have : w ((H + 1) * k + H) = 2 * (w ((H + 1) * k + H) / 2) := by grind
        have : w ((H + 1) * k) = 2 * (w ((H + 1) * k) / 2) := by grind
        grind
      · have : w ((H + 1) * k + H) = 2 * (w ((H + 1) * k + H) / 2) := by grind
        grind
    have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_right step (Std.le_of_lt (pow_two_pos (R := R) k))
    rw [show (H + 1) * (k + 1) = (H + 1) * k + H + 1 by rw [Nat.mul_succ]; omega]
    grind

/-- `(H + 1) k` evaluations reach width `δ` once `w₀ ≤ δ · 2^k`: at most
`(H + 1) ⌈log₂ (w₀/δ)⌉` evaluations. -/
theorem halvings_enough (H : Nat) (w : Nat → R) (mono : ∀ n, w (n + 1) ≤ w n)
    (rule : ∀ k, w ((H + 1) * k + H) ≤ w ((H + 1) * k) / 2 ∨
      w ((H + 1) * k + H + 1) ≤ w ((H + 1) * k + H) / 2)
    {δ : R} (k : Nat) (hk : w 0 ≤ δ * 2 ^ k) : w ((H + 1) * k) ≤ δ := by
  have := group_halving H w mono rule k
  apply Classical.byContradiction; intro hn
  have := Lean.Grind.OrderedRing.mul_lt_mul_of_pos_right (show δ < w ((H + 1) * k) by grind)
    (pow_two_pos (R := R) k)
  grind

/-! ## 7. Timing error -/

/-- A computed time `t` with residual `|f(t) − u| ≤ ε` is within `ε/m` of the crossing `τ` when
`f' ≥ m > 0` on the bracket (for a decreasing crossing apply it to `−f`). -/
theorem time_from_residual {m ε t τ u : R} (hm : 0 < m)
    (hd : ∀ x, a ≤ x → x ≤ b → HasDeriv f (f' x) x) (hs : ∀ x, a ≤ x → x ≤ b → m ≤ f' x)
    (t1 : a ≤ t) (t2 : t ≤ b) (τ1 : a ≤ τ) (τ2 : τ ≤ b) (root : f τ = u)
    (res : abs (f t - u) ≤ ε) : abs (t - τ) ≤ ε / m := by
  have hr := abs_le.mp res
  have bound : ∀ x y, a ≤ x → x ≤ y → y ≤ b → m * (y - x) ≤ f y - f x := fun x y x1 xy y2 => by
    have := slope_ge (m := m) (fun s s1 s2 => hd s (by grind) (by grind))
      (fun s s1 s2 => hs s (by grind) (by grind)) xy
    grind
  have hd' : ∀ v, m * v ≤ ε → v ≤ ε / m := fun v h => by
    have := div_le_div h hm; have : m * v / m = v := by grind
    grind
  rcases Std.le_total (a := t) (b := τ) with h | h
  · have := hd' (τ - t) (by have := bound t τ t1 h τ2; grind)
    exact abs_le.mpr ⟨by grind, by grind⟩
  · have := hd' (t - τ) (by have := bound τ t τ1 h t2; grind)
    exact abs_le.mpr ⟨by grind, by grind⟩

end Spec.Search
