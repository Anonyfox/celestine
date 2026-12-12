import Mathlib
import Spec.Numerics

/-!
# Zodiac (rung 8)

Pure arithmetic on the ecliptic longitude, no physics.

* `signIndex`, `inSign`: the tropical sign `⌊normDeg λ / 30⌋ ∈ {0,…,11}` and the degree inside it,
  `normDeg λ = 30·sign + inSign` (`decompose`). The runtime form takes the exact remainder by 30
  (`inSign_of_rem`, like `Numerics.normDeg_of_rem`): IEEE `fmod` is exact.
* `dms`: degrees, minutes, seconds as main computes them (truncate degrees and minutes, round
  the seconds half up, clamp 60 seconds to 59 so the sign is never crossed). `dms_range`: no
  field reaches 60 (or 30 for degrees); `dms_error`: the recomposed value is within 1″ always and
  within ½″ (`dms_error_unclamped`) unless the seconds were clamped, which happens exactly when
  the exact seconds are ≥ 59.5 (`dms_clamped_iff`).
* Sign properties: element `s mod 4`, modality `s mod 3`, polarity `s mod 2`, and their
  aspect geometry (trine signs share the element, square signs the modality, …).
* Essential dignities as finite tables with the main's precedence order
  (domicile, detriment, exaltation, fall, peregrine); disjointness and the only overlaps
  (Mercury in Virgo and in Pisces) are decided exhaustively.

Over ℝ. The binary64 evaluation (one exact `fmod`, one exact subtraction, two products by 60)
is checked exhaustively at every arcsecond of every sign by the tests.
-/

namespace Spec.Zodiac

open Spec.Numerics

/-! ## Sign and degree in sign -/

/-- Index of the tropical sign, 0 = Aries … 11 = Pisces. -/
noncomputable def signIndex (x : ℝ) : ℤ := ⌊normDeg x / 30⌋

/-- Degrees inside the sign, in `[0, 30)`. -/
noncomputable def inSign (x : ℝ) : ℝ := normDeg x - 30 * signIndex x

theorem signIndex_nonneg (x : ℝ) : 0 ≤ signIndex x := by
  unfold signIndex
  exact Int.floor_nonneg.mpr (div_nonneg (normDeg_nonneg x) (by norm_num))

theorem signIndex_lt (x : ℝ) : signIndex x < 12 := by
  unfold signIndex
  rw [Int.floor_lt]
  have := normDeg_lt x
  push_cast
  linarith

theorem inSign_nonneg (x : ℝ) : 0 ≤ inSign x := by
  unfold inSign signIndex
  have := Int.floor_le (normDeg x / 30)
  linarith [show (30 : ℝ) * (normDeg x / 30) = normDeg x by ring]

theorem inSign_lt (x : ℝ) : inSign x < 30 := by
  unfold inSign signIndex
  have := Int.lt_floor_add_one (normDeg x / 30)
  linarith [show (30 : ℝ) * (normDeg x / 30) = normDeg x by ring]

theorem decompose (x : ℝ) : normDeg x = 30 * signIndex x + inSign x := by
  unfold inSign; ring

/-- Runtime form: any split `normDeg x = 30 k + r` with `0 ≤ r < 30` is the sign split
(so the exact remainder `fmod(normDeg x, 30)` is `inSign x`, and `k` is the sign). -/
theorem inSign_of_rem (x r : ℝ) (k : ℤ) (hk : normDeg x = 30 * k + r) (h0 : 0 ≤ r)
    (h1 : r < 30) : signIndex x = k ∧ inSign x = r := by
  have hs : signIndex x = k := by
    unfold signIndex
    rw [Int.floor_eq_iff, hk]
    constructor <;> linarith
  exact ⟨hs, by unfold inSign; rw [hs, hk]; ring⟩

/-- Whole turns do not change the sign split. -/
theorem signIndex_add_turns (x : ℝ) (k : ℤ) :
    signIndex (x + 360 * k) = signIndex x ∧ inSign (x + 360 * k) = inSign x := by
  unfold inSign signIndex
  rw [normDeg_add_turns]
  exact ⟨rfl, rfl⟩

/-! ## Degrees, minutes, seconds -/

/-- JavaScript `Math.round`: round half up. -/
noncomputable def roundHalfUp (x : ℝ) : ℤ := ⌊x + 1 / 2⌋

theorem roundHalfUp_near (x : ℝ) : |(roundHalfUp x : ℝ) - x| ≤ 1 / 2 := by
  unfold roundHalfUp
  rw [abs_le]
  have := Int.floor_le (x + 1 / 2)
  have := Int.lt_floor_add_one (x + 1 / 2)
  constructor <;> linarith

/-- The exact minutes `(x − ⌊x⌋)·60` and seconds before rounding. -/
noncomputable def minutesExact (x : ℝ) : ℝ := (x - ⌊x⌋) * 60

noncomputable def secondsExact (x : ℝ) : ℝ := (minutesExact x - ⌊minutesExact x⌋) * 60

/-- Main's split of a degree value: truncated degrees and minutes, seconds rounded half up and
clamped to 59 (`eclipticToZodiac`, after Swiss Ephemeris `swe_split_deg`). -/
noncomputable def dms (x : ℝ) : ℤ × ℤ × ℤ :=
  (⌊x⌋, ⌊minutesExact x⌋, min (roundHalfUp (secondsExact x)) 59)

theorem minutesExact_range (x : ℝ) : 0 ≤ minutesExact x ∧ minutesExact x < 60 := by
  unfold minutesExact
  have := Int.floor_le x
  have := Int.lt_floor_add_one x
  constructor <;> nlinarith

theorem secondsExact_range (x : ℝ) : 0 ≤ secondsExact x ∧ secondsExact x < 60 := by
  unfold secondsExact
  have := Int.floor_le (minutesExact x)
  have := Int.lt_floor_add_one (minutesExact x)
  constructor <;> nlinarith

/-- Exact recomposition before the seconds are rounded. -/
theorem recompose_exact (x : ℝ) :
    (⌊x⌋ : ℝ) + ⌊minutesExact x⌋ / 60 + secondsExact x / 3600 = x := by
  unfold secondsExact minutesExact; ring

/-- No field reaches its carry: degrees in `[0, 29]` for `x ∈ [0, 30)`, minutes and seconds in
`[0, 59]` for every `x`. -/
theorem dms_range (x : ℝ) (h0 : 0 ≤ x) (h1 : x < 30) :
    0 ≤ (dms x).1 ∧ (dms x).1 ≤ 29 ∧ 0 ≤ (dms x).2.1 ∧ (dms x).2.1 ≤ 59 ∧
      0 ≤ (dms x).2.2 ∧ (dms x).2.2 ≤ 59 := by
  obtain ⟨m0, m1⟩ := minutesExact_range x
  obtain ⟨s0, s1⟩ := secondsExact_range x
  have hr : 0 ≤ roundHalfUp (secondsExact x) := by
    unfold roundHalfUp; exact Int.floor_nonneg.mpr (by linarith)
  refine ⟨Int.floor_nonneg.mpr h0, ?_, Int.floor_nonneg.mpr m0, ?_, le_min hr (by norm_num),
    min_le_right _ _⟩
  · have : ⌊x⌋ < 30 := Int.floor_lt.mpr (by exact_mod_cast h1)
    simp only [dms]; omega
  · have : ⌊minutesExact x⌋ < 60 := Int.floor_lt.mpr (by exact_mod_cast m1)
    simp only [dms]; omega

/-- The seconds are clamped exactly when the exact seconds are at least 59.5. -/
theorem dms_clamped_iff (x : ℝ) : 59 < roundHalfUp (secondsExact x) ↔ 59.5 ≤ secondsExact x := by
  unfold roundHalfUp
  rw [Int.lt_iff_add_one_le, Int.le_floor]
  push_cast
  constructor <;> intro h <;> linarith

/-- Recomposing the split value: `|d + m/60 + s/3600 − x| ≤ 1/7200` (half an arcsecond) when the
seconds were not clamped. -/
theorem dms_error_unclamped (x : ℝ) (h : secondsExact x < 59.5) :
    |((dms x).1 : ℝ) + (dms x).2.1 / 60 + (dms x).2.2 / 3600 - x| ≤ 1 / 7200 := by
  have hc : ¬ 59 < roundHalfUp (secondsExact x) := fun h' => by
    linarith [(dms_clamped_iff x).mp h']
  have hs : (dms x).2.2 = roundHalfUp (secondsExact x) := by
    simp only [dms]; exact min_eq_left (by omega)
  have e := recompose_exact x
  have n := roundHalfUp_near (secondsExact x)
  simp only [dms] at hs ⊢
  rw [hs]
  have : ((⌊x⌋ : ℝ) + ⌊minutesExact x⌋ / 60 + (roundHalfUp (secondsExact x) : ℝ) / 3600 - x) =
      ((roundHalfUp (secondsExact x) : ℝ) - secondsExact x) / 3600 := by linarith
  rw [this, abs_div, abs_of_pos (by norm_num : (0 : ℝ) < 3600)]
  linarith

/-- Always within one arcsecond (the clamp costs at most the other half). -/
theorem dms_error (x : ℝ) :
    |((dms x).1 : ℝ) + (dms x).2.1 / 60 + (dms x).2.2 / 3600 - x| ≤ 1 / 3600 := by
  by_cases h : secondsExact x < 59.5
  · exact (dms_error_unclamped x h).trans (by norm_num)
  · push_neg at h
    have hc : 59 < roundHalfUp (secondsExact x) := (dms_clamped_iff x).mpr h
    have hs : (dms x).2.2 = 59 := by simp only [dms]; exact min_eq_right (by omega)
    have e := recompose_exact x
    have s1 := (secondsExact_range x).2
    rw [hs]
    simp only [dms]
    have : ((⌊x⌋ : ℝ) + ⌊minutesExact x⌋ / 60 + ((59 : ℤ) : ℝ) / 3600 - x) =
        (59 - secondsExact x) / 3600 := by push_cast; linarith
    rw [this, abs_le]
    constructor <;> linarith

/-! ## Sign properties -/

/-- Element: Fire, Earth, Air, Water repeat every four signs. -/
def element (s : Fin 12) : Fin 4 := ⟨s.val % 4, Nat.mod_lt _ (by norm_num)⟩

/-- Modality: Cardinal, Fixed, Mutable repeat every three signs. -/
def modality (s : Fin 12) : Fin 3 := ⟨s.val % 3, Nat.mod_lt _ (by norm_num)⟩

/-- Polarity: Positive, Negative alternate. -/
def polarity (s : Fin 12) : Fin 2 := ⟨s.val % 2, Nat.mod_lt _ (by norm_num)⟩

/-- Signs a trine apart share the element (triplicity). -/
theorem trine_element : ∀ s : Fin 12, element (s + 4) = element s := by decide

/-- Signs a square apart share the modality (quadruplicity); so do opposite signs. -/
theorem square_modality : ∀ s : Fin 12, modality (s + 3) = modality s := by decide

/-- Sextile and opposite signs share the polarity. -/
theorem sextile_polarity : ∀ s : Fin 12, polarity (s + 2) = polarity s := by decide

/-- Each element holds exactly three signs, each modality four. -/
theorem element_card (e : Fin 4) : (Finset.univ.filter (fun s => element s = e)).card = 3 := by
  revert e; decide

theorem modality_card (m : Fin 3) : (Finset.univ.filter (fun s => modality s = m)).card = 4 := by
  revert m; decide

/-! ## Essential dignities

Planets: 0 Sun, 1 Moon, 2 Mercury, 3 Venus, 4 Mars, 5 Jupiter, 6 Saturn, 7 Uranus, 8 Neptune,
9 Pluto. Signs: 0 Aries … 11 Pisces. Rulerships (traditional plus the three modern rulers) and
exaltations after Ptolemy (Tetrabiblos I.17–19) and Lilly (Christian Astrology, 1647), as in
main's `PLANETARY_RULERSHIPS` and `EXALTATIONS`. -/

/-- Signs ruled by each planet (domiciles). -/
def rulerships : Fin 10 → List (Fin 12)
  | 0 => [4]
  | 1 => [3]
  | 2 => [2, 5]
  | 3 => [1, 6]
  | 4 => [0, 7]
  | 5 => [8, 11]
  | 6 => [9, 10]
  | 7 => [10]
  | 8 => [11]
  | 9 => [7]

/-- Exaltation sign and degree; none for the modern planets. -/
def exaltation : Fin 10 → Option (Fin 12 × ℕ)
  | 0 => some (0, 19)
  | 1 => some (1, 3)
  | 2 => some (5, 15)
  | 3 => some (11, 27)
  | 4 => some (9, 28)
  | 5 => some (3, 15)
  | 6 => some (6, 21)
  | _ => none

/-- The opposite sign. -/
def opposite (s : Fin 12) : Fin 12 := s + 6

def isDomicile (p : Fin 10) (s : Fin 12) : Bool := (rulerships p).contains s

def isDetriment (p : Fin 10) (s : Fin 12) : Bool := (rulerships p).any (fun r => opposite r == s)

def isExalted (p : Fin 10) (s : Fin 12) : Bool :=
  match exaltation p with
  | some (e, _) => e == s
  | none => false

def isFall (p : Fin 10) (s : Fin 12) : Bool :=
  match exaltation p with
  | some (e, _) => opposite e == s
  | none => false

inductive State
  | domicile
  | detriment
  | exaltation
  | fall
  | peregrine
  deriving DecidableEq, Repr

/-- Main's precedence: domicile, detriment, exaltation, fall, else peregrine. -/
def dignity (p : Fin 10) (s : Fin 12) : State :=
  if isDomicile p s then .domicile
  else if isDetriment p s then .detriment
  else if isExalted p s then .exaltation
  else if isFall p s then .fall
  else .peregrine

/-- Traditional strength points. -/
def strength : State → ℤ
  | .domicile => 5
  | .exaltation => 4
  | .peregrine => 0
  | .fall => -4
  | .detriment => -5

/-- Detriment is domicile seen from the opposite sign; fall is exaltation seen from there. -/
theorem detriment_opposite : ∀ p s, isDetriment p (opposite s) = isDomicile p s := by decide

theorem fall_opposite : ∀ p s, isFall p (opposite s) = isExalted p s := by decide

/-- A planet is never in its domicile and its detriment at once, nor exalted and in fall. -/
theorem domicile_detriment_disjoint : ∀ p s, ¬ (isDomicile p s ∧ isDetriment p s) := by decide

theorem exaltation_fall_disjoint : ∀ p s, ¬ (isExalted p s ∧ isFall p s) := by decide

/-- The precedence order matters for Mercury only: it is exalted in Virgo, which it also rules
(reads as domicile), and falls in Pisces, where it is also in detriment (reads as detriment). -/
theorem precedence_overlap :
    ∀ p s, ((isExalted p s || isFall p s) && (isDomicile p s || isDetriment p s)) =
      (p == 2 && (s == 5 || s == 11)) := by decide

/-- Every planet has at most two domiciles, and every sign at most two rulers
(one traditional, one modern). -/
theorem rulers_per_sign :
    ∀ s : Fin 12, (Finset.univ.filter (fun p => isDomicile p s)).card ≤ 2 := by decide

end Spec.Zodiac
