import Celestine.Calendar
import Celestine.DeltaTFloat
import Mathlib.Tactic.NormNum

namespace Celestine.TimeArithmetic

open DeltaT.FloatAudit

/-- Subtracting the epoch in the century conversion is exactly reversible over ℝ. -/
theorem century_round_trip (jd t : ℝ) :
    2451545 + ((jd - 2451545) / 36525) * 36525 = jd ∧
    ((2451545 + t * 36525) - 2451545) / 36525 = t := by constructor <;> ring

theorem hour_degree_round_trip (hours deg : ℝ) :
    hours * 15 / 15 = hours ∧ deg / 15 * 15 = deg := by constructor <;> ring

theorem explicit_offset (jd seconds : ℝ) :
    (jd + seconds / 86400) - seconds / 86400 = jd := by ring

/-- Centered difference in TT days per UT day, with the offset measured in seconds. -/
theorem centered_rate (d : ℝ → ℝ) (u : ℝ) :
    let tt := fun t => t + d t / 86400
    (tt (u + 1/86400) - tt (u - 1/86400)) / (2/86400) =
      1 + (d (u + 1/86400) - d (u - 1/86400)) / 2 := by dsimp; ring

/-- IAU 1982 seconds polynomial. UT is a noon-based Julian date. -/
noncomputable def gmstSeconds (u t : ℝ) :=
  86400 * (u + 1/2) + 24110.54841 + 8640184.812866 * t +
    0.093104 * t^2 - 0.0000062 * t^3

theorem sidereal_turns (u t : ℝ) :
    u - ⌊u⌋ + (24110.54841/86400 + 0.5 + t * (8640184.812866/86400 +
      t * (0.093104/86400 - t * (0.0000062/86400)))) =
      gmstSeconds u t / 86400 - ⌊u⌋ := by unfold gmstSeconds; ring

theorem wrap_whole_turns (x : ℝ) (k : ℤ) :
    (x - k) - ⌊x - k⌋ = x - ⌊x⌋ := by rw [Int.floor_sub_intCast]; push_cast; ring

/-- Floating remainder uses the quotient truncated toward zero. For inputs
    strictly inside one turn the quotient is zero, including negative values. -/
theorem one_turn_remainder (x : ℝ) (h : |x| < 360) :
    let q := if x < 0 then ⌈x / 360⌉ else ⌊x / 360⌋
    x - (q : ℝ)*360 = x := by
  obtain ⟨hl,hu⟩ := abs_lt.mp h
  dsimp only
  split <;> rename_i sign
  · rw [show ⌈x/360⌉ = 0 by apply Int.ceil_eq_iff.mpr; push_cast; constructor <;> linarith]
    simp
  · rw [show ⌊x/360⌋ = 0 by apply Int.floor_eq_iff.mpr; push_cast; constructor <;> linarith]
    simp

/-- After adding 360 in binary64, even a result rounded to exactly 720
    has a representative in [0,360) with no further remainder operation. -/
theorem normalize_shifted (s : ℝ) (hs : 0 ≤ s ∧ s ≤ 720) :
    let r := if 720 ≤ s then 0 else if 360 ≤ s then s-360 else s
    0 ≤ r ∧ r < 360 ∧ ∃ k : ℤ, s = r + k*360 := by
  dsimp only
  split
  · refine ⟨by norm_num, by norm_num, 2, ?_⟩; push_cast; linarith
  · split
    · refine ⟨by linarith, by linarith, 1, ?_⟩; push_cast; ring
    · exact ⟨hs.1, by linarith, 0, by simp⟩

/-- Calendar minutes are split before adding the day origin. Integer floor
    gives the minute and the fraction gives seconds for either sign of m. -/
theorem clock_split (m : ℝ) (civil : ℤ) (hc : 0 ≤ civil ∧ civil < 1440) :
    let hour := civil / 60
    let minute := civil - hour*60
    let sec := (m-⌊m⌋)*60
    0 ≤ hour ∧ hour < 24 ∧ 0 ≤ minute ∧ minute < 60 ∧
      0 ≤ sec ∧ sec < 60 ∧ (hour:ℝ)*3600 + minute*60 + sec =
        ((civil:ℝ) + (m-⌊m⌋))*60 := by
  dsimp only
  refine ⟨by omega, by omega, by omega, by omega, ?_, ?_, ?_⟩
  · linarith [Int.floor_le m]
  · linarith [Int.lt_floor_add_one m]
  · push_cast; ring

/-- The civil minute and day selected together reconstruct the original
    noon-based JD, also on the two half-day boundaries. -/
theorem decode_clock (n : ℤ) (r : ℝ) (low : -1 < r) (high : r < 1) :
    let shift : ℤ := if 1/2 ≤ r then 1 else if r < -(1/2) then -1 else 0
    let m := ⌊r*1440⌋ + 720 - 1440*shift
    let sec := (r*1440-⌊r*1440⌋)*60
    0 ≤ m ∧ m < 1440 ∧
      (n+shift:ℤ)-(1/2:ℝ) + ((m:ℝ)*60+sec)/86400 = (n:ℝ)+r := by
  dsimp only
  have bounds (l h : ℤ) (hl : (l:ℝ) ≤ r*1440) (hh : r*1440 < (h:ℝ)) :
      l ≤ ⌊r*1440⌋ ∧ ⌊r*1440⌋ < h := ⟨Int.le_floor.mpr hl, Int.floor_lt.mpr hh⟩
  split_ifs
  · have := bounds 720 1440 (by push_cast; linarith) (by push_cast; linarith)
    refine ⟨by omega, by omega, ?_⟩; push_cast; ring
  · have := bounds (-1440) (-720) (by push_cast; linarith) (by push_cast; linarith)
    refine ⟨by omega, by omega, ?_⟩; push_cast; ring
  · have := bounds (-720) 720 (by push_cast; linarith) (by push_cast; linarith)
    refine ⟨by omega, by omega, ?_⟩; push_cast; ring

/-- The hundredth quotient in the Gregorian century correction cannot
    cross an integer for a signed 32-bit civil year (including its preceding
    March year). An exactly representable integral quotient rounds to itself. -/
theorem century_floor (y : ℤ) (x : ℝ) (low : -2147483649 ≤ y) (high : y ≤ 2147483647)
    (rnd : Rounded ((y:ℝ)/100) x) (integral : y%100 = 0 → x = (y/100 : ℤ)) :
    ⌊x⌋ = y/100 := by
  apply Calendar.rounded_quotient_floor (y/100) (y%100) 100 x (by omega) (by omega) _ integral
  have split : (y:ℝ)/100 = (y/100 : ℤ) + (y%100 : ℤ)/100 := by
    have id : (y:ℝ) = (y/100 : ℤ)*100 + (y%100 : ℤ) := by
      exact_mod_cast (show y = y/100*100 + y%100 by omega)
    linarith
  norm_num only [Int.cast_ofNat]
  rw [←split]
  have yl : -(2147483649 : ℝ) ≤ y := by exact_mod_cast low
  have yh : (y:ℝ) ≤ 2147483647 := by exact_mod_cast high
  have m : |(y:ℝ)/100| ≤ 22000000 := abs_le.mpr ⟨by linarith, by linarith⟩
  norm_num [Rounded,u,tiny] at rnd
  linarith

/-- All twelve forward month products stay inside the correct floor bin,
    even allowing an absolute product error of one millionth of a day. -/
theorem month_product (m : Fin 12) (x : ℝ)
    (rnd : |x - 30.6001*((m.val:ℝ)+4)| ≤ 1/1000000) :
    ⌊x⌋ = Calendar.monthStart m.val + 122 := by
  have sep : ∀ i : Fin 12,
      let q := Calendar.monthStart i.val + 122
      1000000*q + 1 ≤ 30600100*((i.val:ℤ)+4) ∧
        30600100*((i.val:ℤ)+4) + 1 < 1000000*(q+1) := by decide
  obtain ⟨l,r⟩ := sep m
  have l' : 1000000*((Calendar.monthStart m.val:ℝ)+122)+1 ≤ 30600100*((m.val:ℝ)+4) := by
    exact_mod_cast l
  have r' : 30600100*((m.val:ℝ)+4)+1 < 1000000*((Calendar.monthStart m.val:ℝ)+122+1) := by
    exact_mod_cast r
  obtain ⟨rl,rh⟩ := abs_le.mp rnd
  apply Int.floor_eq_iff.mpr
  push_cast
  constructor <;> linarith

theorem unix_days (y m d : ℤ) :
    365*y + y/4 - y/100 + y/400 + ((153*m+2)/5 + d - 1) - 719468 =
      Calendar.noon true y m d - 2440588 := by
  simp [Calendar.noon, Calendar.years, Calendar.monthStart]; omega


/-- Production Horner graph, including coefficient rounding and the
    subtraction/division forming centuries. The bound is in turns before wrap. -/
def driftGraph : E :=
  let t := E.div (.diff 2451545) 36525
  let c := fun x => E.div (.lit x) 86400
  .plus (.plus (c 24110.54841) (.lit (1/2))) (.times t
    (.plus (c 8640184.812866) (.times t
      (.plus (c 0.093104) (.neg (.times t (c 0.0000062)))))))

theorem drift_error (jd result : ℝ) (lo : 2305447 ≤ jd) (hi : jd ≤ 2634167)
    (run : Runs jd driftGraph result) :
    |result - ideal jd driftGraph| ≤ 1 / 10^12 := by
  have bound := (graph_error 2305447 2634167 jd (by simpa using lo) (by simpa using hi) run).2
  have cert : (box 2305447 2634167 driftGraph).err ≤ (1/10^12 : ℚ) := by decide +kernel
  have realCert := Rat.cast_le (K := ℝ) |>.mpr cert
  exact bound.trans (by simpa using realCert)

theorem drift_model (jd : ℝ) :
    ideal jd driftGraph = gmstSeconds jd ((jd-2451545)/36525) / 86400 - jd := by
  simp [driftGraph, ideal, gmstSeconds]; ring

/-- Rounding near the meridian may change which side of zero the output is
    on. Circular error still obeys the unwrapped error budget. -/
theorem wrapped_error (a b e : ℝ) (h : |a-b| ≤ e) :
    ∃ k : ℤ, |((a-⌊a⌋)*360 - (b-⌊b⌋)*360) - k*360| ≤ e*360 := by
  refine ⟨⌊b⌋-⌊a⌋, ?_⟩
  push_cast
  rw [show (a-⌊a⌋)*360-(b-⌊b⌋)*360-((⌊b⌋:ℝ)-⌊a⌋)*360 = (a-b)*360 by ring, abs_mul]
  simpa using mul_le_mul_of_nonneg_right h (by norm_num : (0:ℝ) ≤ 360)

/-- Circular error of the complete GMST kernel on the bounded JD domain.
    fracJD is exact there (integer floor and JD have the same binary grid).
    Allow rounding at each subsequent subtraction, addition and scaling. -/
theorem gmst_error (jd drift turns frac deg : ℝ)
    (lo : 2305447 ≤ jd) (hi : jd ≤ 2634167) (run : Runs jd driftGraph drift)
    (combine : Rounded ((jd-⌊jd⌋)+drift) turns)
    (reduce : Rounded (turns-⌊turns⌋) frac) (scale : Rounded (frac*360) deg) :
    ∃ k : ℤ, |deg - (gmstSeconds jd ((jd-2451545)/36525)/86400 -
        ⌊gmstSeconds jd ((jd-2451545)/36525)/86400⌋)*360 - k*360| ≤ 1/10^9 := by
  let idealTurns := gmstSeconds jd ((jd-2451545)/36525)/86400
  have driftErr := drift_error jd drift lo hi run
  rw [drift_model] at driftErr
  have b := (graph_error 2305447 2634167 jd (by simpa using lo) (by simpa using hi) run).1
  have cert : (box 2305447 2634167 driftGraph).size ≤ (510 : ℚ) := by decide +kernel
  have mag : |ideal jd driftGraph| ≤ 510 := b.trans (by exact_mod_cast cert)
  rw [drift_model] at mag
  have tf := Int.floor_le turns
  have jh := Int.lt_floor_add_one jd
  have th := Int.lt_floor_add_one turns
  have dmag : |(jd-⌊jd⌋)+drift| ≤ 512 := by
    obtain ⟨l,h⟩ := abs_le.mp driftErr
    obtain ⟨l',h'⟩ := abs_le.mp mag
    exact abs_le.mpr ⟨by linarith [Int.floor_le jd], by linarith⟩
  have roundBound {x y : ℝ} {M : ℝ} (h : Rounded x y) (m : |x| ≤ M) :
      |y-x| ≤ M/2^53 + 1/2^100 := by
    unfold Rounded at h
    norm_num [u,tiny] at h ⊢
    linarith
  have a := abs_le.mp (roundBound combine dmag)
  have f := abs_le.mp (roundBound reduce (show |turns-⌊turns⌋| ≤ 1 by
    exact abs_le.mpr ⟨by linarith, by linarith⟩))
  have g := abs_le.mp (roundBound scale (show |frac*360| ≤ 361 by
    exact abs_le.mpr ⟨by linarith, by linarith⟩))
  obtain ⟨l,h⟩ := abs_le.mp driftErr
  refine ⟨⌊idealTurns⌋-⌊jd⌋-⌊turns⌋, ?_⟩
  dsimp only [idealTurns]
  push_cast
  exact abs_le.mpr ⟨by linarith, by linarith⟩

/-- The first UTC second whose local clock has reached target, with one
    offset change at cut. This includes forward gaps and backward folds. -/
theorem midnight_boundary (target before after cut : ℤ) :
    let first := target - before
    let second := target - after
    let answer := if first < cut then first else max cut second
    let clock := fun t => t + (if t < cut then before else after)
    target ≤ clock answer ∧ ∀ t < answer, clock t < target := by
  dsimp
  constructor
  · split_ifs <;> omega
  · intro t ht; split_ifs at * <;> omega

/-- A gap is strictly bracketed on the left by the trial using the new
    offset. The initial full-day sentinel need not be searched again. -/
theorem gap_bracket (target before after cut : ℤ)
    (h₁ : cut ≤ target - before) (h₂ : target - after < cut) :
    target - after < cut ∧ cut ≤ target - before ∧
      (target - before) - (target - after) = after - before := by omega

/-- Exact integer-second bisection, using only an offset-change predicate. -/
def firstChange (changed : ℤ → Bool) (lo hi : ℤ) : ℤ :=
  if hi - lo ≤ 1 then hi else
    let mid := (lo + hi) / 2
    if changed mid then firstChange changed lo mid else firstChange changed mid hi
termination_by (hi-lo).toNat
decreasing_by all_goals omega

theorem firstChange_eq (p : ℤ → Bool) (lo hi cut : ℤ)
    (hlo : lo < cut) (hhi : cut ≤ hi)
    (hp : ∀ i, lo ≤ i → i ≤ hi → (p i = true ↔ cut ≤ i)) :
    firstChange p lo hi = cut := by
  rw [firstChange]
  split
  · omega
  · dsimp only
    split <;> rename_i h
    · apply firstChange_eq p lo ((lo+hi)/2) cut hlo
      · exact (hp _ (by omega) (by omega)).mp h
      · intro i hl hh; exact hp i hl (by omega)
    · refine firstChange_eq p ((lo+hi)/2) hi cut ?_ hhi ?_
      · exact lt_of_not_ge (fun ge => h ((hp _ (by omega) (by omega)).mpr ge))
      · intro i hl hh; exact hp i (by omega) hh
termination_by (hi-lo).toNat
decreasing_by all_goals omega

/-- The actual two-probe resolver, including its initial left sentinel,
    both fixed points, and the gap bisection. Offsets form a step at cut. -/
theorem resolve_boundary (target old new cut : ℤ)
    (bound : old ≤ 86400 ∧ new ≤ 86400) :
    let offset := fun t => if t < cut then old else new
    let before := offset (target-86400)
    let candidate := target-before
    let after := offset candidate
    let other := target-after
    (if after = before then candidate else if offset other = after then other
      else firstChange (fun t => decide (offset t ≠ before)) other candidate) =
      (if target-old < cut then target-old else max cut (target-new)) := by
  dsimp only
  by_cases left : target-86400 < cut
  · simp only [if_pos left]
    by_cases c : target-old < cut
    · simp [c]
    · simp only [if_neg c]
      by_cases same : new = old
      · subst new; simp; omega
      · simp only [if_neg same]
        by_cases o : target-new < cut
        · simp only [if_pos o, if_neg (Ne.symm same)]
          rw [firstChange_eq _ _ _ cut o (by omega)]
          · omega
          · intro i _ _; by_cases h : i < cut <;> simp [h, same]; omega
        · simp [o]; omega
  · have c : ¬target-new < cut := by omega
    have d : ¬target-old < cut := by omega
    simp [left, c, d]; omega

/-- All the local-day bisection operands, including the sum before
    halving the midpoint, fit the exact integer range of binary64. -/
theorem second_grid (y m d lo hi : ℤ)
    (hy : -271821 ≤ y ∧ y ≤ 275759) (hm : 0 ≤ m ∧ m < 12)
    (hd : 1 ≤ d ∧ d ≤ 31)
    (hl : (Calendar.noon true y m d - 2440588)*86400 - 86400 ≤ lo)
    (hh : hi ≤ (Calendar.noon true y m d - 2440588)*86400 + 172800)
    (ord : lo ≤ hi) : -(2^53) ≤ lo+hi ∧ lo+hi ≤ 2^53 := by
  simp [Calendar.noon, Calendar.years, Calendar.monthStart] at hl hh
  omega

/-- Above 28 the validator consults the month table, whose smallest
    entry for a valid month is February in a common year. -/
theorem valid_day_fast (length day : ℤ) (h : 28 ≤ length) :
    (1 ≤ day ∧ (day ≤ 28 ∨ day ≤ length)) ↔ 1 ≤ day ∧ day ≤ length := by omega

/-- Leap counting and explicit month validation both use the same
    Gregorian cycle, also for astronomical years before zero. -/
theorem leap_cycle (y : ℤ) : Calendar.leap true (y+400) = Calendar.leap true y := by
  simp [Calendar.leap, Int.add_emod]

/-- POSIX M.m.w.d uses week 5 for the last occurrence in a month.
    The input first is the zero-based index of the first matching weekday. -/
def weekIndex (first week length : ℤ) : ℤ :=
  let index := first + 7*(week-1)
  if length ≤ index then index-7 else index

theorem week_index (first week length : ℤ)
    (hf : 0 ≤ first ∧ first < 7) (hw : 1 ≤ week ∧ week ≤ 5)
    (hm : 28 ≤ length ∧ length ≤ 31) :
    let i := weekIndex first week length
    0 ≤ i ∧ i < length ∧ (i - first) % 7 = 0 ∧
      (week < 5 → i = first + 7*(week-1)) ∧ (week = 5 → length ≤ i+7) := by
  unfold weekIndex; dsimp; split <;> omega

/-- The proleptic Gregorian inverse used by TZif recurring rules works
    in whole 400-year eras. Leap corrections on the final day are essential. -/
private def eraYear (d : ℤ) := (d - d/1460 + d/36524 - d/146096)/365

private theorem eraYear_mono (a b : ℤ) (ab : a ≤ b) : eraYear a ≤ eraYear b := by
  have grouped (x : ℤ) : x/146096 = x/36524/4 := by omega
  unfold eraYear
  rw [grouped a, grouped b]
  have first : a-a/1460 ≤ b-b/1460 := by
    rcases eq_or_lt_of_le ab with rfl|lt <;> omega
  have ab' : a/36524 ≤ b/36524 := by omega
  have second : a/36524-a/36524/4 ≤ b/36524-b/36524/4 := by
    rcases eq_or_lt_of_le ab' with eq|lt <;> omega
  omega

theorem zone_year (y j : ℤ) (low : 0 ≤ j) (high : j < Calendar.years true (y+1)-Calendar.years true y) :
    let d := Calendar.years true y + j
    let era := d/146097
    let days := d-era*146097
    let within := eraYear days
    let doy := days-(365*within+within/4-within/100)
    era*400 + within + (if 306 ≤ doy then 1 else 0) = y + (if 306 ≤ j then 1 else 0) := by
  have ends : ∀ i : Fin 400,
      let a := Calendar.years true i.val
      let b := Calendar.years true ((i.val:ℤ)+1)-1
      0 ≤ a ∧ b < 146097 ∧ eraYear a = i.val ∧ eraYear b = i.val := by
    set_option maxRecDepth 8192 in decide +kernel
  let i : Fin 400 := ⟨(y%400).toNat, by omega⟩
  have iv : (i.val:ℤ) = y%400 := by dsimp [i]; omega
  have cert := ends i
  dsimp only at cert
  rw [iv] at cert
  have id : Calendar.years true y = Calendar.years true (y%400) + 146097*(y/400) := by
    simp [Calendar.years]; omega
  have id' : Calendar.years true (y+1) = Calendar.years true (y%400+1) + 146097*(y/400) := by
    simp [Calendar.years]; omega
  have last : Calendar.years true (y%400)+j ≤ Calendar.years true (y%400+1)-1 := by omega
  have first : Calendar.years true (y%400) ≤ Calendar.years true (y%400)+j := by omega
  have le := eraYear_mono _ _ first
  have ge := eraYear_mono _ _ last
  have exactYear : eraYear (Calendar.years true (y%400)+j) = y%400 := by omega
  have era : (Calendar.years true y+j)/146097 = y/400 := by omega
  have rem : Calendar.years true y+j-y/400*146097 = Calendar.years true (y%400)+j := by omega
  dsimp only
  rw [era, rem, exactYear]
  simp [Calendar.years]
  omega

/-- TZif's upper bound returns the interval after the last transition
    ≤ query. cut is the count of such transitions in a sorted table.
    The equality branch selects the new offset at the transition second. -/
def upper (past : ℕ → Bool) (lo hi : ℕ) : ℕ :=
  if lo < hi then
    let m := (lo+hi)/2
    if past m then upper past (m+1) hi else upper past lo m
  else lo
termination_by hi-lo
decreasing_by all_goals omega

theorem upper_eq (past : ℕ → Bool) (lo hi cut : ℕ) (hl : lo ≤ cut) (hh : cut ≤ hi)
    (hs : ∀ i, lo ≤ i → i < hi → (past i = true ↔ i < cut)) :
    upper past lo hi = cut := by
  rw [upper]; split
  · dsimp only; split <;> rename_i h
    · refine upper_eq past _ _ cut ?_ hh ?_
      · have := (hs _ (by omega) (by omega)).mp h; omega
      · intro i l r; exact hs i (by omega) r
    · refine upper_eq past _ _ cut hl ?_ ?_
      · exact le_of_not_gt (fun lt => h ((hs _ (by omega) (by omega)).mpr lt))
      · intro i l r; exact hs i l (by omega)
  · omega
termination_by hi-lo
decreasing_by all_goals omega

end Celestine.TimeArithmetic
