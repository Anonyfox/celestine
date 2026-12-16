import Spec.Reals

/-!
# Time scales (module 2): calendar part

Integer day counts for the Julian and Gregorian calendars on a March-based year (leap day last,
so month prefixes are year-independent), the noon Julian Day Number `noon`, its exact inverse
`decode` (`round_trip`), and the linear sub-day term (hours ≥ 24 and time zones need no
normalisation: `hour_rollover`).

Runtime forms use only floor divisions by positive constants, exact in binary64 for
|values| < 2^53 (`rounded_quotient_floor`).
-/

namespace Spec.Time.Calendar

open Reals Classical

/-- Day of the year at which March-based month `m` starts (March = 0, …, February = 11). -/
def monthStart (m : Int) : Int := (153 * m + 2) / 5

def leap (greg : Bool) (y : Int) : Bool :=
  y % 4 == 0 && (!greg || y % 100 != 0 || y % 400 == 0)

/-- Days preceding March 1 of year `y`, apart from the epoch constant. Euclidean division counts
    leap days on both sides of astronomical year zero. -/
def years (greg : Bool) (y : Int) : Int :=
  365 * y + y / 4 + (if greg then y / 400 - y / 100 else 0)

theorem year_length (g : Bool) (y : Int) :
    years g (y + 1) - years g y = 365 + (if leap g (y + 1) then 1 else 0) := by
  cases g <;> simp [years, leap] <;> split <;> simp_all <;> omega

/-- Month lengths March through January; February ends at the year boundary (`year_length`). -/
theorem month_lengths : ∀ i : Fin 11, monthStart (i.val + 1) - monthStart i.val =
    ([31, 30, 31, 30, 31, 31, 30, 31, 30, 31, 31] : List Int)[i.val]! := by decide

/-- Noon JDN of March-based year `y`, month `m`, one-based day `d`. -/
def noon (g : Bool) (y m d : Int) : Int :=
  years g y + monthStart m + d + (if g then 1721119 else 1721117)

/-- 1582 October 4 (Julian) is followed by October 15 (Gregorian). -/
theorem reform : noon false 1582 7 4 + 1 = noon true 1582 7 15 := by decide
theorem epoch : noon true 1999 10 1 = 2451545 := by decide
theorem jd_zero : noon false (-4713) 10 1 = 0 := by decide

/-- `⌊30.6001 (m + 4)⌋` is the month prefix plus 122 on every month. -/
theorem month_floor : ∀ m : Fin 12,
    (306001 * ((m.val : Int) + 4)) / 10000 = monthStart m.val + 122 := by decide

private def omitted (z : Int) : Int :=
  let α := (4 * z - 7468865) / 146097
  α - α / 4

private theorem omitted_mono {a b : Int} (h : a ≤ b) : omitted a ≤ omitted b := by
  simp only [omitted]
  have : (4 * a - 7468865) / 146097 ≤ (4 * b - 7468865) / 146097 := Int.ediv_le_ediv (by decide) (by omega)
  omega

private theorem omitted_period (z k : Int) : omitted (z + 146097 * k) = omitted z + 3 * k := by
  have : (4 * (z + 146097 * k) - 7468865) / 146097 = (4 * z - 7468865) / 146097 + 4 * k := by
    rw [show 4 * (z + 146097 * k) - 7468865 = 4 * z - 7468865 + 4 * k * 146097 by omega]
    exact Int.add_mul_ediv_right _ _ (by decide)
  simp only [omitted]; omega

private theorem omitted_year_ends : ∀ i : Fin 400,
    omitted (years true i.val + 1721120) = (i.val : Int) / 100 - (i.val : Int) / 400 - 3 ∧
    omitted (years true (i.val + 1) + 1721119) = (i.val : Int) / 100 - (i.val : Int) / 400 - 3 := by
  set_option maxRecDepth 8192 in decide

/-- On every Gregorian day the inverse restores exactly the century days the forward count
    dropped: true at both ends of each of 400 years, monotone between, periodic by eras. -/
private theorem omitted_gregorian (y j : Int) (lo : 0 ≤ j)
    (hi : j < years true (y + 1) - years true y) :
    omitted (years true y + j + 1721120) = y / 100 - y / 400 - 3 := by
  have h := omitted_year_ends ⟨(y % 400).toNat, by omega⟩
  have hv : (((y % 400).toNat : Nat) : Int) = y % 400 := by omega
  simp only [hv] at h
  have h₁ : years true y = years true (y % 400) + 146097 * (y / 400) := by simp [years]; omega
  have h₂ : years true (y + 1) = years true (y % 400 + 1) + 146097 * (y / 400) := by
    simp [years]; omega
  have hl := omitted_mono (a := years true (y % 400) + 1721120)
    (b := years true (y % 400) + j + 1721120) (by omega)
  have hu := omitted_mono (a := years true (y % 400) + j + 1721120)
    (b := years true (y % 400 + 1) + 1721119) (by omega)
  rw [h.1] at hl; rw [h.2] at hu
  have := omitted_period (years true (y % 400) + j + 1721120) (y / 400)
  rw [show years true y + j + 1721120 = years true (y % 400) + j + 1721120 + 146097 * (y / 400) by
    omega, this]
  omega

/-- Inverse of `noon`: March-based year, March-based month, one-based day. -/
def decode (g : Bool) (z : Int) : Int × Int × Int :=
  let b := z + (if g then 1 + omitted z else 0) + 1524
  let c := (20 * b - 2442) / 7305
  let rem := b - (1461 * c) / 4
  let e := (10000 * rem) / 306001
  (c - 4716, e - 4, rem - (306001 * e) / 10000)

private theorem inverse_month : ∀ m : Fin 12, ∀ j : Fin 31,
    (j.val : Int) < (if m.val = 11 then 29 else monthStart (m.val + 1) - monthStart m.val) →
    (10000 * (123 + monthStart m.val + j.val)) / 306001 = (m.val : Int) + 4 := by decide

/-- `decode` inverts `noon` on every valid day (day `j + 1` of month `m` in year `y`). -/
theorem round_trip (g : Bool) (y : Int) (m : Fin 12) (j : Fin 31)
    (month_ok : (j.val : Int) <
      (if m.val = 11 then 29 else monthStart (m.val + 1) - monthStart m.val))
    (year_ok : monthStart m.val + j.val < years g (y + 1) - years g y) :
    decode g (noon g y m.val (j.val + 1)) = (y, (m.val : Int), (j.val : Int) + 1) := by
  have hm : 0 ≤ monthStart m.val := by simp only [monthStart]; omega
  have hj : 0 ≤ (j.val : Int) := by omega
  have hb : noon g y m.val (j.val + 1) + (if g then 1 + omitted (noon g y m.val (j.val + 1)) else 0)
      + 1524 = (1461 * y) / 4 + (monthStart m.val + j.val) + 1722642 := by
    cases g with
    | false => simp [noon, years]; omega
    | true =>
      have := omitted_gregorian y (monthStart m.val + j.val) (by omega) year_ok
      simp only [noon, if_true] at this ⊢
      rw [show years true y + monthStart m.val + (j.val + 1) + 1721119
        = years true y + (monthStart m.val + j.val) + 1721120 by omega, this]
      simp [years]; omega
  have hlen : years g (y + 1) - years g y ≤ (1461 * (y + 1)) / 4 - (1461 * y) / 4 := by
    have jul (v : Int) : 1461 * v / 4 = 365 * v + v / 4 := by omega
    rw [jul, jul]; cases g <;> simp [years] <;> omega
  have hy : (20 * ((1461 * y) / 4 + (monthStart m.val + j.val) + 1722642) - 2442) / 7305
      = y + 4716 := by omega
  simp only [decode]
  rw [hb, hy]
  have hr : (1461 * y) / 4 + (monthStart m.val + j.val) + 1722642 - (1461 * (y + 4716)) / 4
      = 123 + monthStart m.val + j.val := by omega
  rw [hr, inverse_month m j month_ok, month_floor m]
  simp only [Prod.mk.injEq]; omega

variable {R : Type} [Reals R]

/-- The floor of a float quotient is exact: if `x` is within `1/d` of `q + r/d` (Euclidean
    quotient `q`, remainder `0 ≤ r < d`) and exact when `r = 0`, then `⌊x⌋ = q`. -/
theorem rounded_quotient_floor (q r d : Int) (x : R) (hr : 0 ≤ r) (hrd : r < d)
    (herr : abs (x - ((q : R) + (r : R) / d)) < 1 / (d : R)) (hexact : r = 0 → x = q) :
    floor x = q := by
  by_cases hz : r = 0
  · exact floor_eq (by rw [hexact hz]; grind) (by rw [hexact hz]; grind)
  · have hd : (0 : R) < d := by have := intCast_lt (R := R) (show 0 < d by omega); grind
    have h₁ := div_le_div (intCast_lt (R := R) (show 0 < r by omega)) hd
    have h₂ := div_le_div (intCast_lt (R := R) (show r < d by omega)) hd
    have := le_abs (x - ((q : R) + (r : R) / d))
    have e : ((r : R) + 1) / d = r / d + 1 / d := by grind
    have e' : (d : R) / d = 1 := by grind
    exact floor_eq (by grind) (by grind)

/-- The sub-day term in days from local noon, as the engine evaluates it. -/
def subday (h mi s zone : R) : R := ((h - zone - 12) + mi / 60 + s / 3600) / 24

theorem hour_rollover (h mi s zone : R) : subday (h + 24) mi s zone = subday h mi s zone + 1 := by
  unfold subday; grind

/-- The midnight-based civil day from a noon day number `n` and a signed remainder `r`; both
    half-day ties choose the later day. -/
theorem civil_day (n : Int) (r : R) (low : -1 < r) (high : r < 1) :
    floor ((n : R) + r + 1 / 2) = n + (if 1 / 2 ≤ r then 1 else if r < -(1 / 2) then -1 else 0) := by
  split
  · exact floor_eq (by grind) (by grind)
  · split
    · exact floor_eq (by grind) (by grind)
    · exact floor_eq (by grind) (by grind)

end Spec.Time.Calendar
