import Spec.Numerics

/-!
# Zodiac (rung 8)

Pure arithmetic on the ecliptic longitude.

* `signIndex`, `inSign`: the tropical sign `⌊normDeg λ / 30⌋ ∈ {0,…,11}` and the degree inside it
  (`sign_range`, `decompose`); the runtime form takes the exact remainder by 30 (`inSign_of_rem`).
* `dms`: degrees, minutes, seconds as main computes them (truncate degrees and minutes, round the
  seconds half up, clamp 60 seconds to 59 so the sign is never crossed). No field reaches its carry
  (`dms_range`); the recomposed value is within ½″ (`dms_error_unclamped`) unless the seconds were
  clamped, which happens exactly when the exact seconds are ≥ 59.5 (`dms_clamped_iff`), and
  within 1″ always (`dms_error`).
* Element, modality, polarity and their aspect geometry.
* Essential dignities as finite tables with main's precedence; the only overlaps (Mercury in Virgo
  and in Pisces) are decided exhaustively.
-/

namespace Spec.Zodiac

open Reals Spec.Numerics

variable {R : Type} [Reals R]

/-! ## Floor bounds -/

theorem le_floor {x : R} {n : Int} (h : (n : R) ≤ x) : n ≤ floor x :=
  Classical.byContradiction fun c => by
    have := intCast_lt (R := R) (show floor x < n by omega); have := lt_floor_add_one x; grind

theorem floor_lt {x : R} {n : Int} (h : x < n) : floor x < n :=
  Classical.byContradiction fun c => by
    have := intCast_le (R := R) (show n ≤ floor x by omega); have := floor_le x; grind

/-! ## Sign and degree in sign -/

/-- Index of the tropical sign, 0 = Aries … 11 = Pisces. -/
def signIndex (x : R) : Int := floor (normDeg x / 30)

/-- Degrees inside the sign. -/
def inSign (x : R) : R := normDeg x - 30 * signIndex x

theorem decompose (x : R) : normDeg x = 30 * signIndex x + inSign x := by unfold inSign; grind

theorem sign_range (x : R) :
    0 ≤ signIndex x ∧ signIndex x < 12 ∧ 0 ≤ inSign x ∧ inSign x < 30 := by
  have := normDeg_nonneg x; have := normDeg_lt x
  have e : normDeg x = 30 * (normDeg x / 30) := by grind
  have := floor_le (normDeg x / 30); have := lt_floor_add_one (normDeg x / 30)
  refine ⟨le_floor (by grind), floor_lt (by grind), ?_, ?_⟩ <;> unfold inSign signIndex <;> grind

/-- Runtime form: any split `normDeg x = 30 k + r` with `0 ≤ r < 30` is the sign split. -/
theorem inSign_of_rem (x r : R) (k : Int) (hk : normDeg x = 30 * k + r) (h0 : 0 ≤ r)
    (h1 : r < 30) : signIndex x = k ∧ inSign x = r := by
  have : normDeg x = 30 * (normDeg x / 30) := by grind
  have hs : signIndex x = k := floor_eq (by grind) (by grind)
  exact ⟨hs, by unfold inSign; rw [hs]; grind⟩

/-- Whole turns do not change the sign split. -/
theorem signIndex_add_turns (x : R) (k : Int) :
    signIndex (x + 360 * k) = signIndex x ∧ inSign (x + 360 * k) = inSign x := by
  unfold inSign signIndex; rw [normDeg_add_turns]; exact ⟨rfl, rfl⟩

/-! ## Degrees, minutes, seconds -/

/-- JavaScript `Math.round`: round half up. -/
def roundHalfUp (x : R) : Int := floor (x + 1 / 2)

theorem roundHalfUp_near (x : R) : abs ((roundHalfUp x : R) - x) ≤ 1 / 2 := by
  have := floor_le (x + 1 / 2); have := lt_floor_add_one (x + 1 / 2)
  unfold roundHalfUp; rw [abs_le]; grind

/-- The exact minutes and seconds before rounding. -/
noncomputable def minutesExact (x : R) : R := fract x * 60
noncomputable def secondsExact (x : R) : R := fract (minutesExact x) * 60

/-- Main's split: truncated degrees and minutes, seconds rounded half up and clamped to 59. -/
noncomputable def dms (x : R) : Int × Int × Int :=
  (floor x, floor (minutesExact x), min (roundHalfUp (secondsExact x)) 59)

theorem secondsExact_range (x : R) : 0 ≤ secondsExact x ∧ secondsExact x < 60 := by
  have := fract_nonneg (minutesExact x); have := fract_lt_one (minutesExact x)
  unfold secondsExact; grind

theorem recompose_exact (x : R) :
    (floor x : R) + (floor (minutesExact x) : R) / 60 + secondsExact x / 3600 = x := by
  unfold secondsExact minutesExact fract; grind

/-- No field reaches its carry: degrees in `[0, 29]` for `x ∈ [0, 30)`, minutes and seconds in
`[0, 59]`. -/
theorem dms_range (x : R) (h0 : 0 ≤ x) (h1 : x < 30) :
    0 ≤ (dms x).1 ∧ (dms x).1 ≤ 29 ∧ 0 ≤ (dms x).2.1 ∧ (dms x).2.1 ≤ 59 ∧
      0 ≤ (dms x).2.2 ∧ (dms x).2.2 ≤ 59 := by
  have := fract_nonneg x; have := fract_lt_one x
  have := fract_nonneg (minutesExact x); have := fract_lt_one (minutesExact x)
  have a := le_floor (n := 0) (x := x) (by grind)
  have b := floor_lt (n := 30) (x := x) (by grind)
  have c := le_floor (n := 0) (x := minutesExact x) (by unfold minutesExact; grind)
  have d := floor_lt (n := 60) (x := minutesExact x) (by unfold minutesExact; grind)
  have e := le_floor (n := 0) (x := secondsExact x + 1 / 2) (by unfold secondsExact; grind)
  simp only [dms, roundHalfUp]; omega

/-- The seconds are clamped exactly when the exact seconds are at least 59.5. -/
theorem dms_clamped_iff (x : R) : 59 < roundHalfUp (secondsExact x) ↔ 119 / 2 ≤ secondsExact x := by
  unfold roundHalfUp
  constructor
  · intro h; have := intCast_le (R := R) (show 60 ≤ floor (secondsExact x + 1 / 2) by omega)
    have := floor_le (secondsExact x + 1 / 2); grind
  · intro h; have := le_floor (n := 60) (x := secondsExact x + 1 / 2) (by grind); omega

/-- Recomposing the split value is within half an arcsecond when the seconds were not clamped. -/
theorem dms_error_unclamped (x : R) (h : secondsExact x < 119 / 2) :
    abs (((dms x).1 : R) + ((dms x).2.1 : R) / 60 + ((dms x).2.2 : R) / 3600 - x) ≤ 1 / 7200 := by
  have hs : (dms x).2.2 = roundHalfUp (secondsExact x) := by
    have : ¬ 59 < roundHalfUp (secondsExact x) := fun h' => by
      have := (dms_clamped_iff x).mp h'; grind
    simp only [dms]; omega
  have := recompose_exact x; have n := abs_le.mp (roundHalfUp_near (secondsExact x))
  rw [abs_le]; generalize hE : _ - x = E
  have : 3600 * E = (roundHalfUp (secondsExact x) : R) - secondsExact x := by
    rw [← hE, hs]; simp only [dms]; grind
  grind

/-- Always within one arcsecond (the clamp costs at most the other half). -/
theorem dms_error (x : R) :
    abs (((dms x).1 : R) + ((dms x).2.1 : R) / 60 + ((dms x).2.2 : R) / 3600 - x) ≤ 1 / 3600 := by
  by_cases h : secondsExact x < 119 / 2
  · have := dms_error_unclamped x h; grind
  · have hs : (dms x).2.2 = 59 := by
      have := (dms_clamped_iff x).mpr (by grind); simp only [dms]; omega
    have := recompose_exact x; have := (secondsExact_range x).2
    rw [abs_le]; generalize hE : _ - x = E
    have : 3600 * E = 59 - secondsExact x := by rw [← hE, hs]; simp only [dms]; grind
    grind

/-! ## Sign properties -/

/-- Element: Fire, Earth, Air, Water repeat every four signs. -/
def element (s : Fin 12) : Fin 4 := ⟨s.val % 4, Nat.mod_lt _ (by decide)⟩

/-- Modality: Cardinal, Fixed, Mutable repeat every three signs. -/
def modality (s : Fin 12) : Fin 3 := ⟨s.val % 3, Nat.mod_lt _ (by decide)⟩

/-- Polarity: Positive, Negative alternate. -/
def polarity (s : Fin 12) : Fin 2 := ⟨s.val % 2, Nat.mod_lt _ (by decide)⟩

/-- Trine signs share the element, square (and opposite) signs the modality, sextile signs the
polarity. -/
theorem sign_aspects : ∀ s : Fin 12, element (s + 4) = element s ∧
    modality (s + 3) = modality s ∧ polarity (s + 2) = polarity s := by decide

/-! ## Essential dignities

Planets: 0 Sun, 1 Moon, 2 Mercury, 3 Venus, 4 Mars, 5 Jupiter, 6 Saturn, 7 Uranus, 8 Neptune,
9 Pluto. Signs: 0 Aries … 11 Pisces. Rulerships (traditional plus the three modern rulers) and
exaltations after Ptolemy (Tetrabiblos I.17–19) and Lilly (Christian Astrology, 1647). -/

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
def exaltation : Fin 10 → Option (Fin 12 × Nat)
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
def strength : State → Int
  | .domicile => 5
  | .exaltation => 4
  | .peregrine => 0
  | .fall => -4
  | .detriment => -5

/-- Detriment and fall are domicile and exaltation seen from the opposite sign; neither ever
coincides with its counterpart. -/
theorem detriment_fall_opposite : ∀ p s,
    isDetriment p (opposite s) = isDomicile p s ∧ isFall p (opposite s) = isExalted p s ∧
      ¬ (isDomicile p s ∧ isDetriment p s) ∧ ¬ (isExalted p s ∧ isFall p s) := by decide

/-- The precedence order matters for Mercury only: exalted in Virgo, which it also rules (reads as
domicile), and in fall in Pisces, where it is also in detriment (reads as detriment). -/
theorem precedence_overlap :
    ∀ p s, ((isExalted p s || isFall p s) && (isDomicile p s || isDetriment p s)) =
      (p == 2 && (s == 5 || s == 11)) := by decide

end Spec.Zodiac
