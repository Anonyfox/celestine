import Mathlib

/-!
# Time scales (module 2): calendar part

Lifted unchanged in substance from `attic/formal/Celestine/Calendar.lean` (tag
rewrite-snapshot-2026-12-12). Integer day counts for the Julian and Gregorian calendars on a
March-based year (leap day last, so month prefixes are year-independent), the noon Julian Day
Number, the exact inverse `decode` and its round-trip proof, and the linear sub-day term
(hours ≥ 24 and time zones need no normalisation: `hour_rollover`).

Runtime forms: `noon` (forward) and `decode` (inverse) use only integer floor divisions by
positive constants, exact in binary64 for |values| < 2^53.
-/

namespace Spec.Time.Calendar


/-- March = 0, ..., February = 11. Moving leap day to the end of the
    year makes every month prefix independent of the year. -/
def monthStart (m : ℤ) := (153*m+2)/5

def leap (greg : Bool) (y : ℤ) : Bool :=
  y % 4 == 0 && (!greg || y % 100 != 0 || y % 400 == 0)

/-- Days preceding March 1, apart from the epoch constant. Euclidean
    division counts leap days on both sides of astronomical year zero. -/
def years (greg : Bool) (y : ℤ) :=
  365*y + y/4 + (if greg then y/400 - y/100 else 0)

theorem year_length (g : Bool) (y : ℤ) :
    years g (y+1) - years g y = 365 + (if leap g (y+1) then 1 else 0) := by
  cases g <;> simp [years, leap] <;> split <;> rename_i h <;> simp_all <;> omega

theorem cycle_julian (y : ℤ) : years false (y+4) = years false y + 1461 := by
  simp [years]; omega

theorem cycle_gregorian (y : ℤ) : years true (y+400) = years true y + 146097 := by
  simp [years]; omega

/-- Independent month lengths, March through January. February ends at
    the next year boundary, whose spacing is given by year_length. -/
theorem month_lengths : ∀ i : Fin 11, monthStart (i.val+1) - monthStart i.val =
    ([31,30,31,30,31,31,30,31,30,31,31] : List ℤ)[i.val]! := by decide

theorem february_start : monthStart 11 = 337 := by decide

/-- Noon JDN, expressed using a March-based year, month and one-based day. -/
def noon (g : Bool) (y m d : ℤ) :=
  years g y + monthStart m + d + (if g then 1721119 else 1721117)

theorem reform : noon false 1582 7 4 + 1 = noon true 1582 7 15 := by decide
theorem epoch : noon true 1999 10 1 = 2451545 := by decide
theorem jd_zero : noon false (-4713) 10 1 = 0 := by decide

/-- 30.6001*(m+4) takes exactly the same integer parts as the month
    prefix plus 122, on every month used by the conversion. -/
theorem month_floor : ∀ m : Fin 12,
    (306001*((m.val : ℤ)+4))/10000 = monthStart m.val + 122 := by decide

/-- Floor division lets us count skipped century days with one coefficient. -/
theorem skipped_centuries (y : ℤ) :
    (-3*(y/100))/4 = y/400 - y/100 := by omega

/-- The optimized forward kernel for integer civil dates. Its year
    multiplication is by 365.25 and the century correction uses an exact three-quarter factor. -/
theorem forward (g : Bool) (y d : ℤ) (m : Fin 12) :
    (1461*y)/4 + (306001*((m.val : ℤ)+4))/10000 + d +
      (if g then 2+(-3*(y/100))/4 else 0) + 1720995 = noon g y m.val d := by
  rw [month_floor, skipped_centuries]
  cases g <;> simp [noon, years] <;> omega

private def omitted (z : ℤ) :=
  let α := (4*z - 7468865)/146097
  α - α/4

private theorem omitted_mono {a b : ℤ} (h : a ≤ b) : omitted a ≤ omitted b := by
  dsimp only [omitted]
  have hdiv : (4*a-7468865)/146097 ≤ (4*b-7468865)/146097 := by omega
  omega

private theorem omitted_year_ends : ∀ i : Fin 400,
    let y : ℤ := i.val
    omitted (years true y + 1721120) = y/100-y/400-3 ∧
    omitted (years true (y+1) + 1721119) = y/100-y/400-3 := by
  set_option maxRecDepth 8192 in decide

/-- On every Gregorian civil day, the inverse restores exactly the
    century days dropped by the forward formula. Reduce to the monotone
    endpoints of 400 years, then lift by whole eras. -/
theorem inverse_gregorian_offset (y j : ℤ) (lo : 0 ≤ j)
    (hi : j < years true (y+1) - years true y) :
    omitted (years true y + j + 1721120) = y/100-y/400-3 := by
  let i : Fin 400 := ⟨(y%400).toNat, by omega⟩
  have h := omitted_year_ends i
  have hval : (i.val : ℤ) = y%400 := by dsimp [i]; omega
  dsimp only at h
  rw [hval] at h
  have h₁ : years true y = years true (y%400) + 146097*(y/400) := by simp [years]; omega
  have h₂ : years true (y+1) = years true (y%400+1) + 146097*(y/400) := by
    simp [years]; omega
  have hl := omitted_mono (a := years true (y%400)+1721120)
    (b := years true (y%400)+j+1721120) (by omega)
  have hu := omitted_mono (a := years true (y%400)+j+1721120)
    (b := years true (y%400+1)+1721119) (by omega)
  rw [h.1] at hl
  rw [h.2] at hu
  have period (z k : ℤ) : omitted (z + 146097*k) = omitted z + 3*k := by
    dsimp only [omitted]
    rw [show 4*(z+146097*k)-7468865 = (4*z-7468865)+(4*k)*146097 by ring,
      Int.add_mul_ediv_right _ _ (by decide)]
    omega
  rw [h₁, show years true (y%400)+146097*(y/400)+j+1721120 =
    (years true (y%400)+j+1721120)+146097*(y/400) by ring, period, le_antisymm hu hl]
  omega

/-- The inverse works in the March-based Julian year after restoring
    omitted century days. The two floor constants are the exact rationals
    used in the runtime expression (b - 122.1) / 365.25. -/
theorem inverse_year (y j : ℤ)
    (lo : 0 ≤ j) (hi : j < (1461*(y+1))/4 - (1461*y)/4) :
    (20*((1461*y)/4 + j + 1722642) - 2442)/7305 = y + 4716 := by omega

/-- After decoding the year, the remainder is 122 + prefix + day.
    This inverse month formula includes day 29 in a leap February. -/
theorem inverse_month : ∀ m : Fin 12, ∀ j : Fin 31,
    (j.val : ℤ) < (if m.val = 11 then 29 else monthStart (m.val+1)-monthStart m.val) →
    (10000*(123 + monthStart m.val + j.val))/306001 = (m.val : ℤ) + 4 := by decide

/-- Exact rational version of the decoder, returning March-based year,
    March-based month, and one-based day. -/
def decode (g : Bool) (z : ℤ) :=
  let b := z + (if g then 1 + omitted z else 0) + 1524
  let c := (20*b-2442)/7305
  let rem := b - (1461*c)/4
  let e := (10000*rem)/306001
  (c-4716, e-4, rem - (306001*e)/10000)

theorem round_trip (g : Bool) (y : ℤ) (m : Fin 12) (j : Fin 31)
    (month_ok : (j.val : ℤ) <
      (if m.val = 11 then 29 else monthStart (m.val+1)-monthStart m.val))
    (year_ok : monthStart m.val + j.val < years g (y+1)-years g y) :
    decode g (noon g y m.val (j.val+1)) = (y,(m.val : ℤ),(j.val : ℤ)+1) := by
  let t := monthStart m.val + (j.val : ℤ)
  have ht : 0 ≤ t := by dsimp [t, monthStart]; omega
  have ht' : t < (1461*(y+1))/4 - (1461*y)/4 := by
    have jul (v : ℤ) : 1461*v/4 = years false v := by
      simp [years]; omega
    rw [jul, jul, year_length]
    rw [year_length] at year_ok
    dsimp [t]
    cases g with
    | false => exact year_ok
    | true =>
      simp only [leap, Bool.not_true, Bool.false_or,
        Bool.not_false, Bool.true_or, Bool.and_true] at *
      split_ifs at * <;> simp_all <;> omega
  let z := noon g y m.val (j.val+1)
  have hb : z + (if g then 1 + omitted z else 0) + 1524 =
      (1461*y)/4 + t + 1722642 := by
    cases g with
    | false => dsimp [z, noon, years, t]; omega
    | true =>
      have hz : z = years true y + t + 1721120 := by dsimp [z,noon,t]; ring
      rw [hz, inverse_gregorian_offset y t ht year_ok]
      dsimp [years]; omega
  change decode g z = _
  dsimp only [decode]
  rw [hb, inverse_year y t ht ht']
  have hr : (1461*y)/4+t+1722642-(1461*(y+4716))/4 = 123+monthStart m.val+j.val := by
    dsimp [t]; omega
  rw [hr, inverse_month m j month_ok, month_floor m]
  simp only [Prod.mk.injEq]
  exact ⟨by omega, by omega, by omega⟩

/-- If a rounded quotient is within 1/d of the mathematical quotient, its
    floor is exact for integer inputs, provided exact divisions stay exact.
    q is the Euclidean quotient and r the nonnegative integer remainder. -/
theorem rounded_quotient_floor (q r d : ℤ) (x : ℝ)
    (hr : 0 ≤ r) (hrd : r < d)
    (herr : |x - ((q : ℝ) + (r : ℝ) / d)| < 1 / (d : ℝ))
    (hexact : r = 0 → x = q) : ⌊x⌋ = q := by
  by_cases hz : r = 0
  · rw [hexact hz, Int.floor_intCast]
  · have hd : (0 : ℝ) < d := by exact_mod_cast (show 0 < d by omega)
    have h₁ : (1 : ℝ) ≤ r := by exact_mod_cast (show 1 ≤ r by omega)
    have h₂ : (r : ℝ) ≤ d - 1 := by exact_mod_cast (show r ≤ d-1 by omega)
    obtain ⟨hl, hu⟩ := abs_lt.mp herr
    have d₁ : (1 : ℝ)/d ≤ r/d := div_le_div_of_nonneg_right h₁ hd.le
    have d₂ : (r : ℝ)/d ≤ (d-1)/d := div_le_div_of_nonneg_right h₂ hd.le
    have id : ((d : ℝ)-1)/d = 1 - 1/d := by rw [sub_div, div_self hd.ne']
    rw [id] at d₂
    exact Int.floor_eq_iff.mpr ⟨by linarith, by linarith⟩

/-- The sub-day term in the OCaml evaluation order, in days from local noon. -/
noncomputable def subday (h minute sec zone : ℝ) :=
  ((h-zone-12) + minute/60 + sec/3600)/24

theorem subday_seconds (h minute sec zone : ℝ) :
    86400 * subday h minute sec zone = (h-zone-12)*3600 + minute*60 + sec := by
  unfold subday; ring

theorem hour_rollover (h minute sec zone : ℝ) :
    subday (h+24) minute sec zone = subday h minute sec zone + 1 := by
  unfold subday; ring

/-- Recovering the midnight-based civil day from a noon integer and its
    signed remainder. Both half-day ties choose the later civil day. -/
theorem civil_day (n : ℤ) (r : ℝ) (low : -1 < r) (high : r < 1) :
    ⌊(n : ℝ)+r+1/2⌋ =
      n + (if 1/2 ≤ r then 1 else if r < -(1/2) then -1 else 0) := by
  split_ifs with h k <;> apply Int.floor_eq_iff.mpr <;> push_cast <;> constructor <;> linarith

end Spec.Time.Calendar
