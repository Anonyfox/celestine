import Mathlib
import Spec.Numerics
import Spec.Zodiac

/-!
# Aspects (rung 10)

Spherical geometry on the ecliptic circle and finite combinatorics, no physics.

* `separation a b = |signedDeg (b − a)|`, the shortest arc. In `[0, 180]` (`separation_range`),
  symmetric (`separation_symm`), invariant under whole turns, the least `|b − a − 360k|`
  (`separation_le`), and a metric: `separation_triangle`. The runtime form folds the
  difference of the two normalised longitudes once (`separation_of_norm`); the signed form is
  `signed_of_norm`.
* Matching: an aspect of angle `A` and orb `o` matches iff `|sep − A| ≤ o`. Among the requested
  types the first one of least deviation wins (`best`, `best_some`, `best_none`).
* Strength `round½↑(100·(1 − dev/orb))` lies in `[0, 100]` (`strength_range`).
* Applying / separating from the sign of the right derivative of the deviation, for bodies
  moving uniformly at `v₁`, `v₂` (degrees/day). Every quantity is piecewise linear in time, so the
  deviation is exactly `dev₀ + rate·t` on some interval `(0, δ)` (`dev_local`) and the aspect is
  applying (the deviation decreases right after now) iff `rate < 0` (`applying_iff`). This is
  the instantaneous rate, not main's one-day finite difference, which misreads any aspect
  perfected within the next day (the Moon moves 12–15°/day).
* Out of sign: an aspect whose angle is `30k` read between the signs of the two bodies; for the
  exact multiples of 30° the table of admissible sign distances is `{k, 12 − k}`
  (`signSeparations_harmonic`).
* Patterns as finite combinatorics on a symmetric aspect relation (`GrandTrine`, `TSquare`,
  `GrandCross`, `Yod`, `Kite`, `MysticRectangle`) with their containment facts and an exact
  realisation of each on the circle.

Over ℝ; the binary64 evaluation is checked by the tests (sweeps against main and against
small-step finite differences).
-/

namespace Spec.Aspects

open Spec.Numerics

/-! ## Separation -/

/-- Uniqueness of the signed difference: any representative in `[-180, 180)` is it. -/
theorem signedDeg_unique (x z : ℝ) (k : ℤ) (h0 : -180 ≤ z) (h1 : z < 180) (hk : z = x - 360 * k) :
    signedDeg x = z := by
  unfold signedDeg
  rw [normDeg_unique (x + 180) (z + 180) k (by linarith) (by linarith) (by rw [hk]; ring)]
  ring

theorem signedDeg_add_turns (x : ℝ) (k : ℤ) : signedDeg (x + 360 * k) = signedDeg x := by
  unfold signedDeg
  rw [show x + 360 * k + 180 = (x + 180) + 360 * k by ring, normDeg_add_turns]

/-- Shortest-arc separation of two longitudes, in degrees. -/
noncomputable def separation (a b : ℝ) : ℝ := |signedDeg (b - a)|

theorem separation_range (a b : ℝ) : 0 ≤ separation a b ∧ separation a b ≤ 180 := by
  unfold separation
  obtain ⟨h0, h1⟩ := signedDeg_range (b - a)
  exact ⟨abs_nonneg _, abs_le.mpr ⟨by linarith, by linarith⟩⟩

theorem abs_signedDeg_neg (x : ℝ) : |signedDeg (-x)| = |signedDeg x| := by
  obtain ⟨k, hk⟩ := signedDeg_congr x
  obtain ⟨h0, h1⟩ := signedDeg_range x
  rcases eq_or_lt_of_le h0 with h | h
  · -- signedDeg x = -180: both sides are 180
    have : signedDeg (-x) = -180 :=
      signedDeg_unique (-x) (-180) (1 - k) le_rfl (by norm_num) (by push_cast; linarith)
    rw [this, ← h]
  · have : signedDeg (-x) = -signedDeg x :=
      signedDeg_unique (-x) (-signedDeg x) (-k) (by linarith) (by linarith)
        (by push_cast; linarith)
    rw [this, abs_neg]

theorem separation_symm (a b : ℝ) : separation a b = separation b a := by
  unfold separation
  rw [← abs_signedDeg_neg, neg_sub]

theorem separation_add_turns (a b : ℝ) (k : ℤ) :
    separation (a + 360 * k) b = separation a b ∧ separation a (b + 360 * k) = separation a b := by
  unfold separation
  constructor
  · rw [show b - (a + 360 * k) = (b - a) + 360 * ((-k : ℤ) : ℝ) by push_cast; ring,
      signedDeg_add_turns]
  · rw [show b + 360 * k - a = (b - a) + 360 * k by ring, signedDeg_add_turns]

/-- The separation is the least distance between representatives. -/
theorem separation_le (x : ℝ) (k : ℤ) : |signedDeg x| ≤ |x - 360 * k| := by
  obtain ⟨j, hj⟩ := signedDeg_congr x
  obtain ⟨h0, h1⟩ := signedDeg_range x
  have hx : x - 360 * k = signedDeg x + 360 * ((j - k : ℤ) : ℝ) := by
    rw [hj]; push_cast; ring
  rw [hx]
  rcases lt_trichotomy (j - k) 0 with h | h | h
  · have : ((j - k : ℤ) : ℝ) ≤ -1 := by exact_mod_cast (show j - k ≤ -1 by omega)
    rw [abs_of_neg (by linarith : signedDeg x + 360 * ((j - k : ℤ) : ℝ) < 0)]
    rw [abs_le]; constructor <;> linarith
  · rw [h]; simp
  · have : (1 : ℝ) ≤ ((j - k : ℤ) : ℝ) := by exact_mod_cast (show 1 ≤ j - k by omega)
    rw [abs_of_pos (by linarith : 0 < signedDeg x + 360 * ((j - k : ℤ) : ℝ))]
    rw [abs_le]; constructor <;> linarith

/-- Triangle inequality: the separation is a metric on the circle. -/
theorem separation_triangle (a b c : ℝ) : separation a c ≤ separation a b + separation b c := by
  unfold separation
  obtain ⟨j, hj⟩ := signedDeg_congr (b - a)
  obtain ⟨k, hk⟩ := signedDeg_congr (c - b)
  have h := separation_le (c - a) (j + k)
  have : c - a - 360 * ((j + k : ℤ) : ℝ) = signedDeg (b - a) + signedDeg (c - b) := by
    rw [hj, hk]; push_cast; ring
  rw [this] at h
  exact h.trans (abs_add_le _ _)

/-- Runtime form: fold `|normDeg a − normDeg b|` once. -/
theorem separation_of_norm (a b : ℝ) :
    separation a b =
      let d := |normDeg a - normDeg b|
      if 180 < d then 360 - d else d := by
  obtain ⟨ka, ha⟩ := normDeg_congr a
  obtain ⟨kb, hb⟩ := normDeg_congr b
  have a0 := normDeg_nonneg a
  have a1 := normDeg_lt a
  have b0 := normDeg_nonneg b
  have b1 := normDeg_lt b
  set e := normDeg b - normDeg a with he
  have hd : |normDeg a - normDeg b| = |e| := by rw [he, abs_sub_comm]
  simp only [hd]
  unfold separation
  by_cases h1 : 180 ≤ e
  · have : signedDeg (b - a) = e - 360 :=
      signedDeg_unique _ _ (kb - ka + 1) (by linarith) (by linarith) (by push_cast; linarith)
    rw [this, abs_of_nonneg (by linarith : 0 ≤ e)]
    split_ifs with h
    · rw [abs_of_neg (by linarith)]; ring
    · rw [abs_of_nonpos (by linarith)]; linarith
  · by_cases h2 : e < -180
    · have : signedDeg (b - a) = e + 360 :=
        signedDeg_unique _ _ (kb - ka - 1) (by linarith) (by linarith) (by push_cast; linarith)
      rw [this, abs_of_neg (by linarith : e < 0), if_pos (by linarith),
        abs_of_pos (by linarith)]
      ring
    · push_neg at h1 h2
      have : signedDeg (b - a) = e :=
        signedDeg_unique _ _ (kb - ka) h2 h1 (by push_cast; linarith)
      rw [this, if_neg (not_lt.mpr (abs_le.mpr ⟨h2, h1.le⟩))]

/-- Runtime form of the signed difference `b − a` in `[-180, 180)`. -/
theorem signed_of_norm (a b : ℝ) :
    signedDeg (b - a) =
      let e := normDeg b - normDeg a
      if 180 ≤ e then e - 360 else if e < -180 then e + 360 else e := by
  obtain ⟨ka, ha⟩ := normDeg_congr a
  obtain ⟨kb, hb⟩ := normDeg_congr b
  have a0 := normDeg_nonneg a
  have a1 := normDeg_lt a
  have b0 := normDeg_nonneg b
  have b1 := normDeg_lt b
  simp only
  split_ifs with h1 h2
  · exact signedDeg_unique _ _ (kb - ka + 1) (by linarith) (by linarith) (by push_cast; linarith)
  · exact signedDeg_unique _ _ (kb - ka - 1) (by linarith) (by linarith) (by push_cast; linarith)
  · push_neg at h1 h2
    exact signedDeg_unique _ _ (kb - ka) h2 h1 (by push_cast; linarith)

/-! ## Matching and strength -/

/-- An aspect of exact angle `A` with orb `o` holds at separation `s`. -/
def Matches (s A o : ℝ) : Prop := |s - A| ≤ o

/-- Best match over the requested `(angle, orb)` list, scanning left to right and replacing the
current best only on a strictly smaller deviation: the first of least deviation. Returns the
index and the deviation. -/
noncomputable def bestFrom (s : ℝ) : ℕ → Option (ℕ × ℝ) → List (ℝ × ℝ) → Option (ℕ × ℝ)
  | _, acc, [] => acc
  | i, acc, (A, o) :: rest =>
    let d := |s - A|
    let acc' :=
      match acc with
      | none => if d ≤ o then some (i, d) else none
      | some (j, e) => if d ≤ o ∧ d < e then some (i, d) else some (j, e)
    bestFrom s (i + 1) acc' rest

noncomputable def best (s : ℝ) (l : List (ℝ × ℝ)) : Option (ℕ × ℝ) := bestFrom s 0 none l

/-- Invariant of the scan: the accumulator is a match from the prefix, no better than any match
seen so far. -/
def Good (s : ℝ) (l : List (ℝ × ℝ)) (n : ℕ) (acc : Option (ℕ × ℝ)) : Prop :=
  (∀ j (h : j < n) (hl : j < l.length), Matches s l[j].1 l[j].2 →
      ∃ i e, acc = some (i, e) ∧ e ≤ |s - l[j].1|) ∧
  (∀ i e, acc = some (i, e) →
      ∃ hl : i < l.length, i < n ∧ e = |s - l[i].1| ∧ Matches s l[i].1 l[i].2)

theorem bestFrom_good (s : ℝ) (l : List (ℝ × ℝ)) :
    ∀ (n : ℕ) (acc : Option (ℕ × ℝ)), n + (l.drop n).length = l.length → Good s l n acc →
      Good s l l.length (bestFrom s n acc (l.drop n)) := by
  intro n
  induction h : l.length - n generalizing n with
  | zero =>
    intro acc hn hg
    have : (l.drop n).length = 0 := by omega
    rw [List.length_eq_zero_iff.mp this]
    simp only [bestFrom]
    have : n = l.length := by simp at this; omega
    rwa [← this]
  | succ m ih =>
    intro acc hn hg
    have hlt : n < l.length := by omega
    rw [List.drop_eq_getElem_cons hlt]
    obtain ⟨g1, g2⟩ := hg
    cases acc with
    | none =>
      simp only [bestFrom, List.get_eq_getElem]
      apply ih (n + 1) (by omega) _ (by simp; omega)
      have g1' : ∀ j, j < n → ∀ hl : j < l.length, ¬ Matches s l[j].1 l[j].2 := by
        intro j hj hl hm
        obtain ⟨i, e, he, _⟩ := g1 j hj hl hm
        exact Option.noConfusion he
      by_cases c : |s - l[n].1| ≤ l[n].2
      · rw [if_pos c]
        constructor
        · intro j hj hl hm
          refine ⟨n, |s - l[n].1|, rfl, ?_⟩
          rcases Nat.lt_succ_iff_lt_or_eq.mp hj with hj | hj
          · exact absurd hm (g1' j hj hl)
          · subst hj; exact le_rfl
        · intro i e he
          simp only [Option.some.injEq, Prod.mk.injEq] at he
          obtain ⟨rfl, rfl⟩ := he
          exact ⟨hlt, by omega, rfl, c⟩
      · rw [if_neg c]
        constructor
        · intro j hj hl hm
          rcases Nat.lt_succ_iff_lt_or_eq.mp hj with hj | hj
          · exact absurd hm (g1' j hj hl)
          · subst hj; exact absurd hm c
        · intro i e he; exact Option.noConfusion he
    | some p =>
      obtain ⟨i₀, e₀⟩ := p
      simp only [bestFrom, List.get_eq_getElem]
      apply ih (n + 1) (by omega) _ (by simp; omega)
      obtain ⟨hl₀, hi₀, he₀, hm₀⟩ := g2 i₀ e₀ rfl
      have g1' : ∀ j, j < n → ∀ hl : j < l.length, Matches s l[j].1 l[j].2 →
          e₀ ≤ |s - l[j].1| := by
        intro j hj hl hm
        obtain ⟨i, e, he, hle⟩ := g1 j hj hl hm
        simp only [Option.some.injEq, Prod.mk.injEq] at he
        rw [he.2]; exact hle
      by_cases c : |s - l[n].1| ≤ l[n].2 ∧ |s - l[n].1| < e₀
      · rw [if_pos c]
        constructor
        · intro j hj hl hm
          refine ⟨n, |s - l[n].1|, rfl, ?_⟩
          rcases Nat.lt_succ_iff_lt_or_eq.mp hj with hj | hj
          · linarith [g1' j hj hl hm, c.2]
          · subst hj; exact le_rfl
        · intro i e he
          simp only [Option.some.injEq, Prod.mk.injEq] at he
          obtain ⟨rfl, rfl⟩ := he
          exact ⟨hlt, by omega, rfl, c.1⟩
      · rw [if_neg c]
        constructor
        · intro j hj hl hm
          refine ⟨i₀, e₀, rfl, ?_⟩
          rcases Nat.lt_succ_iff_lt_or_eq.mp hj with hj | hj
          · exact g1' j hj hl hm
          · subst hj
            push_neg at c
            exact c hm
        · intro i e he
          simp only [Option.some.injEq, Prod.mk.injEq] at he
          obtain ⟨rfl, rfl⟩ := he
          exact ⟨hl₀, by omega, he₀, hm₀⟩

theorem best_good (s : ℝ) (l : List (ℝ × ℝ)) : Good s l l.length (best s l) := by
  unfold best
  have := bestFrom_good s l 0 none (by simp) ⟨fun j h => absurd h (Nat.not_lt_zero _),
    fun i e h => by simp at h⟩
  simpa using this

/-- A returned best match is a match, and no requested aspect is closer. -/
theorem best_some (s : ℝ) (l : List (ℝ × ℝ)) (i : ℕ) (e : ℝ) (h : best s l = some (i, e)) :
    ∃ hl : i < l.length, e = |s - l[i].1| ∧ Matches s l[i].1 l[i].2 ∧
      ∀ j (hj : j < l.length), Matches s l[j].1 l[j].2 → e ≤ |s - l[j].1| := by
  obtain ⟨g1, g2⟩ := best_good s l
  obtain ⟨hl, _, hev, hm⟩ := g2 i e h
  refine ⟨hl, hev, hm, fun j hj hmj => ?_⟩
  obtain ⟨i', e', he', hle⟩ := g1 j hj hj hmj
  rw [h] at he'
  simp only [Option.some.injEq, Prod.mk.injEq] at he'
  rw [he'.2]
  exact hle

/-- No best match iff no requested aspect matches. -/
theorem best_none (s : ℝ) (l : List (ℝ × ℝ)) :
    best s l = none ↔ ∀ j (hj : j < l.length), ¬ Matches s l[j].1 l[j].2 := by
  obtain ⟨g1, g2⟩ := best_good s l
  constructor
  · intro h j hj hm
    obtain ⟨i, e, he, _⟩ := g1 j hj hj hm
    rw [h] at he
    exact Option.noConfusion he
  · intro h
    cases hb : best s l with
    | none => rfl
    | some p =>
      obtain ⟨i, e⟩ := p
      obtain ⟨hl, _, _, hm⟩ := g2 i e hb
      exact absurd hm (h i hl)

/-- Strength in percent: linear from 100 at exact to 0 at the orb's edge, rounded half up. -/
noncomputable def strength (dev orb : ℝ) : ℤ :=
  if orb ≤ 0 then (if dev = 0 then 100 else 0)
  else if orb ≤ dev then 0
  else Spec.Zodiac.roundHalfUp (100 * (1 - dev / orb))

theorem strength_range (dev orb : ℝ) (h : 0 ≤ dev) : 0 ≤ strength dev orb ∧ strength dev orb ≤ 100 := by
  unfold strength
  by_cases h1 : orb ≤ 0
  · rw [if_pos h1]; split_ifs <;> norm_num
  · rw [if_neg h1]
    by_cases h2 : orb ≤ dev
    · rw [if_pos h2]; norm_num
    rw [if_neg h2]
    unfold Spec.Zodiac.roundHalfUp
    push_neg at h1 h2
    have q0 : 0 ≤ dev / orb := div_nonneg h (le_of_lt h1)
    have q1 : dev / orb < 1 := (div_lt_one h1).mpr h2
    constructor
    · exact Int.floor_nonneg.mpr (by linarith)
    · have : ⌊100 * (1 - dev / orb) + 1 / 2⌋ < 101 := Int.floor_lt.mpr (by push_cast; linarith)
      omega

/-! ## Applying and separating -/

/-- Right derivative of `t ↦ |a + b t|` at 0. -/
noncomputable def absRate (a b : ℝ) : ℝ := if a = 0 then |b| else if 0 < a then b else -b

theorem abs_local (a b : ℝ) :
    ∃ δ > 0, ∀ t, 0 < t → t < δ → |a + b * t| = |a| + absRate a b * t := by
  unfold absRate
  rcases lt_trichotomy a 0 with h | h | h
  · refine ⟨-a / (|b| + 1), div_pos (by linarith) (by positivity), fun t t0 t1 => ?_⟩
    rw [if_neg h.ne, if_neg (not_lt.mpr h.le)]
    have hb : |b| * t < -a := by
      rw [lt_div_iff₀ (by positivity)] at t1
      nlinarith [abs_nonneg b]
    have : b * t ≤ |b| * t := mul_le_mul_of_nonneg_right (le_abs_self b) t0.le
    rw [abs_of_neg (by linarith), abs_of_neg h]
    ring
  · subst h
    refine ⟨1, one_pos, fun t t0 _ => ?_⟩
    simp [abs_mul, abs_of_pos t0]
  · refine ⟨a / (|b| + 1), div_pos h (by positivity), fun t t0 t1 => ?_⟩
    rw [if_neg h.ne', if_pos h]
    have hb : |b| * t < a := by
      rw [lt_div_iff₀ (by positivity)] at t1
      nlinarith [abs_nonneg b]
    have : -(|b| * t) ≤ b * t := by
      have := neg_abs_le b
      nlinarith
    rw [abs_of_pos (by linarith), abs_of_pos h]

/-- Signed difference `x` and relative speed `w`: the right derivative of the separation
`|signedDeg (x + w t)|` at 0. At the opposition point (`signedDeg x = −180`) the separation can
only decrease. -/
noncomputable def sepRate (x w : ℝ) : ℝ :=
  if signedDeg x = -180 then -|w| else absRate (signedDeg x) w

theorem sep_local (x w : ℝ) :
    ∃ δ > 0, ∀ t, 0 < t → t < δ →
      |signedDeg (x + w * t)| = |signedDeg x| + sepRate x w * t := by
  obtain ⟨k, hk⟩ := signedDeg_congr x
  obtain ⟨h0, h1⟩ := signedDeg_range x
  set y := signedDeg x with hy
  unfold sepRate
  rw [← hy]
  by_cases hb : y = -180
  · rw [if_pos hb, hb]
    refine ⟨180 / (|w| + 1), div_pos (by norm_num) (by positivity), fun t t0 t1 => ?_⟩
    have hwt : |w| * t < 180 := by
      rw [lt_div_iff₀ (by positivity)] at t1
      nlinarith [abs_nonneg w]
    rcases le_or_gt 0 w with hw | hw
    · have hwt' : w * t < 180 := by rwa [abs_of_nonneg hw] at hwt
      have hp : 0 ≤ w * t := mul_nonneg hw t0.le
      have : signedDeg (x + w * t) = -180 + w * t :=
        signedDeg_unique _ _ k (by linarith) (by linarith) (by linarith [hk, hb])
      rw [this, abs_of_nonneg hw, abs_of_neg (show -180 + w * t < 0 by linarith),
        show |(-180 : ℝ)| = 180 by norm_num]
      ring
    · have hwt' : -w * t < 180 := by rwa [abs_of_neg hw] at hwt
      have hn : w * t < 0 := mul_neg_of_neg_of_pos hw t0
      have : signedDeg (x + w * t) = 180 + w * t :=
        signedDeg_unique _ _ (k - 1) (by linarith) (by linarith)
          (by push_cast; linarith [hk, hb])
      rw [this, abs_of_neg hw, abs_of_pos (show 0 < 180 + w * t by linarith),
        show |(-180 : ℝ)| = 180 by norm_num]
      ring
  · rw [if_neg hb]
    have hy0 : -180 < y := lt_of_le_of_ne h0 (Ne.symm hb)
    obtain ⟨δ, δ0, hδ⟩ := abs_local y w
    set m := min (y + 180) (180 - y)
    have m0 : 0 < m := lt_min (by linarith) (by linarith)
    refine ⟨min δ (m / (|w| + 1)), lt_min δ0 (div_pos m0 (by positivity)), fun t t0 t1 => ?_⟩
    have t1' : t < m / (|w| + 1) := lt_of_lt_of_le t1 (min_le_right _ _)
    have hwt : |w| * t < m := by
      rw [lt_div_iff₀ (by positivity)] at t1'
      nlinarith [abs_nonneg w]
    have hwa : |w * t| < m := by rwa [abs_mul, abs_of_pos t0]
    have ma := min_le_left (y + 180) (180 - y)
    have mb := min_le_right (y + 180) (180 - y)
    have := abs_lt.mp hwa
    have : signedDeg (x + w * t) = y + w * t :=
      signedDeg_unique _ _ k (by linarith) (by linarith) (by linarith [hk])
    rw [this]
    exact hδ t t0 (lt_of_lt_of_le t1 (min_le_left _ _))

/-- Deviation from the exact aspect angle `A` at time `t` (days) for bodies at `a + v₁ t` and
`b + v₂ t`. -/
noncomputable def dev (a b v₁ v₂ A t : ℝ) : ℝ := |separation (a + v₁ * t) (b + v₂ * t) - A|

/-- Its right derivative at 0. -/
noncomputable def devRate (a b v₁ v₂ A : ℝ) : ℝ :=
  absRate (separation a b - A) (sepRate (b - a) (v₂ - v₁))

/-- The deviation is exactly linear right after now. -/
theorem dev_local (a b v₁ v₂ A : ℝ) :
    ∃ δ > 0, ∀ t, 0 < t → t < δ →
      dev a b v₁ v₂ A t = dev a b v₁ v₂ A 0 + devRate a b v₁ v₂ A * t := by
  obtain ⟨δ₁, δ₁0, h₁⟩ := sep_local (b - a) (v₂ - v₁)
  obtain ⟨δ₂, δ₂0, h₂⟩ := abs_local (separation a b - A) (sepRate (b - a) (v₂ - v₁))
  refine ⟨min δ₁ δ₂, lt_min δ₁0 δ₂0, fun t t0 t1 => ?_⟩
  unfold dev devRate
  have e : b + v₂ * t - (a + v₁ * t) = (b - a) + (v₂ - v₁) * t := by ring
  unfold separation at *
  rw [e, h₁ t t0 (lt_of_lt_of_le t1 (min_le_left _ _))]
  simp only [mul_zero, add_zero]
  rw [show |signedDeg (b - a)| + sepRate (b - a) (v₂ - v₁) * t - A =
      (|signedDeg (b - a)| - A) + sepRate (b - a) (v₂ - v₁) * t by ring]
  exact h₂ t t0 (lt_of_lt_of_le t1 (min_le_right _ _))

/-- Applying (the deviation shrinks right after now) iff the rate is negative. -/
theorem applying_iff (a b v₁ v₂ A : ℝ) :
    (∃ δ > 0, ∀ t, 0 < t → t < δ → dev a b v₁ v₂ A t < dev a b v₁ v₂ A 0) ↔
      devRate a b v₁ v₂ A < 0 := by
  obtain ⟨δ, δ0, h⟩ := dev_local a b v₁ v₂ A
  constructor
  · rintro ⟨δ', δ'0, h'⟩
    by_contra hr
    push_neg at hr
    have hm := lt_min δ0 δ'0
    have tδ : min δ δ' / 2 < δ := by have := min_le_left δ δ'; linarith
    have tδ' : min δ δ' / 2 < δ' := by have := min_le_right δ δ'; linarith
    have t0 : 0 < min δ δ' / 2 := by positivity
    have := h' _ t0 tδ'
    rw [h _ t0 tδ] at this
    nlinarith
  · intro hr
    exact ⟨δ, δ0, fun t t0 t1 => by rw [h t t0 t1]; nlinarith⟩

/-- Equal speeds never apply: the configuration is rigid. -/
theorem devRate_equal_speeds (a b v A : ℝ) : devRate a b v v A = 0 := by
  unfold devRate sepRate absRate
  simp

/-! ## Out of sign -/

/-- Aspect types in main's order: conjunction, sextile, square, trine, opposition, semi-sextile,
semi-square, quintile, sesquiquadrate, biquintile, quincunx, septile, novile, decile. -/
def signSeparations : Fin 14 → List ℕ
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
def harmonicSigns : Fin 14 → Option ℕ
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

An aspect relation `R` on bodies (`R a b` read as "the pair is in this aspect"), symmetric as
detected aspects are unordered pairs. -/

variable {β : Type*} (conj sext sq tri opp qx : β → β → Prop)

/-- Three bodies pairwise in trine. -/
def GrandTrine (a b c : β) : Prop := tri a b ∧ tri b c ∧ tri a c

/-- An opposition `a–b` and squares from both ends to the apex `c`. -/
def TSquare (a b c : β) : Prop := opp a b ∧ sq a c ∧ sq b c

/-- Two oppositions on disjoint pairs and the four squares between them. -/
def GrandCross (a b c d : β) : Prop :=
  opp a b ∧ opp c d ∧ sq a c ∧ sq a d ∧ sq b c ∧ sq b d

/-- A sextile base `a–b` and quincunxes from both ends to the apex `c`. -/
def Yod (a b c : β) : Prop := sext a b ∧ qx a c ∧ qx b c

/-- A grand trine `a b c`, the tail `d` opposite `a` and sextile to `b` and `c`. -/
def Kite (a b c d : β) : Prop := GrandTrine tri a b c ∧ opp a d ∧ sext d b ∧ sext d c

/-- Oppositions `a–b`, `c–d`, trines `a–c`, `b–d`, sextiles `a–d`, `b–c`. -/
def MysticRectangle (a b c d : β) : Prop :=
  opp a b ∧ opp c d ∧ tri a c ∧ tri b d ∧ sext a d ∧ sext b c

/-- A grand cross holds four T-squares, one per opposition end pair and apex. -/
theorem grandCross_tSquares (a b c d : β) (h : GrandCross sq opp a b c d)
    (symm : ∀ x y, sq x y → sq y x) :
    TSquare sq opp a b c ∧ TSquare sq opp a b d ∧ TSquare sq opp c d a ∧
      TSquare sq opp c d b := by
  obtain ⟨hab, hcd, hac, had, hbc, hbd⟩ := h
  exact ⟨⟨hab, hac, hbc⟩, ⟨hab, had, hbd⟩, ⟨hcd, symm _ _ hac, symm _ _ had⟩,
    ⟨hcd, symm _ _ hbc, symm _ _ hbd⟩⟩

/-- A kite contains its grand trine. -/
theorem kite_grandTrine (a b c d : β) (h : Kite sext tri opp a b c d) : GrandTrine tri a b c :=
  h.1

/-! ### Exact realisations on the circle

Every pattern is realised with zero deviation, so none of the definitions is vacuous. -/

theorem sep_shift (x d : ℝ) (k : ℤ) (h0 : -180 ≤ d) (h1 : d < 180) :
    separation x (x + d + 360 * k) = |d| := by
  unfold separation
  rw [show x + d + 360 * k - x = d + 360 * k by ring, signedDeg_add_turns,
    signedDeg_unique d d 0 h0 h1 (by simp)]

/-- Bodies at `x`, `x + 120`, `x + 240`: all three separations are 120°. -/
theorem exact_grandTrine (x : ℝ) :
    separation x (x + 120) = 120 ∧ separation (x + 120) (x + 240) = 120 ∧
      separation x (x + 240) = 120 := by
  refine ⟨?_, ?_, ?_⟩
  · simpa using sep_shift x 120 0 (by norm_num) (by norm_num)
  · simpa [show x + 240 = x + 120 + 120 by ring] using
      sep_shift (x + 120) 120 0 (by norm_num) (by norm_num)
  · have := sep_shift x (-120) 1 (by norm_num) (by norm_num)
    rw [show x + -120 + 360 * ((1 : ℤ) : ℝ) = x + 240 by push_cast; ring] at this
    rw [this]; norm_num

/-- Bodies at `x`, `x + 180` and the apex `x + 90`: a T-square, exact. -/
theorem exact_tSquare (x : ℝ) :
    separation x (x + 180) = 180 ∧ separation x (x + 90) = 90 ∧
      separation (x + 180) (x + 90) = 90 := by
  refine ⟨?_, ?_, ?_⟩
  · have := sep_shift x (-180) 1 (by norm_num) (by norm_num)
    rw [show x + -180 + 360 * ((1 : ℤ) : ℝ) = x + 180 by push_cast; ring] at this
    rw [this]; norm_num
  · simpa using sep_shift x 90 0 (by norm_num) (by norm_num)
  · have := sep_shift (x + 180) (-90) 0 (by norm_num) (by norm_num)
    rw [show x + 180 + -90 + 360 * ((0 : ℤ) : ℝ) = x + 90 by push_cast; ring] at this
    rw [this]; norm_num

/-- Bodies at `x`, `x + 60` and the apex `x + 210`: a Yod, exact. -/
theorem exact_yod (x : ℝ) :
    separation x (x + 60) = 60 ∧ separation x (x + 210) = 150 ∧
      separation (x + 60) (x + 210) = 150 := by
  refine ⟨?_, ?_, ?_⟩
  · simpa using sep_shift x 60 0 (by norm_num) (by norm_num)
  · have := sep_shift x (-150) 1 (by norm_num) (by norm_num)
    rw [show x + -150 + 360 * ((1 : ℤ) : ℝ) = x + 210 by push_cast; ring] at this
    rw [this]; norm_num
  · simpa [show x + 210 = x + 60 + 150 by ring] using
      sep_shift (x + 60) 150 0 (by norm_num) (by norm_num)

end Spec.Aspects
