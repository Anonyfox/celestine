import Spec.Zodiac

/-!
# Aspects (rung 10)

Geometry on the ecliptic circle and finite combinatorics.

* `separation a b = |signedDeg (b − a)|`, the shortest arc: in `[0, 180]`, symmetric, the least
  `|b − a − 360k|` (`separation_le`), a metric (`separation_triangle`). Runtime forms fold the
  difference of the two normalised longitudes once (`signed_of_norm`, `separation_of_norm`).
* Matching: an aspect of angle `A` and orb `o` matches iff `|sep − A| ≤ o`; among the requested
  types the first one of least deviation wins (`best_some`, `best_none`).
* Strength `round½↑(100·(1 − dev/orb))` lies in `[0, 100]` (`strength_range`).
* Applying / separating, for bodies moving uniformly at `v₁`, `v₂` (degrees/day): the deviation is
  exactly `dev₀ + rate·t` on some interval `(0, δ)` (`dev_local`), so the aspect is applying iff
  `rate < 0` (`applying_iff`). This is the instantaneous rate, not main's one-day difference, which
  misreads any aspect perfected within the next day.
* Out of sign: for aspects of `30k°` the admissible sign distances are `{k, 12 − k}`.
* Patterns on a symmetric aspect relation, with exact realisations on the circle.
-/

namespace Spec.Aspects

open Reals Spec.Numerics Classical

variable {R : Type} [Reals R]

/-! ## Separation -/

theorem abs_add (x y : R) : abs (x + y) ≤ abs x + abs y := by
  unfold abs; repeat' split
  all_goals grind

/-- Any representative of `x` modulo 360 in `[-180, 180)` is `signedDeg x`. -/
theorem signedDeg_unique (x z : R) (k : Int) (h0 : -180 ≤ z) (h1 : z < 180) (hk : z = x - 360 * k) :
    signedDeg x = z := by
  unfold signedDeg; rw [normDeg_unique (x + 180) (z + 180) k (by grind) (by grind) (by grind)]; grind

/-- Shortest-arc separation of two longitudes, in degrees. -/
noncomputable def separation (a b : R) : R := abs (signedDeg (b - a))

theorem separation_range (a b : R) : 0 ≤ separation a b ∧ separation a b ≤ 180 := by
  have := signedDeg_range (b - a); unfold separation abs; split <;> grind

theorem separation_symm (a b : R) : separation a b = separation b a := by
  obtain ⟨k, hk⟩ := signedDeg_congr (b - a); have := signedDeg_range (b - a)
  unfold separation
  by_cases h : signedDeg (b - a) = -180
  · rw [signedDeg_unique (a - b) (-180) (1 - k) (by grind) (by grind) (by grind), h]
  · rw [signedDeg_unique (a - b) (-signedDeg (b - a)) (-k) (by grind) (by grind) (by grind),
      abs_neg]

theorem separation_add_turns (a b : R) (k : Int) :
    separation (a + 360 * k) b = separation a b ∧ separation a (b + 360 * k) = separation a b := by
  obtain ⟨j, hj⟩ := signedDeg_congr (b - a); have := signedDeg_range (b - a)
  unfold separation
  rw [signedDeg_unique (b - (a + 360 * k)) (signedDeg (b - a)) (j - k) (by grind) (by grind)
      (by grind),
    signedDeg_unique (b + 360 * k - a) (signedDeg (b - a)) (j + k) (by grind) (by grind) (by grind)]
  exact ⟨rfl, rfl⟩

/-- The separation is the least distance between representatives. -/
theorem separation_le (x : R) (k : Int) : abs (signedDeg x) ≤ abs (x - 360 * k) := by
  obtain ⟨j, hj⟩ := signedDeg_congr x; have := signedDeg_range x
  rcases Int.lt_trichotomy j k with h | h | h
  · have := intCast_lt (R := R) h; unfold abs; repeat' split
    all_goals grind
  · subst h; grind
  · have := intCast_lt (R := R) h; unfold abs; repeat' split
    all_goals grind

/-- Triangle inequality: the separation is a metric on the circle. -/
theorem separation_triangle (a b c : R) : separation a c ≤ separation a b + separation b c := by
  obtain ⟨j, hj⟩ := signedDeg_congr (b - a); obtain ⟨k, hk⟩ := signedDeg_congr (c - b)
  have h := separation_le (c - a) (j + k)
  have : c - a - 360 * ((j + k : Int) : R) = signedDeg (b - a) + signedDeg (c - b) := by grind
  rw [this] at h; have := abs_add (signedDeg (b - a)) (signedDeg (c - b))
  unfold separation; grind

/-- Runtime form of the signed difference `b − a` in `[-180, 180)`. -/
theorem signed_of_norm (a b : R) :
    signedDeg (b - a) =
      let e := normDeg b - normDeg a
      if 180 ≤ e then e - 360 else if e < -180 then e + 360 else e := by
  obtain ⟨ka, ha⟩ := normDeg_congr a; obtain ⟨kb, hb⟩ := normDeg_congr b
  have := normDeg_nonneg a; have := normDeg_lt a; have := normDeg_nonneg b; have := normDeg_lt b
  dsimp only; split
  · exact signedDeg_unique _ _ (kb - ka + 1) (by grind) (by grind) (by grind)
  · split
    · exact signedDeg_unique _ _ (kb - ka - 1) (by grind) (by grind) (by grind)
    · exact signedDeg_unique _ _ (kb - ka) (by grind) (by grind) (by grind)

/-- Runtime form: fold `|normDeg a − normDeg b|` once. -/
theorem separation_of_norm (a b : R) :
    separation a b =
      let d := abs (normDeg a - normDeg b)
      if 180 < d then 360 - d else d := by
  have := normDeg_nonneg a; have := normDeg_lt a; have := normDeg_nonneg b; have := normDeg_lt b
  unfold separation; rw [signed_of_norm]; dsimp only; unfold abs; repeat' split
  all_goals grind

/-! ## Matching and strength -/

/-- An aspect of exact angle `A` with orb `o` holds at separation `s`. -/
def Matches (s A o : R) : Prop := abs (s - A) ≤ o

/-- One scan step at index `i`: replace the current best only on a strictly smaller deviation. -/
noncomputable def step (s : R) (i : Nat) (p : R × R) : Option (Nat × R) → Option (Nat × R)
  | none => if abs (s - p.1) ≤ p.2 then some (i, abs (s - p.1)) else none
  | some (j, e) =>
    if abs (s - p.1) ≤ p.2 ∧ abs (s - p.1) < e then some (i, abs (s - p.1)) else some (j, e)

noncomputable def bestFrom (s : R) : Nat → Option (Nat × R) → List (R × R) → Option (Nat × R)
  | _, acc, [] => acc
  | i, acc, p :: rest => bestFrom s (i + 1) (step s i p acc) rest

/-- Best match over the requested `(angle, orb)` list, scanning left to right: the index and the
deviation of the first one of least deviation. -/
noncomputable def best (s : R) (l : List (R × R)) : Option (Nat × R) := bestFrom s 0 none l

/-- Scan invariant after `n` entries: the accumulator is a match from the prefix, no worse than
any match of the prefix. -/
def Good (s : R) (l : List (R × R)) (n : Nat) (acc : Option (Nat × R)) : Prop :=
  (∀ j (_ : j < n) (hl : j < l.length), Matches s l[j].1 l[j].2 →
      ∃ i e, acc = some (i, e) ∧ e ≤ abs (s - l[j].1)) ∧
  (∀ i e, acc = some (i, e) →
      ∃ hl : i < l.length, i < n ∧ e = abs (s - l[i].1) ∧ Matches s l[i].1 l[i].2)

theorem step_good (s : R) (l : List (R × R)) (n : Nat) (hn : n < l.length) (acc : Option (Nat × R))
    (hg : Good s l n acc) : Good s l (n + 1) (step s n l[n] acc) := by
  obtain ⟨g1, g2⟩ := hg
  unfold Matches at *
  cases acc with
  | none =>
    have g1' : ∀ j, j < n → ∀ hl : j < l.length, ¬ abs (s - l[j].1) ≤ l[j].2 :=
      fun j hj hl hm => by obtain ⟨_, _, h, _⟩ := g1 j hj hl hm; cases h
    simp only [step]; split
    · refine ⟨fun j hj hl hm => ⟨n, _, rfl, ?_⟩, fun i e he => ?_⟩
      · by_cases hjn : j < n
        · exact absurd hm (g1' j hjn hl)
        · have : j = n := by omega
          subst this; unfold Matches at hm; grind
      · cases he; exact ⟨hn, by omega, rfl, by assumption⟩
    · refine ⟨fun j hj hl hm => ?_, fun i e he => by cases he⟩
      by_cases hjn : j < n
      · exact absurd hm (g1' j hjn hl)
      · have : j = n := by omega
        subst this; contradiction
  | some p =>
    obtain ⟨i₀, e₀⟩ := p
    obtain ⟨hl₀, hi₀, he₀, hm₀⟩ := g2 i₀ e₀ rfl
    have g1' : ∀ j, j < n → ∀ hl : j < l.length, abs (s - l[j].1) ≤ l[j].2 →
        e₀ ≤ abs (s - l[j].1) :=
      fun j hj hl hm => by obtain ⟨_, _, h, hle⟩ := g1 j hj hl hm; cases h; exact hle
    simp only [step]; split
    · rename_i c
      refine ⟨fun j hj hl hm => ⟨n, _, rfl, ?_⟩, fun i e he => ?_⟩
      · by_cases hjn : j < n
        · have := g1' j hjn hl hm; grind
        · have : j = n := by omega
          subst this; unfold Matches at hm; grind
      · cases he; exact ⟨hn, by omega, rfl, c.1⟩
    · rename_i c
      refine ⟨fun j hj hl hm => ⟨i₀, e₀, rfl, ?_⟩, fun i e he => ?_⟩
      · by_cases hjn : j < n
        · exact g1' j hjn hl hm
        · have : j = n := by omega
          subst this; unfold Matches at hm; grind
      · cases he; exact ⟨hl₀, by omega, he₀, hm₀⟩

theorem best_good (s : R) (l : List (R × R)) : Good s l l.length (best s l) := by
  suffices ∀ n acc, n + (l.drop n).length = l.length → Good s l n acc →
      Good s l l.length (bestFrom s n acc (l.drop n)) from
    this 0 none (by simp) ⟨fun _ h => absurd h (Nat.not_lt_zero _), fun _ _ h => by simp at h⟩
  intro n
  induction h : l.length - n generalizing n with
  | zero =>
    intro acc hn hg
    have : l.drop n = [] := List.drop_eq_nil_of_le (by omega)
    rw [this]; simp only [bestFrom]; rwa [show n = l.length by simp at this; omega] at hg
  | succ m ih =>
    intro acc hn hg
    have hlt : n < l.length := by omega
    rw [List.drop_eq_getElem_cons hlt]
    exact ih (n + 1) (by omega) _ (by simp; omega) (step_good s l n hlt acc hg)

/-- A returned best match is a match, and no requested aspect is closer. -/
theorem best_some (s : R) (l : List (R × R)) (i : Nat) (e : R) (h : best s l = some (i, e)) :
    ∃ hl : i < l.length, e = abs (s - l[i].1) ∧ Matches s l[i].1 l[i].2 ∧
      ∀ j (hj : j < l.length), Matches s l[j].1 l[j].2 → e ≤ abs (s - l[j].1) := by
  obtain ⟨g1, g2⟩ := best_good s l
  obtain ⟨hl, _, hev, hm⟩ := g2 i e h
  refine ⟨hl, hev, hm, fun j hj hmj => ?_⟩
  obtain ⟨_, _, he', hle⟩ := g1 j hj hj hmj
  rw [h] at he'; cases he'; exact hle

/-- No best match iff no requested aspect matches. -/
theorem best_none (s : R) (l : List (R × R)) :
    best s l = none ↔ ∀ j (hj : j < l.length), ¬ Matches s l[j].1 l[j].2 := by
  obtain ⟨g1, g2⟩ := best_good s l
  constructor
  · intro h j hj hm; obtain ⟨_, _, he, _⟩ := g1 j hj hj hm; rw [h] at he; cases he
  · intro h
    cases hb : best s l with
    | none => rfl
    | some p => obtain ⟨hl, _, _, hm⟩ := g2 p.1 p.2 hb; exact absurd hm (h p.1 hl)

/-- Strength in percent: linear from 100 at exact to 0 at the orb's edge, rounded half up. -/
noncomputable def strength (dev orb : R) : Int :=
  if orb ≤ 0 then (if dev = 0 then 100 else 0)
  else if orb ≤ dev then 0
  else Spec.Zodiac.roundHalfUp (100 * (1 - dev / orb))

theorem strength_range (dev orb : R) (h : 0 ≤ dev) :
    0 ≤ strength dev orb ∧ strength dev orb ≤ 100 := by
  unfold strength
  split
  · split <;> omega
  · split
    · omega
    · have q0 := div_le_div h (show 0 < orb by grind)
      have q1 := div_lt_div (show dev < orb by grind) (show 0 < orb by grind)
      have : orb / orb = 1 := by grind
      have := Spec.Zodiac.le_floor (n := 0) (x := 100 * (1 - dev / orb) + 1 / 2) (by grind)
      have := Spec.Zodiac.floor_lt (n := 101) (x := 100 * (1 - dev / orb) + 1 / 2) (by grind)
      unfold Spec.Zodiac.roundHalfUp; omega

/-! ## Applying and separating -/

/-- `P` holds on some interval `(0, δ)`. -/
def Soon (P : R → Prop) : Prop := ∃ δ, 0 < δ ∧ ∀ t, 0 < t → t < δ → P t

theorem Soon.and {P Q : R → Prop} (hp : Soon P) (hq : Soon Q) : Soon fun t => P t ∧ Q t := by
  obtain ⟨a, a0, ha⟩ := hp; obtain ⟨b, b0, hb⟩ := hq
  rcases Std.le_total (a := a) (b := b) with h | h
  · exact ⟨a, a0, fun t t0 t1 => ⟨ha t t0 t1, hb t t0 (by grind)⟩⟩
  · exact ⟨b, b0, fun t t0 t1 => ⟨ha t t0 (by grind), hb t t0 t1⟩⟩

/-- `w t` stays inside `(−c, c)` for small `t > 0`. -/
theorem soon_small {c : R} (w : R) (hc : 0 < c) : Soon fun t => -c < w * t ∧ w * t < c := by
  have hw := le_abs w; have hb : 0 < abs w + 1 := by have := abs_nonneg w; grind
  have : 0 < c / (abs w + 1) := by have := mul_pos' hc (inv_pos' hb); grind
  refine ⟨c / (abs w + 1), this, fun t t0 t1 => ?_⟩
  have := Lean.Grind.OrderedRing.mul_lt_mul_of_pos_right t1 hb
  have : c / (abs w + 1) * (abs w + 1) = c := by grind
  have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_right hw.1 (Std.le_of_lt t0)
  have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_right hw.2 (Std.le_of_lt t0)
  grind

/-- Right derivative of `t ↦ |a + b t|` at 0. -/
noncomputable def absRate (a b : R) : R := if a = 0 then abs b else if 0 < a then b else -b

theorem abs_local (a b : R) : Soon fun t => abs (a + b * t) = abs a + absRate a b * t := by
  unfold absRate
  by_cases h0 : a = 0
  · subst h0
    exact ⟨1, by grind, fun t t0 _ => by
      dsimp only
      rw [show (0 : R) + b * t = b * t by grind, if_pos rfl, abs_mul,
        abs_of_nonneg (Std.le_of_lt t0), abs_of_nonneg (show (0 : R) ≤ 0 by grind)]
      grind⟩
  · obtain ⟨δ, δ0, hδ⟩ := soon_small b (show 0 < abs a by unfold abs; split <;> grind)
    refine ⟨δ, δ0, fun t t0 t1 => ?_⟩
    have := hδ t t0 t1; dsimp only at *; rw [if_neg h0]
    rcases Std.le_total (a := 0) (b := a) with h | h
    · rw [abs_of_nonneg h] at this
      rw [abs_of_nonneg h, abs_of_nonneg (show 0 ≤ a + b * t by grind), if_pos (by grind)]
    · rw [abs_of_neg (by grind)] at this
      rw [abs_of_neg (show a < 0 by grind), abs_of_neg (show a + b * t < 0 by grind),
        if_neg (by grind)]
      grind

/-- Right derivative at 0 of the separation `|signedDeg (x + w t)|` for signed difference `x` and
relative speed `w`. At the opposition point (`signedDeg x = −180`) it can only decrease. -/
noncomputable def sepRate (x w : R) : R :=
  if signedDeg x = -180 then -abs w else absRate (signedDeg x) w

theorem sep_local (x w : R) :
    Soon fun t => abs (signedDeg (x + w * t)) = abs (signedDeg x) + sepRate x w * t := by
  obtain ⟨k, hk⟩ := signedDeg_congr x; have := signedDeg_range x
  unfold sepRate
  by_cases hb : signedDeg x = -180
  · obtain ⟨δ, δ0, hδ⟩ := soon_small w (show (0 : R) < 180 by grind)
    refine ⟨δ, δ0, fun t t0 t1 => ?_⟩
    have := hδ t t0 t1; dsimp only at *; rw [if_pos hb, hb]
    rcases Std.le_total (a := 0) (b := w) with hw | hw
    · have := mul_nonneg' hw (Std.le_of_lt t0)
      rw [signedDeg_unique _ (-180 + w * t) k (by grind) (by grind) (by grind)]
      unfold abs; repeat' split
      all_goals grind
    · have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_right hw (Std.le_of_lt t0)
      by_cases hw0 : w = 0
      · subst hw0
        rw [signedDeg_unique _ (-180 + 0 * t) k (by grind) (by grind) (by grind)]
        unfold abs; repeat' split
        all_goals grind
      · have := mul_pos' (show 0 < -w by grind) t0
        rw [signedDeg_unique _ (180 + w * t) (k - 1) (by grind) (by grind) (by grind)]
        unfold abs; repeat' split
        all_goals grind
  · rw [if_neg hb]
    obtain ⟨δ, δ0, hδ⟩ := (abs_local (signedDeg x) w).and
      ((soon_small w (show 0 < signedDeg x + 180 by grind)).and
        (soon_small w (show 0 < 180 - signedDeg x by grind)))
    refine ⟨δ, δ0, fun t t0 t1 => ?_⟩
    have := hδ t t0 t1; dsimp only at *
    rw [signedDeg_unique _ (signedDeg x + w * t) k (by grind) (by grind) (by grind)]
    exact this.1

/-- Deviation from the exact aspect angle `A` at time `t` (days) for bodies at `a + v₁ t` and
`b + v₂ t`. -/
noncomputable def dev (a b v₁ v₂ A t : R) : R := abs (separation (a + v₁ * t) (b + v₂ * t) - A)

/-- Its right derivative at 0. -/
noncomputable def devRate (a b v₁ v₂ A : R) : R :=
  absRate (separation a b - A) (sepRate (b - a) (v₂ - v₁))

/-- The deviation is exactly linear right after now. -/
theorem dev_local (a b v₁ v₂ A : R) :
    Soon fun t => dev a b v₁ v₂ A t = dev a b v₁ v₂ A 0 + devRate a b v₁ v₂ A * t := by
  obtain ⟨δ, δ0, h⟩ := (sep_local (b - a) (v₂ - v₁)).and
    (abs_local (separation a b - A) (sepRate (b - a) (v₂ - v₁)))
  refine ⟨δ, δ0, fun t t0 t1 => ?_⟩
  obtain ⟨h1, h2⟩ := h t t0 t1; dsimp only at *
  unfold dev devRate separation at *
  rw [show b + v₂ * t - (a + v₁ * t) = b - a + (v₂ - v₁) * t by grind, h1,
    show b + v₂ * 0 - (a + v₁ * 0) = b - a by grind, ← h2]
  congr 1; grind

/-- Applying (the deviation shrinks right after now) iff the rate is negative. -/
theorem applying_iff (a b v₁ v₂ A : R) :
    Soon (fun t => dev a b v₁ v₂ A t < dev a b v₁ v₂ A 0) ↔ devRate a b v₁ v₂ A < 0 := by
  constructor
  · intro hs
    obtain ⟨δ, δ0, h⟩ := (dev_local a b v₁ v₂ A).and hs
    have : δ = 2 * (δ / 2) := by grind
    have := h (δ / 2) (by grind) (by grind); dsimp only at this
    exact Classical.byContradiction fun c => by
      have := mul_nonneg' (show 0 ≤ devRate a b v₁ v₂ A by grind) (show (0 : R) ≤ δ / 2 by grind)
      grind
  · intro hr
    obtain ⟨δ, δ0, h⟩ := dev_local a b v₁ v₂ A
    exact ⟨δ, δ0, fun t t0 t1 => by
      have := mul_pos' (show 0 < -devRate a b v₁ v₂ A by grind) t0; have := h t t0 t1; grind⟩

/-- Equal speeds never apply: the configuration is rigid. -/
theorem devRate_equal_speeds (a b v A : R) : devRate a b v v A = 0 := by
  have : v - v = 0 := by grind
  unfold devRate sepRate absRate; rw [this]; unfold abs; repeat' split
  all_goals grind

/-! ## Out of sign -/

/-- Admissible sign distances per aspect type, in main's order: conjunction, sextile, square,
trine, opposition, semi-sextile, semi-square, quintile, sesquiquadrate, biquintile, quincunx,
septile, novile, decile. -/
def signSeparations : Fin 14 → List Nat
  | 0 => [0]
  | 1 => [2, 10]
  | 2 => [3, 9]
  | 3 => [4, 8]
  | 4 => [6]
  | 5 => [1, 11]
  | 6 => [1, 2, 10, 11]
  | 7 => [2, 3, 9, 10]
  | 8 => [4, 5, 7, 8]
  | 9 => [4, 5, 7, 8]
  | 10 => [5, 7]
  | _ => [1, 2, 10, 11]

/-- Angles of the aspects that are whole multiples of a sign, in signs. -/
def harmonicSigns : Fin 14 → Option Nat
  | 0 => some 0
  | 1 => some 2
  | 2 => some 3
  | 3 => some 4
  | 4 => some 6
  | 5 => some 1
  | 10 => some 5
  | _ => none

/-- For aspects of `30k` degrees the admissible sign distances are exactly `k` and `12 − k`. -/
theorem signSeparations_harmonic :
    ∀ (t : Fin 14) (k : Fin 12), harmonicSigns t = some k.val →
      ∀ n : Fin 12, n.val ∈ signSeparations t ↔ (n.val = k.val ∨ n.val = (12 - k.val) % 12) := by
  decide

/-- Out of sign: the forward distance between the signs is not admissible for the type. -/
def outOfSign (t : Fin 14) (s₁ s₂ : Fin 12) : Bool :=
  !(signSeparations t).contains ((s₂ - s₁ : Fin 12).val)

/-- An exact aspect of `30k°` between two bodies at the same degree of their signs is in sign. -/
theorem exact_in_sign :
    ∀ (t : Fin 14) (k : Fin 12), harmonicSigns t = some k.val →
      ∀ s : Fin 12, outOfSign t s (s + k) = false ∧ outOfSign t (s + k) s = false := by
  decide

/-! ## Patterns

On a symmetric aspect relation (`tri a b`: the pair is in trine, …). -/

variable {β : Type} (sext sq tri opp qx : β → β → Prop)

/-- Three bodies pairwise in trine. -/
def GrandTrine (a b c : β) : Prop := tri a b ∧ tri b c ∧ tri a c

/-- An opposition `a–b` and squares from both ends to the apex `c`. -/
def TSquare (a b c : β) : Prop := opp a b ∧ sq a c ∧ sq b c

/-- Two oppositions on disjoint pairs and the four squares between them. -/
def GrandCross (a b c d : β) : Prop := opp a b ∧ opp c d ∧ sq a c ∧ sq a d ∧ sq b c ∧ sq b d

/-- A sextile base `a–b` and quincunxes from both ends to the apex `c`. -/
def Yod (a b c : β) : Prop := sext a b ∧ qx a c ∧ qx b c

/-- A grand trine `a b c`, the tail `d` opposite `a` and sextile to `b` and `c`. -/
def Kite (a b c d : β) : Prop := GrandTrine tri a b c ∧ opp a d ∧ sext d b ∧ sext d c

/-- Oppositions `a–b`, `c–d`, trines `a–c`, `b–d`, sextiles `a–d`, `b–c`. -/
def MysticRectangle (a b c d : β) : Prop :=
  opp a b ∧ opp c d ∧ tri a c ∧ tri b d ∧ sext a d ∧ sext b c

/-- A grand cross holds four T-squares, one per opposition and apex. -/
theorem grandCross_tSquares (a b c d : β) (h : GrandCross sq opp a b c d)
    (symm : ∀ x y, sq x y → sq y x) :
    TSquare sq opp a b c ∧ TSquare sq opp a b d ∧ TSquare sq opp c d a ∧
      TSquare sq opp c d b := by
  obtain ⟨hab, hcd, hac, had, hbc, hbd⟩ := h
  exact ⟨⟨hab, hac, hbc⟩, ⟨hab, had, hbd⟩, ⟨hcd, symm _ _ hac, symm _ _ had⟩,
    ⟨hcd, symm _ _ hbc, symm _ _ hbd⟩⟩

/-! ### Exact realisations on the circle (none of the patterns is vacuous) -/

/-- A body `d ∈ [0, 180]` ahead of or behind `x`, up to whole turns, is `d` away. -/
theorem sep_shift (x y d : R) (k : Int) (h0 : 0 ≤ d) (h1 : d ≤ 180)
    (h : y = x + d + 360 * k ∨ y = x - d + 360 * k) : separation x y = d := by
  unfold separation
  rcases h with h | h
  · by_cases hd : d < 180
    · rw [signedDeg_unique _ d k (by grind) hd (by grind), abs_of_nonneg h0]
    · rw [signedDeg_unique _ (-180) (k + 1) (by grind) (by grind) (by grind),
        abs_of_neg (by grind)]; grind
  · by_cases hd : d = 0
    · rw [signedDeg_unique _ 0 k (by grind) (by grind) (by grind), abs_of_nonneg (by grind)]; grind
    · rw [signedDeg_unique _ (-d) k (by grind) (by grind) (by grind), abs_of_neg (by grind)]; grind

/-- Bodies at `x`, `x + 120`, `x + 240`: all three separations are 120°. -/
theorem exact_grandTrine (x : R) :
    separation x (x + 120) = 120 ∧ separation (x + 120) (x + 240) = 120 ∧
      separation x (x + 240) = 120 :=
  ⟨sep_shift _ _ _ 0 (by grind) (by grind) (.inl (by grind)),
    sep_shift _ _ _ 0 (by grind) (by grind) (.inl (by grind)),
    sep_shift _ _ _ 1 (by grind) (by grind) (.inr (by grind))⟩

/-- Bodies at `x`, `x + 180` and the apex `x + 90`: a T-square, exact. -/
theorem exact_tSquare (x : R) :
    separation x (x + 180) = 180 ∧ separation x (x + 90) = 90 ∧
      separation (x + 180) (x + 90) = 90 :=
  ⟨sep_shift _ _ _ 0 (by grind) (by grind) (.inl (by grind)),
    sep_shift _ _ _ 0 (by grind) (by grind) (.inl (by grind)),
    sep_shift _ _ _ 0 (by grind) (by grind) (.inr (by grind))⟩

/-- Bodies at `x`, `x + 60` and the apex `x + 210`: a Yod, exact. -/
theorem exact_yod (x : R) :
    separation x (x + 60) = 60 ∧ separation x (x + 210) = 150 ∧
      separation (x + 60) (x + 210) = 150 :=
  ⟨sep_shift _ _ _ 0 (by grind) (by grind) (.inl (by grind)),
    sep_shift _ _ _ 1 (by grind) (by grind) (.inr (by grind)),
    sep_shift _ _ _ 0 (by grind) (by grind) (.inl (by grind))⟩

end Spec.Aspects
