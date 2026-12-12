import Celestine.DeltaTFloat
import Mathlib.Tactic.LinearCombination

namespace Celestine.DeltaT.FloatAudit.Affine

def start (p : Piece) := p.coeff[0]!
def rise (p : Piece) := p.coeff[1]!
def span (p : Piece) := (p.hi-p.lo)*31557600
def width (p : Piece) := span p + rise p
def fitted := pieces.filter fun p => 1800 ≤ p.lo && p.lo < 2026.75

/-- The measured table keeps its historical decoding order. Each integer
    increment in tenths is divided before addition to the prior ordinate. -/
theorem decode_step {a inc x d z : ℝ} {i : ℕ} (count : i < 49)
    (prior : |x-a| ≤ (i+1:ℝ)/10^14) (change : |inc/10| ≤ 15)
    (height : |a+inc/10| ≤ 70) (division : Rounded (inc/10) d)
    (addition : Rounded (x+d) z) : |z-(a+inc/10)| ≤ (i+2:ℝ)/10^14 := by
  have ci : (i:ℝ) < 49 := by exact_mod_cast count
  have h := abs_add_le (x-a) (d-inc/10)
  rw [show (x-a)+(d-inc/10) = (x+d)-(a+inc/10) by ring] at h
  have m := abs_add_le ((x+d)-(a+inc/10)) (a+inc/10)
  rw [sub_add_cancel] at m
  have f := abs_add_le (z-(x+d)) ((x+d)-(a+inc/10))
  rw [sub_add_sub_cancel] at f
  unfold Rounded at division addition
  norm_num [u,tiny] at division addition
  linarith

/-- The initial ordinate and bridge increment are decimal literals; all
    subsequent increments are tenths. These are the exact binary64 values
    of the two literals and the first rounded sum. -/
theorem initial_decode :
    |(7744009567719775/562949953421312 : ℚ) - 13.75612436| ≤ 1/10^14 ∧
    |(-5981060338972849/2251799813685248 : ℚ) + 2.65612436| ≤ 1/10^14 ∧
    |(6248744482976563/562949953421312 : ℚ) - 11.1| ≤ 2/10^14 := by norm_num

theorem decode_limit (i : ℕ) (h : i ≤ 49) : ((i:ℝ)+1)/10^14 ≤ 1/10^12 := by
  have : (i:ℝ) ≤ 49 := by exact_mod_cast h
  linarith

/-- Composition with the forward map. f is the rounded forward input;
    x is its exact affine preimage and r is the returned UT. -/
theorem ut_cycle {u x r du dx : ℝ}
    (hf : |(x+dx)-(u+du)| ≤ 20121/10^9)
    (modulus : |du-dx| ≤ ratePerSecond*|x-u|+joinGap)
    (inverse : |r-x| ≤ 20121/10^9) : |r-u| < 4025/10^8 := by
  have h := abs_add_le ((x+dx)-(u+du)) (du-dx)
  rw [show (x+dx)-(u+du)+(du-dx) = x-u by ring] at h
  have s := abs_add_le (r-x) (x-u)
  rw [sub_add_sub_cancel] at s
  norm_num [ratePerSecond,joinGap] at modulus
  linarith

theorem tt_cycle {x r dx dr f : ℝ}
    (inverse : |r-x| ≤ 20121/10^9)
    (modulus : |dr-dx| ≤ ratePerSecond*|r-x|+joinGap)
    (forward : |f-(r+dr)| ≤ 20121/10^9) : |f-(x+dx)| < 4025/10^8 := by
  have h := abs_add_le (r-x) (dr-dx)
  have s := abs_add_le (f-(r+dr)) ((r-x)+(dr-dx))
  rw [show f-(r+dr)+((r-x)+(dr-dx)) = f-(x+dx) by ring] at s
  norm_num [ratePerSecond,joinGap] at modulus
  linarith

/-- The seconds scale is an exact power of two divided by 86400. Every
    knot lies strictly away from an integer tick even with table roundoff. -/
def tick (d : ℚ) := d*2^31/86400

theorem tick_margins : ∀ p ∈ fitted, ∀ d ∈ [start p, start p + rise p],
    (⌊tick d⌋ : ℚ)+1/10^6 < tick d ∧ tick d < (⌊tick d⌋ : ℚ)+1-1/10^6 := by
  decide +kernel

theorem tick_round {d a z : ℝ} (hd : |d| ≤ 70) (ha : |a-d| ≤ 1/10^12)
    (div : Rounded (a*2^31/86400) z) : |z-d*2^31/86400| ≤ 1/10^7 := by
  have b := abs_add_le (a-d) d
  rw [sub_add_cancel] at b
  have m : |a| ≤ 71 := by linarith
  have e := abs_add_le (z-a*2^31/86400) ((a-d)*(2^31/86400))
  rw [show z-a*2^31/86400+(a-d)*(2^31/86400) = z-d*2^31/86400 by ring] at e
  rw [abs_mul] at e
  unfold Rounded at div
  rw [abs_div,abs_mul] at div
  norm_num [u,tiny] at div e
  linarith

theorem stable_floor {x z : ℝ} (lo : (⌊x⌋:ℝ)+1/10^7 < x)
    (hi : x < (⌊x⌋:ℝ)+1-1/10^7) (error : |z-x| ≤ 1/10^7) :
    ⌊z⌋ = ⌊x⌋ := by
  apply Int.floor_eq_iff.mpr
  obtain ⟨a,b⟩ := abs_le.mp error
  constructor <;> linarith

/-- A direct comparison against a decoded offset in days has the same
    ownership as the exact rational cutoff on the Julian-date grid. -/
theorem day_cutoff {a d z : ℝ} (hd : |d| ≤ 70) (ka : |a-d| ≤ 1/10^12)
    (rd : Rounded (a/86400) z) : |z*2^31-d*2^31/86400| ≤ 1/10^7 := by
  have b := abs_add_le (a-d) d
  rw [sub_add_cancel] at b
  have m : |a| ≤ 71 := by linarith
  have h := abs_add_le ((z-a/86400)*2^31) ((a-d)*(2^31/86400))
  rw [show (z-a/86400)*2^31+(a-d)*(2^31/86400)=z*2^31-d*2^31/86400 by ring] at h
  rw [abs_mul,abs_mul (a-d)] at h
  unfold Rounded at rd
  rw [abs_div] at rd
  norm_num [u,tiny] at rd h
  linarith

/-- Subtracting half a JD tick before the last nearest rounding produces
    the greatest representable JD no later than the exact TT boundary. -/
theorem shifted_cutoff {a d z v : ℝ} (hd : |d| ≤ 70) (ka : |a-d| ≤ 1/10^12)
    (div : Rounded (a/86400) z) (sub : Rounded (z-1/2^32) v) :
    |v*2^31+1/2-d*2^31/86400| ≤ 1/10^6 := by
  have c := day_cutoff hd ka div
  have m := abs_add_le (z*2^31-d*2^31/86400) (d*2^31/86400)
  rw [sub_add_cancel,abs_mul,abs_div,abs_mul] at m
  have b := abs_sub z (1/2^32)
  unfold Rounded at sub
  have e := abs_add_le ((v-(z-1/2^32))*2^31) (z*2^31-d*2^31/86400)
  rw [show (v-(z-1/2^32))*2^31+(z*2^31-d*2^31/86400) = v*2^31+1/2-d*2^31/86400 by ring,
      abs_mul] at e
  norm_num [u,tiny] at m b sub e
  linarith

theorem nearest_cutoff {i j : ℤ} {x z : ℝ}
    (lo : (j:ℝ)+1/10^6 < x) (hi : x < (j:ℝ)+1-1/10^6)
    (offset : |z+1/2-x| ≤ 1/10^6) (nearest : |(i:ℝ)-z| ≤ 1/2) : i = j := by
  obtain ⟨a,b⟩ := abs_le.mp offset
  obtain ⟨c,d⟩ := abs_le.mp nearest
  by_contra h
  rcases lt_or_gt_of_ne h with l | r
  · have g : i+1 ≤ j := by omega
    have g' : (i:ℝ)+1 ≤ j := by exact_mod_cast g
    linarith
  · have g : j+1 ≤ i := by omega
    have g' : (j:ℝ)+1 ≤ i := by exact_mod_cast g
    linarith

theorem grid_ownership (j k : ℤ) (x : ℝ) (floorSpec : k = ⌊x⌋) :
    j ≤ k ↔ (j:ℝ) ≤ x := by rw [floorSpec,Int.le_floor]

/-- The inverse indexes years with a rounded reciprocal of 365.25. The
    subtraction of the fixed, dyadic JD origin is exact in this range. -/
theorem bucket_coordinate {d inv bin : ℝ} (hd : |d| ≤ 84000)
    (recip : Rounded (1/365.25) inv) (prod : Rounded (d*inv) bin) :
    |bin-d/365.25| ≤ 2/10^12 := by
  unfold Rounded at recip prod
  norm_num [u,tiny] at recip prod
  have iv := abs_add_le (inv-1/365.25) (1/365.25)
  rw [sub_add_cancel] at iv
  have small : |inv| ≤ 1/300 := by norm_num at iv; linarith
  have mag := mul_le_mul hd small (abs_nonneg _) (by norm_num)
  rw [← abs_mul] at mag
  have e := mul_le_mul hd recip (abs_nonneg _) (by norm_num)
  rw [← abs_mul] at e
  have t := abs_add_le (bin-d*inv) (d*(inv-1/365.25))
  rw [show bin-d*inv+d*(inv-1/365.25) = bin-d/365.25 by ring] at t
  rw [← abs_mul] at prod
  norm_num at t
  rw [abs_mul] at e
  rw [show (365.25:ℝ) = 1461/4 by norm_num]
  linarith

/-- Each bucket contains at most one candidate knot on either time axis,
    even if a rounded index puts the query just over its nominal boundary.
    A bucket may straddle a knot, hence the second, exact comparison. -/
private def covers (axis : Array ℚ) (u : ℕ) (b : ℚ) : Bool :=
  let pad : ℚ := 2/10^12
  decide (axis[u-1]! ≤ max axis[0]! (b-1-pad) ∧ min axis[48]! (b+pad) ≤ axis[u+1]!)

def bucketsChecked : Bool := Id.run do
  let years := ((fitted.map Piece.lo) ++ [2026.75]).toArray
  let shifted := ((fitted.map (fun (p : Piece) => p.lo + start p / 31557600)) ++ [2026.75+69.2/31557600]).toArray
  let mut u := 1
  for k in List.range 228 do
    let b : ℚ := 1800.125 + k
    for _ in List.range 48 do
      if u ≥ 47 || b ≤ years[u+1]! then break
      u := u+1
    if !(covers years u b && covers shifted u b) then return false
  return true

set_option maxRecDepth 8192 in
set_option maxHeartbeats 4000000 in
theorem bucket_table : bucketsChecked = true := by decide +kernel

/-- Precomputing the slope only changes the association of the quotient.
    The meaningful coefficient error is slope error times the width. -/
theorem stored_slope {r dr width stored s : ℝ} 
    (lo : 7000000 ≤ stored) (hi : stored ≤ 10^9)
    (we : |stored-width| ≤ 1/10^6) (re : |dr-r| ≤ 3/10^12)
    (rm : |dr| ≤ 71) (rd : Rounded (dr/stored) s) :
    |s| ≤ 11/10^6 ∧ |s*width-r| ≤ 2/10^11 := by
  have pos : 0 < stored := by linarith
  have ratio : |dr/stored| ≤ 11/10^6 - 1/10^10 := by
    rw [abs_div,abs_of_pos pos,div_le_iff₀ pos]
    linarith
  unfold Rounded at rd
  have m := abs_add_le (s-dr/stored) (dr/stored)
  rw [sub_add_cancel] at m
  have sm : |s| ≤ 11/10^6 := by norm_num [u,tiny] at rd; linarith
  refine ⟨sm,?_⟩
  have scaled := mul_le_mul_of_nonneg_right rd pos.le
  rw [add_mul,abs_div,abs_of_pos pos,
    show (u:ℝ)*(|dr|/stored)*stored = u*|dr| by field_simp] at scaled
  have e₁ : |(s-dr/stored)*stored| ≤ 1/10^14 := by
    rw [abs_mul,abs_of_pos pos]
    norm_num [u,tiny] at scaled
    linarith
  have e₂ := mul_le_mul sm we (abs_nonneg _) (by norm_num)
  rw [abs_sub_comm stored width,← abs_mul] at e₂
  have hd : s*width-r = (s-dr/stored)*stored+(s*(width-stored)+(dr-r)) := by field_simp; ring
  rw [hd]
  have x := abs_add_le (s*(width-stored)) (dr-r)
  have y := abs_add_le ((s-dr/stored)*stored) (s*(width-stored)+(dr-r))
  linarith

/-- Day-valued affine coefficients. Precompute the offset at the UT
    anchor, (a-a*s)/86400, then evaluate c+(tt-epoch)*s. The
    coefficient-rounding and evaluation errors are measured in seconds. -/
theorem day_anchor {a s asv diff c : ℝ} (ha : |a| ≤ 71) (hs : |s| ≤ 11/10^6)
    (mul : Rounded (a*s) asv) (sub : Rounded (a-asv) diff) (div : Rounded (diff/86400) c) :
    |c*86400-(a-a*s)| ≤ 1/10^12 := by
  have p := mul_le_mul ha hs (abs_nonneg _) (by norm_num)
  rw [← abs_mul] at p
  have m₁ := abs_add_le (asv-a*s) (a*s)
  rw [sub_add_cancel] at m₁
  have m₂ := abs_sub a asv
  have m₃ := abs_add_le (diff-(a-asv)) (a-asv)
  rw [sub_add_cancel] at m₃
  unfold Rounded at mul sub div
  norm_num only [u,tiny,abs_div,abs_of_pos (by norm_num : (0:ℝ) < 86400)] at mul sub div
  have e := abs_add_le ((c-diff/86400)*86400) ((diff-(a-asv))-(asv-a*s))
  rw [show (c-diff/86400)*86400+((diff-(a-asv))-(asv-a*s))=c*86400-(a-a*s) by ring] at e
  have e' := abs_sub (diff-(a-asv)) (asv-a*s)
  rw [abs_mul,abs_of_pos (by norm_num : (0:ℝ) < 86400)] at e
  linarith

theorem day_query {d a da h w s r c prod days : ℝ} (wl : 0 ≤ w) (wu : w ≤ 1)
    (line : d*86400-a = w*h) (hm : |a| ≤ 70) (rm : |r| ≤ 70)
    (sm : |s| ≤ 11/10^6) (se : |s*h-r| ≤ 2/10^11) (ae : |da-a| ≤ 1/10^12)
    (ce : |c*86400-(da-da*s)| ≤ 1/10^12)
    (mul : Rounded (d*s) prod) (add : Rounded (c+prod) days) :
    |days*86400-(a+w*r)| ≤ 1/10^10 := by
  have delta := mul_le_mul wu se (abs_nonneg _) (by norm_num)
  rw [← abs_of_nonneg wl,← abs_mul] at delta
  have e := mul_le_mul ae sm (abs_nonneg _) (by norm_num)
  rw [← abs_mul] at e
  have asmall := mul_le_mul hm sm (abs_nonneg _) (by norm_num)
  rw [← abs_mul] at asmall
  have wr := mul_le_mul wu rm (abs_nonneg _) (by norm_num)
  rw [← abs_of_nonneg wl,← abs_mul] at wr
  have rid : d*s*86400 = w*(s*h-r)+w*r+a*s := by linear_combination s*line
  have m := abs_add_le (w*(s*h-r)+w*r) (a*s)
  have m' := abs_add_le (w*(s*h-r)) (w*r)
  rw [← rid,abs_mul,abs_of_pos (by norm_num : (0:ℝ) < 86400)] at m
  have da0 := abs_add_le (da-a) a
  rw [sub_add_cancel] at da0
  have das := abs_add_le ((da-a)*s) (a*s)
  rw [show (da-a)*s+a*s=da*s by ring] at das
  have ca := abs_sub da (da*s)
  have cb := abs_add_le (c*86400-(da-da*s)) (da-da*s)
  rw [sub_add_cancel,abs_mul,abs_of_pos (by norm_num : (0:ℝ) < 86400)] at cb
  have pp := abs_add_le (prod-d*s) (d*s)
  rw [sub_add_cancel] at pp
  have cp := abs_add_le c prod
  unfold Rounded at mul add
  norm_num only [u,tiny] at mul add
  have id : days*86400-(a+w*r) = (days-(c+prod))*86400 + (prod-d*s)*86400 +
      (c*86400-(da-da*s)) + (da-a) - (da-a)*s + w*(s*h-r) := by
    linear_combination s*line
  rw [id]
  let x := (days-(c+prod))*86400
  let y := (prod-d*s)*86400
  let z := c*86400-(da-da*s)
  let t := (da-a)*s
  have b₁ := abs_add_le x y
  have b₂ := abs_add_le (x+y) z
  have b₃ := abs_add_le (x+y+z) (da-a)
  have b₄ := abs_sub (x+y+z+(da-a)) t
  have b₅ := abs_add_le (x+y+z+(da-a)-t) (w*(s*h-r))
  dsimp [x,y,z,t] at b₁ b₂ b₃ b₄ b₅
  rw [abs_mul,abs_mul (prod-d*s)] at b₁
  norm_num only [abs_of_pos (by norm_num : (0:ℝ) < 86400)] at b₁
  linarith

/-- The stored constants of all 48 segments fit the operation bounds. -/
theorem fitted_bounds : fitted.length = 48 ∧ ∀ p ∈ fitted,
    7000001 ≤ width p ∧ width p ≤ 999999998 ∧ |rise p| ≤ 15 ∧
    |start p| ≤ 70 ∧ |start p + rise p| ≤ 70 := by decide +kernel

theorem rounded_width {h r dr stored : ℝ} (lo : 7000001 ≤ h) (hi : h ≤ 999999998)
    (re : |dr-r| ≤ 3/10^12) (add : Rounded (h+(dr-r)) stored) :
    7000000 ≤ stored ∧ stored ≤ 10^9 ∧ |stored-h| ≤ 1/10^6 := by
  have mag := abs_add_le h (dr-r)
  rw [abs_of_nonneg (by linarith : 0 ≤ h)] at mag
  have err := abs_add_le (stored-(h+(dr-r))) (dr-r)
  rw [show stored-(h+(dr-r))+(dr-r) = stored-h by ring] at err
  unfold Rounded at add
  norm_num [u,tiny] at add
  have bound : |stored-h| ≤ 1/10^6 := by linarith
  obtain ⟨l,u'⟩ := abs_le.mp bound
  exact ⟨by linarith, by linarith, bound⟩

/-- Compose the per-operation bounds for the shipped day-valued inverse.
    JD subtraction from the UTC-independent UT epoch is exact on this grid.
    The final rounding at these JDs costs at most 2^-32 days. -/
theorem day_seconds {tt result d a da h w r dr stored s asv diff c prod days : ℝ}
    (wl : 0 ≤ w) (wu : w ≤ 1) (line : d*86400-a = w*h)
    (lo : 7000001 ≤ h) (hi : h ≤ 999999998) (hm : |a| ≤ 70) (rm : |r| ≤ 15)
    (ae : |da-a| ≤ 1/10^12) (re : |dr-r| ≤ 3/10^12)
    (widthAdd : Rounded (h+(dr-r)) stored) (sd : Rounded (dr/stored) s)
    (am : Rounded (da*s) asv) (sub : Rounded (da-asv) diff) (div : Rounded (diff/86400) c)
    (mul : Rounded (d*s) prod) (add : Rounded (c+prod) days)
    (last : |result-(tt-days)| ≤ 1/2^32) :
    |(result-tt)*86400+(a+w*r)| ≤ 20121/10^9 := by
  obtain ⟨sl,sh,we⟩ := rounded_width lo hi re widthAdd
  have drm := abs_add_le (dr-r) r
  have dam := abs_add_le (da-a) a
  rw [sub_add_cancel] at drm dam
  obtain ⟨sm,se⟩ := stored_slope sl sh we re (by linarith : |dr| ≤ 71) sd
  have ce := day_anchor (by linarith : |da| ≤ 71) sm am sub div
  have q := day_query wl wu line hm (by linarith : |r| ≤ 70) sm se ae ce mul add
  have e := abs_sub ((result-(tt-days))*86400) (days*86400-(a+w*r))
  rw [show (result-(tt-days))*86400-(days*86400-(a+w*r)) = (result-tt)*86400+(a+w*r) by ring,
      abs_mul, abs_of_pos (by norm_num : (0:ℝ) < 86400)] at e
  linarith

end Celestine.DeltaT.FloatAudit.Affine
