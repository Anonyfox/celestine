import Celestine.TimeArithmetic

namespace Celestine.TimeEncoding

open DeltaT.FloatAudit

set_option exponentiation.threshold 2048

private theorem round_le {x y m : ℝ} (h : Rounded x y) (bound : |x| ≤ m) :
    |y-x| ≤ m/2^53 + 1/2^100 := by
  norm_num [Rounded,u,tiny] at h ⊢
  linarith

/-- Absolute reconstruction error in seconds of the fractional JD decoder.
    The integer civil shift cancels even if rounding selects the next minute. -/
theorem decode_seconds (r m f s : ℝ) (shift : ℤ)
    (hr : |r| ≤ 1) (hm : Rounded (r*1440) m)
    (hf : Rounded (m-⌊m⌋) f) (hs : Rounded (f*60) s) :
    let sec := if s ≥ 60 then 60-1/2^47 else s
    |((shift:ℝ)-1/2)*86400 + (⌊m⌋+720-1440*(shift:ℝ))*60 + sec - r*86400| <
      11/10^12 := by
  have em := abs_le.mp (round_le hm (show |r*1440| ≤ 1440 by
    rw [abs_mul]; norm_num; linarith))
  have fl := Int.floor_le m
  have fu := Int.lt_floor_add_one m
  have ef := abs_le.mp (round_le hf (show |m-⌊m⌋| ≤ 1 by
    exact abs_le.mpr ⟨by linarith, by linarith⟩))
  have es := abs_le.mp (round_le hs (show |f*60| ≤ 61 by
    exact abs_le.mpr ⟨by linarith, by linarith⟩))
  dsimp only
  split <;> apply abs_lt.mpr <;> constructor <;> linarith

/-- A finite binary64 is a signed significand times a power of two,
    measured in units of the least subnormal 2^-1074. Near either half-day
    threshold every smaller representable input is at least 2^-54 away. -/
theorem significand_gap (m : ℤ) (e scale : ℕ) (a : ℤ) (mant : |m| < 2^53)
    (half : a = 2^53 ∨ a = -(2^53)) (below : m*2^e < a*2^scale) :
    m*2^e ≤ a*2^scale-2^scale := by
  by_cases small : e ≤ scale
  · have pow : (2:ℤ)^e ≤ 2^scale := pow_le_pow_right₀ (by decide) small
    have mag := mul_le_mul (show |m| ≤ 2^53-1 by omega) pow (by positivity) (by norm_num)
    have bound : |m*2^e| ≤ (2^53-1)*2^scale := by simpa [abs_mul] using mag
    obtain ⟨l,h⟩ := abs_le.mp bound
    rcases half with rfl|rfl <;> linarith [show (0:ℤ) < 2^scale by positivity]
  · have eq : e = scale + (e-scale) := by omega
    rw [eq, pow_add] at below ⊢
    rw [show m*(2^scale*2^(e-scale)) = (m*2^(e-scale))*2^scale by ring] at below ⊢
    have less : m*2^(e-scale) < a := lt_of_mul_lt_mul_right below (by positivity)
    linarith only [mul_le_mul_of_nonneg_right (show m*2^(e-scale) ≤ a-1 by omega)
      (by positivity : (0:ℤ) ≤ 2^scale)]

/-- Nearest rounding at either midnight threshold cannot send a smaller
    input to that threshold. The predecessor of ±720 is one 2^-43 step away. -/
private theorem before_boundary (r c m : ℝ) (gap : r ≤ c-1/2^54)
    (nearest : |m-r*1440| ≤ |c*1440-1/2^43-r*1440|) : m < c*1440 := by
  by_contra! h
  have l := le_abs_self (m-r*1440)
  by_cases side : 0 ≤ c*1440-1/2^43-r*1440
  · rw [abs_of_nonneg side] at nearest; linarith
  · rw [abs_of_neg (lt_of_not_ge side)] at nearest; linarith

theorem decoded_minute_range (r : ℝ) (mantissa : ℤ) (e : ℕ)
    (mant : |mantissa| < 2^53) (repr : r = (mantissa:ℝ)*2^e/2^1074)
    (domain : |r| ≤ 1) (round : ℝ → ℝ) (mono : Monotone round)
    (fixed : ∀ i : ℤ, |i| ≤ 1440 → round i = i)
    (near : ∀ c ∈ [(-1/2:ℝ),1/2], |round (r*1440)-r*1440| ≤ |c*1440-1/2^43-r*1440|) :
    let shift : ℤ := if 1/2 ≤ r then 1 else if r < -(1/2) then -1 else 0
    let minute := ⌊round (r*1440)⌋ + 720 - 1440*shift
    0 ≤ minute ∧ minute < 1440 := by
  have tight (a : ℤ) (ha : a=2^53 ∨ a= -(2^53)) (h : r < (a:ℝ)/2^54) :
      r ≤ (a:ℝ)/2^54 - 1/2^54 := by
    rw [repr] at h ⊢
    have raw : (mantissa:ℝ)*2^e < (a:ℝ)*2^1020 := by norm_num at h ⊢; linarith only [h]
    have b := significand_gap mantissa e 1020 a mant ha (by exact_mod_cast raw)
    have rb : (mantissa:ℝ)*2^e ≤ (a:ℝ)*2^1020-2^1020 := by exact_mod_cast b
    norm_num at rb ⊢; linarith only [rb]
  have below (c : ℝ) (hc : c = -1/2 ∨ c = 1/2) (h : r < c) : ⌊round (r*1440)⌋ < c*1440 := by
    apply lt_of_le_of_lt (Int.floor_le _)
    apply before_boundary r c _ _ (near c (by rcases hc with rfl|rfl <;> simp))
    rcases hc with rfl|rfl
    · convert tight (-(2^53)) (.inr rfl) (by norm_num; linarith) using 1; norm_num
    · convert tight (2^53) (.inl rfl) (by norm_num; linarith) using 1; norm_num
  have lower (i : ℤ) (b : |i| ≤ 1440) (h : (i:ℝ) ≤ r*1440) : i ≤ ⌊round (r*1440)⌋ := by
    apply Int.le_floor.mpr
    simpa [fixed i b] using mono h
  have low := lower (-1440) (by decide) (by norm_num; linarith [(abs_le.mp domain).1])
  have hi := mono (show r*1440 ≤ ((1440 : ℤ):ℝ) by norm_num; linarith [(abs_le.mp domain).2])
  rw [fixed 1440 (by decide)] at hi
  have upper : ⌊round (r*1440)⌋ ≤ 1440 := by exact_mod_cast (Int.floor_le _).trans hi
  dsimp only
  split_ifs with h k
  · have := lower 720 (by decide) (by norm_num; linarith); omega
  · have b := below _ (.inl rfl) (by linarith); norm_num at b
    have bi : ⌊round (r*1440)⌋ < -720 := by exact_mod_cast b
    omega
  · have l := lower (-720) (by decide) (by norm_num; linarith)
    have b := below _ (.inr rfl) (by linarith); norm_num at b
    have bi : ⌊round (r*1440)⌋ < 720 := by exact_mod_cast b
    omega

/-- The standalone fractional-day API wraps signed minutes once.
    Its largest positive fraction still rounds strictly below 1440. -/
theorem wrapped_minutes (r : ℝ) (m : ℤ) (e : ℕ)
    (mant : |m| < 2^53) (repr : r = (m:ℝ)*2^e/2^1074) (dom : -1 < r ∧ r < 1)
    (round : ℝ → ℝ) (mono : Monotone round) (fixed : round (-1440) = -1440)
    (nearest : |round (r*1440)-r*1440| ≤ |1440-1/2^42-r*1440|) :
    let minute := ⌊round (r*1440)⌋
    0 ≤ (if minute < 0 then minute+1440 else minute) ∧
      (if minute < 0 then minute+1440 else minute) < 1440 := by
  have bound : (m:ℝ)*2^e < (2:ℝ)^53*2^1021 := by rw [repr] at dom; norm_num at dom ⊢; linarith
  have raw := significand_gap m e 1021 _ mant (.inl rfl) (by exact_mod_cast bound)
  have realBound : (m:ℝ)*2^e ≤ (2:ℝ)^53*2^1021-2^1021 := by exact_mod_cast raw
  have gap : r ≤ 1-1/2^53 := by rw [repr]; norm_num at realBound ⊢; linarith
  have left := mono (show -1440 ≤ r*1440 by linarith)
  rw [fixed] at left
  have low : -1440 ≤ ⌊round (r*1440)⌋ := Int.le_floor.mpr (by simpa using left)
  have high : ⌊round (r*1440)⌋ < 1440 := by
    apply Int.floor_lt.mpr; norm_num
    have l := le_abs_self (round (r*1440)-r*1440)
    by_cases h : 0 ≤ 1440-1/2^42-r*1440
    · rw [abs_of_nonneg h] at nearest; linarith
    · rw [abs_of_neg (lt_of_not_ge h)] at nearest; linarith
  dsimp only; split <;> omega

private def exactBox (m : ℚ) : Box := ⟨m,0⟩

private theorem inputFits (x : ℝ) (m : ℚ) (h : |x| ≤ m) : Fits (exactBox m) x x := by
  simpa [Fits, exactBox] using h

/-- All eight rounded operations of the source encoder in evaluation order.
    Express the final absolute error as the half-spacing at the output plus
    the subday arithmetic error. The latter is below a nanosecond even at 84h. -/
theorem encode_seconds (noon h zone m s a b c d e f g jd halfSpacing : ℝ)
    (hh : |h| ≤ 84) (hz : |zone| ≤ 14) (hm : |m| ≤ 60) (hs : |s| ≤ 60)
    (ha : Rounded (h-zone) a) (hb : Rounded (a-12) b)
    (hc : Rounded (m/60) c) (hd : Rounded (b+c) d)
    (he : Rounded (s/3600) e) (hf : Rounded (d+e) f)
    (hg : Rounded (f/24) g) (hj : |jd-(noon+g)| ≤ halfSpacing) :
    |(jd-noon)*86400 - ((h-zone-12)*3600+m*60+s)| ≤ 86400*halfSpacing + 1/10^9 := by
  have ba := fits_add (inputFits h 84 (by simpa using hh))
    (inputFits (-zone) 14 (by simpa using hz)) (by simpa [sub_eq_add_neg] using ha)
  have bb := fits_add ba (inputFits (-12) 12 (by norm_num)) (by simpa [sub_eq_add_neg] using hb)
  have bc := fits_div (d := 60) (by decide) (inputFits m 60 (by simpa using hm)) (by simpa using hc)
  have bd := fits_add bb bc hd
  have be := fits_div (d := 3600) (by decide) (inputFits s 60 (by simpa using hs)) (by simpa using he)
  have bf := fits_add bd be hf
  have bg := (fits_div (d := 24) (by decide) bf (by simpa using hg)).2
  norm_num [exactBox, divide, add, extent, noise, u, tiny] at bg
  obtain ⟨l,r⟩ := abs_le.mp bg
  obtain ⟨jl,jr⟩ := abs_le.mp hj
  apply abs_le.mpr; constructor <;> linarith

/-- Unbounded-hour API: propagate user-specific input magnitudes rather
    than assuming a civil clock. All operands and intermediates must be finite.
    This includes the final rounding after adding the integer noon. -/
theorem encode_graph (nb hb zb mb sb : ℚ) (noon h zone m s a b c d e f g jd : ℝ)
    (hn : |noon| ≤ nb) (hh : |h| ≤ hb) (hz : |zone| ≤ zb) (hm : |m| ≤ mb) (hs : |s| ≤ sb)
    (ha : Rounded (h-zone) a) (hcivil : Rounded (a-12) b)
    (hc : Rounded (m/60) c) (hd : Rounded (b+c) d)
    (he : Rounded (s/3600) e) (hf : Rounded (d+e) f)
    (hg : Rounded (f/24) g) (hj : Rounded (noon+g) jd) :
    let hours := add (add (exactBox hb) (exactBox zb)) (exactBox 12)
    let clock := divide (add (add hours (divide (exactBox mb) 60)) (divide (exactBox sb) 3600)) 24
    Fits (add (exactBox nb) clock) (noon+((h-zone-12)+m/60+s/3600)/24) jd := by
  have ba := fits_add (inputFits h hb hh) (inputFits (-zone) zb (by simpa using hz))
    (by simpa [sub_eq_add_neg] using ha)
  have bb := fits_add ba (inputFits (-12) 12 (by norm_num)) (by simpa [sub_eq_add_neg] using hcivil)
  have bc := fits_div (d := 60) (by decide) (inputFits m mb hm) (by simpa using hc)
  have be := fits_div (d := 3600) (by decide) (inputFits s sb hs) (by simpa using he)
  have bg := fits_div (d := 24) (by decide) (fits_add (fits_add bb bc hd) be hf) (by simpa using hg)
  simpa [sub_eq_add_neg] using fits_add (inputFits noon nb hn) bg hj

/-- All 1440 integer civil minutes have the same decoded hour under binary64
    division. The zero-remainder case is an exactly representable quotient. -/
theorem hour_floor (m : ℤ) (x : ℝ) (day : 0 ≤ m ∧ m < 1440) (rnd : Rounded ((m:ℝ)/60) x)
    (exact : m%60=0 → x = (m/60:ℤ)) : ⌊x⌋ = m/60 := by
  apply Calendar.rounded_quotient_floor (m/60) (m%60) 60 x (by omega) (by omega) _ exact
  have id : (m:ℝ) = (m/60:ℤ)*60 + (m%60:ℤ) := by
    exact_mod_cast (show m=m/60*60+m%60 by omega)
  have l : (0:ℝ) ≤ m := by exact_mod_cast day.1
  have h : (m:ℝ) < 1440 := by exact_mod_cast day.2
  have err := round_le rnd (show |(m:ℝ)/60| ≤ 24 by exact abs_le.mpr ⟨by linarith, by linarith⟩)
  norm_num only [Int.cast_ofNat]
  apply abs_lt.mpr; constructor <;> linarith [(abs_le.mp err).1,(abs_le.mp err).2]

theorem second_range (m : ℝ) (round : ℝ → ℝ) (mono : Monotone round) (zero : round 0 = 0) :
    let s := round (round (m-⌊m⌋)*60)
    0 ≤ (if s ≥ 60 then 60-1/2^47 else s) ∧ (if s ≥ 60 then 60-1/2^47 else s) < 60 := by
  have a := mono (sub_nonneg.mpr (Int.floor_le m))
  rw [zero] at a
  have b := mono (mul_nonneg a (by norm_num : (0:ℝ) ≤ 60))
  rw [zero] at b
  dsimp only; split <;> constructor <;> linarith

end Celestine.TimeEncoding
