import Mathlib.Data.Real.Basic
import Mathlib.Data.Rat.Cast.Order
import Mathlib.Data.Real.Archimedean
import Mathlib.Tactic.Linarith
import Mathlib.Tactic.NormNum
import Mathlib.Tactic.Ring

namespace Celestine.DeltaT

/-- On one interval a Horner polynomial in (year-origin)/scale plus
    an affine taper. Coefficients and certificates use exact rationals. -/
structure Piece where
  lo : ℚ
  hi : ℚ
  origin : ℚ
  scale : ℚ
  coeff : List ℚ
  tilt : ℚ := 0
  pivot : ℚ := 0
  deriving DecidableEq

def horner {K : Type*} [Field K] [RatCast K] (x : K) : List ℚ → K
  | [] => 0
  | c::cs => (c : K) + x * horner x cs

def mag (r : ℚ) : List ℚ → ℚ
  | [] => 0
  | c::cs => |c| + r * mag r cs

def slope (r : ℚ) : List ℚ → ℚ
  | [] => 0
  | _::cs => mag r cs + r * slope r cs

private theorem horner_bounds (r : ℚ) (x y : ℝ) (hx : |x| ≤ (r : ℝ))
    (hy : |y| ≤ (r : ℝ)) (cs : List ℚ) :
    |horner x cs| ≤ (mag r cs : ℚ) ∧
    |horner x cs - horner y cs| ≤ (slope r cs : ℚ) * |x-y| := by
  induction cs with
  | nil => simp [horner, mag, slope]
  | cons c cs ih =>
    have h := ih.1
    have hh := ih.2
    have hm : 0 ≤ (mag r cs : ℝ) := (abs_nonneg _).trans h
    have hs : 0 ≤ (r : ℝ) := (abs_nonneg _).trans hx
    constructor
    · simp only [horner, mag, Rat.cast_add, Rat.cast_abs, Rat.cast_mul]
      exact (abs_add_le ..).trans (add_le_add_left (by rw [abs_mul]; exact mul_le_mul hx h (abs_nonneg _) hs) _)
    · simp only [horner, slope, Rat.cast_add, Rat.cast_mul]
      rw [show (c:ℝ)+x*horner x cs-((c:ℝ)+y*horner y cs) =
          (x-y)*horner x cs+y*(horner x cs-horner y cs) by ring]
      apply (abs_add_le ..).trans
      rw [abs_mul, abs_mul, add_mul, mul_comm (mag r cs : ℝ), mul_assoc]
      exact add_le_add (mul_le_mul_of_nonneg_left h (abs_nonneg _))
        (mul_le_mul hy hh (abs_nonneg _) hs)

def radius (p : Piece) := max |(p.lo-p.origin)/p.scale| |(p.hi-p.origin)/p.scale|
def rate (p : Piece) := slope (radius p) p.coeff / p.scale + |p.tilt|
noncomputable def value (p : Piece) (y : ℝ) := horner ((y-p.origin)/p.scale) p.coeff + (y-p.pivot)*p.tilt
def exactValue (p : Piece) (y : ℚ) := horner ((y-p.origin)/p.scale) p.coeff + (y-p.pivot)*p.tilt

private theorem radius_ok (p : Piece) (h : 0 < p.scale) (x : ℝ)
    (lo : p.lo ≤ x) (hi : x ≤ p.hi) : |(x-p.origin)/p.scale| ≤ (radius p : ℝ) := by
  have hp : (0:ℝ) < p.scale := by exact_mod_cast h
  unfold radius
  push_cast
  apply abs_le.mpr
  constructor
  · have hh := le_max_left (|(p.lo-p.origin : ℝ)/p.scale|) (|(p.hi-p.origin : ℝ)/p.scale|)
    have hl := neg_abs_le (((p.lo:ℝ)-p.origin)/p.scale)
    exact (by linarith : -max _ _ ≤ ((p.lo:ℝ)-p.origin)/p.scale).trans
      (div_le_div_of_nonneg_right (by linarith) hp.le)
  · exact (div_le_div_of_nonneg_right (by linarith) hp.le).trans ((le_abs_self _).trans (le_max_right ..))

theorem piece_rate (p : Piece) (h : 0 < p.scale) (x y : ℝ)
    (xl : p.lo ≤ x) (xh : x ≤ p.hi) (yl : p.lo ≤ y) (yh : y ≤ p.hi) :
    |value p x-value p y| ≤ (rate p : ℝ)*|x-y| := by
  have hp : (0:ℝ) < p.scale := by exact_mod_cast h
  have hb := (horner_bounds _ _ _ (radius_ok p h x xl xh) (radius_ok p h y yl yh) p.coeff).2
  rw [← sub_div, sub_sub_sub_cancel_right, abs_div, abs_of_pos hp] at hb
  unfold value rate
  push_cast
  rw [show ∀ a b : ℝ, a+(x-p.pivot)*p.tilt-(b+(y-p.pivot)*p.tilt) =
      (a-b)+(x-y)*p.tilt by intros; ring]
  apply (abs_add_le ..).trans
  rw [abs_mul]
  linarith only [hb, show (slope (radius p) p.coeff : ℝ) * (|x-y| / p.scale) +
    |x-y| *|p.tilt| = ((slope (radius p) p.coeff : ℝ)/p.scale + |p.tilt|)*|x-y| by ring]

/-- Opposite sides of a knot: telescope at the two one-sided limits.
    Their actual difference is included even at a discontinuous splice. -/
theorem across (f g : ℝ → ℝ) (x k y s j : ℝ) 
    (l : |f x-f k| ≤ s*(k-x)) (r : |g k-g y| ≤ s*(y-k))
    (gap : |f k-g k| ≤ j) : |f x-g y| ≤ s*(y-x)+j := by
  rw [show f x-g y = ((f x-f k)+(f k-g k))+(g k-g y) by ring]
  nlinarith only [abs_add_le (f x-f k) (f k-g k), abs_add_le ((f x-f k)+(f k-g k)) (g k-g y), l, r, gap]

/-- Times and errors here are in seconds. t includes any forward rounding.
    A subtraction/evaluation error is permitted at every inverse iteration. -/
theorem inverse_step (u t x next : ℝ) (d : ℝ → ℝ) (q jump input round : ℝ)
    (ht : |t-(u+d u)| ≤ input) (hs : |d u-d x| ≤ q*|x-u|+jump)
    (hr : |next-(t-d x)| ≤ round) :
    |next-u| ≤ q*|x-u|+jump+input+round := by
  rw [show next-u = (next-(t-d x))+(t-(u+d u))+(d u-d x) by ring]
  linarith only [abs_add_le (next-(t-d x)) (t-(u+d u)), abs_add_le ((next-(t-d x))+(t-(u+d u))) (d u-d x), hr, ht, hs]

theorem three_steps (e₀ e₁ e₂ e₃ q n : ℝ) (hq : 0 ≤ q)
    (h₁ : e₁ ≤ q*e₀+n) (h₂ : e₂ ≤ q*e₁+n) (h₃ : e₃ ≤ q*e₂+n) :
    e₃ ≤ q^3*e₀+(1+q+q^2)*n := by
  calc e₃ ≤ q*(q*(q*e₀+n)+n)+n := h₃.trans (add_le_add_right (mul_le_mul_of_nonneg_left (h₂.trans (add_le_add_right (mul_le_mul_of_nonneg_left h₁ hq) n)) hq) n)
       _ = _ := by ring


private def poly (lo hi origin scale : ℚ) (coeff : List ℚ) (tilt pivot : ℚ := 0) : Piece :=
  ⟨lo, hi, origin, scale, coeff, tilt, pivot⟩

private def ancient : List ℚ := [1574.2, -556.01, 71.23472, 0.319781, -0.8503463, -0.005050998, 0.0083572073]
private def early : List ℚ := [120, -0.9808, -0.01532, 1/7129]
private def historical : List Piece := [
  poly (-2001) (-500) 1820 100 [-20-0.02366094,0,32],
  poly (-500) 500 0 100 [10583.6,-1014.41,33.78311,-5.952053,-0.1798452,0.022174192,0.0090316521],
  poly 500 1000 1000 100 ancient (-0.08711875/500) 1000,
  poly 1000 1501 1000 100 ancient,
  poly 1501 1600 1000 100 ancient (-0.25111454/99) 1501,
  poly 1600 1699 1600 1 early,
  poly 1699 1700 1600 1 early (-0.16212793) 1699,
  poly 1700 1800 1700 1 [8.83,0.1603,-0.0059285,0.00013336,-1/1174000]]

def increments : List (ℚ × ℚ) := [
  (16,-26.5612436), (66,1), (66,-50), (100,12), (72,-128), (60,-10),
  (20,37), (44,143), (10,38), (22,55), (18,24), (14,11),
  (18,-5), (30,1), (42,50), (22,21), (4,2), (6,6),
  (10,13), (14,15), (6,10), (16,35), (12,30), (6,18),
  (18,45), (2,6), (8,19), (14,28), (8,11), (12,14),
  (6,9), (6,11), (18,37), (8,13), (8,7), (12,6),
  (10,2), (14,12), (6,3), (8,6), (8,7), (6,8),
  (6,6), (6,4), (8,0), (14,-3), (5,0), (2,1)]

private def lines (x v : ℚ) : List (ℚ × ℚ) → List Piece
  | [] => []
  | (dt,dv)::tail =>
    let h := dt/4
    let rise := dv/10
    poly x (x+h) x h [v,rise] :: lines (x+h) (v+rise) tail

def pieces := historical ++ lines 1800 13.75612436 increments ++ [
  poly 2026.75 2800 2026.75 773.25 [69.2,154.65,2891.221875,-345.540625],
  poly 2800 3001 1825 100 [-320,0,32.5]]

/-- Each observation interval spans h UT seconds and changes ΔT by r seconds.
    Its TT image starts at l+a and spans h+r seconds. -/
theorem affine_tt (l a h r w : ℝ) :
    (l + w*h) + (a + w*r) = (l+a) + w*(h+r) := by ring

/-- Inverting the TT coordinate recovers exactly the same interpolation
    fraction, even on a flat interval or one with a negative slope. -/
theorem affine_inverse (l a h r w : ℝ) (width : 0 < h+r) :
    let t := (l + w*h) + (a + w*r)
    t - (a + ((t-(l+a))/(h+r))*r) = l + w*h := by
  dsimp
  rw [affine_tt]
  simp [mul_div_cancel_right₀, ne_of_gt width]
  ring

theorem affine_tt_membership (l a h r w : ℝ) (width : 0 < h+r) :
    let t := (l+w*h)+(a+w*r)
    (l+a ≤ t ∧ t ≤ l+h+(a+r)) ↔ (0 ≤ w ∧ w ≤ 1) := by
  dsimp
  rw [affine_tt]
  constructor
  · intro ⟨hl,hu⟩
    constructor
    · exact nonneg_of_mul_nonneg_left (by linarith : 0 ≤ w*(h+r)) width
    · apply (le_of_mul_le_mul_right _ width)
      linarith
  · intro ⟨hl,hu⟩
    constructor
    · linarith [mul_nonneg hl width.le]
    · linarith [mul_nonneg (sub_nonneg.mpr hu) width.le]

private def rates := increments.map fun (dt,dv) => (dv/10)/(dt/4)

/-- Exact certificates for the deployed model. Every interior observed knot
    changes slope. Removing any one of them changes the function. -/
theorem observed_rates : rates.length = 48 ∧
    (∀ k ∈ rates, |k| ≤ 38/25) ∧
    (∀ pair ∈ rates.zip rates.tail, pair.1 ≠ pair.2) ∧
    (∀ p ∈ increments, 0 < p.1/4*31557600 + p.2/10) ∧
    (∀ p ∈ lines 1800 13.75612436 increments,
      |exactValue p p.lo| ≤ 70 ∧ |exactValue p p.hi| ≤ 70) := by
  decide +kernel

theorem corner_essential {m n h : ℝ} (change : m ≠ n) (span : 0 < h) :
    m*h ≠ n*h := fun e => change (mul_right_cancel₀ (ne_of_gt span) e)

theorem affine_magnitude {a b w : ℝ} (ha : |a| ≤ 70) (hb : |b| ≤ 70)
    (lo : 0 ≤ w) (hi : w ≤ 1) : |a+w*(b-a)| ≤ 70 := by
  rw [show a+w*(b-a) = (1-w)*a + w*b by ring]
  apply (abs_add_le _ _).trans
  rw [abs_mul, abs_mul, abs_of_nonneg (sub_nonneg.mpr hi), abs_of_nonneg lo]
  linarith [mul_le_mul_of_nonneg_left ha (sub_nonneg.mpr hi),
    mul_le_mul_of_nonneg_left hb lo]

/-- On the same affine segment, D(T) = D(U) + k*D(U), with
    k measured in seconds per second. One multiplication corrects D(T). -/
theorem affine_corrected_offset (d k : ℝ) :
    (d + k*d)*(1-k) - d = -(d*k*k) := by ring

theorem affine_correction_error {d k : ℝ} (hd : |d| ≤ 70)
    (hk : |k| ≤ (38/25)/31557600) :
    |(d+k*d)*(1-k)-d| < 17/10^14 := by
  rw [affine_corrected_offset, abs_neg, abs_mul, abs_mul]
  have h := mul_le_mul_of_nonneg_right
    (mul_le_mul hd hk (abs_nonneg k) (by norm_num)) (abs_nonneg k)
  have h' := mul_le_mul_of_nonneg_left hk (by norm_num : (0:ℝ) ≤ 70*((38/25)/31557600))
  exact (h.trans h').trans_lt (by norm_num)

/-- A concrete reason to retain a nonlinear inverse outside the table.
    Within one day of the −500 knot, two exact updates leave over 3.8 ns. -/
theorem ancient_two_step_error :
    let u : ℚ := -2500.001*31557600
    let d := fun s : ℚ => -20-0.02366094 + 32*((2000+s/31557600-1820)/100)^2
    let t := u+d u
    let step := fun s => t-d s
    let knot : ℚ := -2500*31557600
    |u-knot| < 86400 ∧ u < knot ∧ t < knot ∧ step t < knot ∧
      3.8/10^9 < |step (step t)-u| ∧ |step (step t)-u| < 3.81/10^9 := by
  decide +kernel

private def absBound (p : Piece) := mag (radius p) p.coeff +
  max |p.lo-p.pivot| |p.hi-p.pivot| * |p.tilt|

def joins := pieces.zip pieces.tail

/-- Kernel computation with exact rationals, including rounded-decimal
    historical splices, all 48 observed line segments and both tails. -/
theorem certificates : joins.length = 57 ∧ ∀ pair ∈ joins,
    let (a,b) := pair
    0 < a.scale ∧ 0 < b.scale ∧ a.hi = b.lo ∧
    1/4 ≤ a.hi-a.lo ∧ 1/4 ≤ b.hi-b.lo ∧
    rate a ≤ 27 ∧ rate b ≤ 27 ∧ absBound a ≤ 47000 ∧ absBound b ≤ 47000 ∧
    |exactValue a a.hi - exactValue b b.lo| ≤ 1/400000000 := by
  set_option maxRecDepth 16384 in decide +kernel


private theorem cast_horner (x : ℚ) (cs : List ℚ) :
    (horner x cs : ℚ) = horner (x : ℝ) cs := by
  induction cs with
  | nil => simp [horner]
  | cons c cs ih => simp only [horner, Rat.cast_add, Rat.cast_mul, Rat.cast_id, ih]

private theorem cast_value (p : Piece) (x : ℚ) : (exactValue p x : ℝ) = value p x := by
  unfold exactValue value
  push_cast
  rw [cast_horner]
  push_cast
  rfl

/-- An adjacent pair owns its shared endpoint on either side. Use this
    relation even when the two decimal splice limits differ slightly. -/
def OnPair (a b : Piece) (x v : ℝ) : Prop :=
  (a.lo ≤ x ∧ x ≤ a.hi ∧ v = value a x) ∨ (b.lo ≤ x ∧ x ≤ b.hi ∧ v = value b x)

theorem knot_modulus (a b : Piece) (mem : (a,b) ∈ joins)
    (x y v w : ℝ) (hx : OnPair a b x v) (hy : OnPair a b y w) :
    |v-w| ≤ 27*|x-y|+1/400000000 := by
  obtain ⟨ha,hb,hk,_,_,ra,rb,_,_,hj⟩ := certificates.2 (a,b) mem
  have one (p : Piece) (hp : 0 < p.scale) (rp : rate p ≤ 27) (s t : ℝ)
      (sl : p.lo ≤ s) (sh : s ≤ p.hi) (tl : p.lo ≤ t) (th : t ≤ p.hi) :
      |value p s-value p t| ≤ 27*|s-t| :=
    (piece_rate p hp s t sl sh tl th).trans
      (mul_le_mul_of_nonneg_right (by exact_mod_cast rp) (abs_nonneg _))
  have cross (s t : ℝ) (sl : a.lo ≤ s) (sh : s ≤ a.hi) (tl : b.lo ≤ t) (th : t ≤ b.hi) :
      |value a s-value b t| ≤ 27*|s-t|+1/400000000 := by
    have eq : (a.hi : ℝ) = b.lo := by exact_mod_cast hk
    have hl := one a ha ra s a.hi sl sh (sl.trans sh) le_rfl
    have hr := one b hb rb b.lo t le_rfl (tl.trans th) tl th
    have j : |value a a.hi-value b b.lo| ≤ 1/400000000 := by
      rw [← cast_value, ← cast_value]
      have h := (Rat.cast_le (K := ℝ)).mpr hj
      push_cast at h
      exact h
    rw [← eq] at tl hr j
    rw [abs_of_nonpos (sub_nonpos.mpr sh)] at hl
    rw [abs_of_nonpos (sub_nonpos.mpr tl)] at hr
    rw [abs_of_nonpos (sub_nonpos.mpr (sh.trans tl))]
    simp only [neg_sub] at *
    exact across (value a) (value b) s a.hi t 27 (1/400000000) hl hr j
  rcases hx with ⟨xl,xh,rfl⟩ | ⟨xl,xh,rfl⟩ <;> rcases hy with ⟨yl,yh,rfl⟩ | ⟨yl,yh,rfl⟩
  · linarith [one a ha ra x y xl xh yl yh]
  · exact cross x y xl xh yl yh
  · rw [abs_sub_comm, abs_sub_comm x y]; exact cross y x yl yh xl xh
  · linarith [one b hb rb x y xl xh yl yh]

/-- The project maps UT Julian days to year with 365.25 days/year. -/
noncomputable def yearAtSeconds (s : ℝ) := 2000 + s/31557600

theorem seconds_modulus (a b : Piece) (mem : (a,b) ∈ joins) (x y v w : ℝ)
    (hx : OnPair a b (yearAtSeconds x) v) (hy : OnPair a b (yearAtSeconds y) w) :
    |v-w| ≤ (27/31557600)*|x-y|+1/400000000 := by
  have h := knot_modulus a b mem _ _ _ _ hx hy
  unfold yearAtSeconds at h
  rw [show (2000+x/31557600)-(2000+y/31557600) = (x-y)/31557600 by ring, abs_div] at h
  norm_num at h ⊢
  linarith

theorem early_exit (step : ℝ → ℝ) (t : ℝ) :
    (if step t = step (step t) then step (step t) else step (step (step t))) =
      step (step (step t)) := by
  split_ifs with h
  · exact congrArg step h
  · rfl


private theorem magnitude (p : Piece) (hp : 0 < p.scale) (x : ℝ)
    (lo : p.lo ≤ x) (hi : x ≤ p.hi) : |value p x| ≤ (absBound p : ℝ) := by
  have hh := (horner_bounds _ _ _ (radius_ok p hp x lo hi) (radius_ok p hp x lo hi) p.coeff).1
  have h : |x-p.pivot| ≤ max |(p.lo:ℝ)-p.pivot| |(p.hi:ℝ)-p.pivot| := by
    apply abs_le.mpr
    constructor
    · have h₁ := le_max_left |(p.lo:ℝ)-p.pivot| |(p.hi:ℝ)-p.pivot|
      linarith [neg_abs_le ((p.lo:ℝ)-p.pivot)]
    · exact (sub_le_sub_right hi _).trans ((le_abs_self _).trans (le_max_right ..))
  unfold value absBound
  push_cast
  exact (abs_add_le ..).trans (add_le_add hh (by rw [abs_mul]; exact mul_le_mul_of_nonneg_right h (abs_nonneg _)))

def inWindow (k s : ℝ) := |s-k| ≤ 200000
noncomputable abbrev ratePerSecond : ℝ := 27/31557600
noncomputable abbrev joinGap : ℝ := 1/400000000

/-- All estimates apply within 200000 seconds of each knot: even the
    shortest adjacent interval is at least a quarter year wide. -/
theorem local_domain (a b : Piece) (mem : (a,b) ∈ joins) (s k : ℝ)
    (hk : yearAtSeconds k = a.hi) (hs : inWindow k s) :
    a.lo ≤ yearAtSeconds s ∧ yearAtSeconds s ≤ b.hi := by
  obtain ⟨_,_,eq,ha,hb,_⟩ := certificates.2 (a,b) mem
  have la : (1/4:ℝ) ≤ (a.hi:ℝ)-a.lo := by simpa using (Rat.cast_le (K := ℝ)).mpr ha
  have lb : (1/4:ℝ) ≤ (b.hi:ℝ)-b.lo := by simpa using (Rat.cast_le (K := ℝ)).mpr hb
  have he : (a.hi:ℝ) = b.lo := by exact_mod_cast eq
  have hd := abs_le.mp hs
  unfold yearAtSeconds at *
  constructor <;> linarith

/-- The selected branch may own either one-sided value at a join. Both
    the rational specification and the interpolation table use this law. -/
structure LocalModel (k : ℝ) (d : ℝ → ℝ) : Prop where
  magnitude : ∀ s, inWindow k s → |d s| ≤ 47000
  modulus : ∀ s t, inWindow k s → inWindow k t → |d s-d t| ≤ ratePerSecond*|s-t|+joinGap

theorem window_model (a b : Piece) (mem : (a,b) ∈ joins) (k : ℝ) (d : ℝ → ℝ)
    (atPoint : ∀ s, inWindow k s → OnPair a b (yearAtSeconds s) (d s)) : LocalModel k d := by
  obtain ⟨ha,hb,_,_,_,_,_,ma,mb,_⟩ := certificates.2 (a,b) mem
  constructor
  · intro s hs
    rcases atPoint s hs with ⟨lo,hi,h⟩ | ⟨lo,hi,h⟩
    · rw [h]; exact (magnitude a ha _ lo hi).trans (by exact_mod_cast ma)
    · rw [h]; exact (magnitude b hb _ lo hi).trans (by exact_mod_cast mb)
  · intro s t hs ht
    exact seconds_modulus a b mem _ _ _ _ (atPoint s hs) (atPoint t ht)

theorem certified_model (a b : Piece) (mem : (a,b) ∈ joins) (k : ℝ) (d : ℝ → ℝ)
    (hk : yearAtSeconds k = a.hi)
    (select : ∀ s, a.lo ≤ yearAtSeconds s → yearAtSeconds s ≤ b.hi →
      OnPair a b (yearAtSeconds s) (d s)) : LocalModel k d := by
  exact window_model a b mem k d (fun s h => select s (local_domain a b mem s k hk h).1
    (local_domain a b mem s k hk h).2)

/-- An exact rational covering certificate. Each pair spans the running
    left endpoint and extends the covered range to its right interior. -/
private def covers (x y : ℚ) : List (Piece × Piece) → Bool
  | [] => decide (y ≤ x)
  | (a,b)::tail => decide (a.lo + 1/100 ≤ x ∧ x ≤ b.hi - 1/100) &&
      covers (b.hi - 1/100) y tail

private theorem covers_sound (pairs : List (Piece × Piece)) (x y : ℚ) (z : ℝ)
    (h : covers x y pairs) (lo : x ≤ z) (hi : z < y) :
    ∃ pair ∈ pairs, (pair.1.lo : ℝ) + 1/100 ≤ z ∧ z ≤ (pair.2.hi : ℝ) - 1/100 := by
  induction pairs generalizing x with
  | nil =>
    have e : y ≤ x := by simpa [covers] using h
    have := (Rat.cast_le (K := ℝ)).mpr e
    linarith
  | cons p tail ih =>
    rcases p with ⟨a,b⟩
    simp [covers] at h
    by_cases hz : z ≤ (b.hi : ℝ) - 1/100
    · refine ⟨(a,b), by simp, ?_, hz⟩
      have bound := (Rat.cast_le (K := ℝ)).mpr h.1.1
      push_cast at bound
      simpa [one_div] using bound.trans lo
    · obtain ⟨p,hp,valid⟩ := ih _ h.2 (by push_cast; linarith)
      exact ⟨p, List.mem_cons_of_mem _ hp, valid⟩

/-- At every center from year −2000 through 3000, the entire iteration
    window fits strictly inside a certified adjacent pair. The spare margin
    also accommodates the certified binary64 year error. -/
theorem all_windows (k : ℝ) (low : -2000 ≤ yearAtSeconds k) (high : yearAtSeconds k ≤ 3000) :
    ∃ pair ∈ joins, ∀ s, inWindow k s → ∀ y : ℝ, |y-yearAtSeconds s| ≤ 2/10^12 →
      pair.1.lo < y ∧ y < pair.2.hi := by
  have cert : covers (-2000) 3000.5 joins := by
    set_option maxRecDepth 16384 in decide +kernel
  obtain ⟨p,hp,l,r⟩ := covers_sound _ _ _ (yearAtSeconds k) cert (by simpa using low)
    (by norm_num; linarith)
  refine ⟨p,hp,?_⟩
  intro s hs y hy
  obtain ⟨sl,sr⟩ := abs_le.mp hs
  obtain ⟨yl,yr⟩ := abs_le.mp hy
  unfold yearAtSeconds at l r yl yr
  constructor <;> linarith

/-- The selected branch may own either value exactly at a knot. Every
    piece that can own a year strictly inside a pair is one of its members. -/
theorem selected_pair (p : Piece) (hp : p ∈ pieces) (a b : Piece) (hab : (a,b) ∈ joins)
    (y : ℝ) (left : a.lo < y) (right : y < b.hi) (pl : p.lo ≤ y) (ph : y ≤ p.hi) :
    OnPair a b y (value p y) := by
  have partition : ∀ ab ∈ joins, ∀ q ∈ pieces, q = ab.1 ∨ q = ab.2 ∨
      q.hi ≤ ab.1.lo ∨ ab.2.hi ≤ q.lo := by
    set_option maxRecDepth 16384 in decide +kernel
  rcases partition (a,b) hab p hp with h|h|h|h
  · subst p; exact Or.inl ⟨pl, ph, rfl⟩
  · subst p; exact Or.inr ⟨pl, ph, rfl⟩
  · have le : (p.hi : ℝ) ≤ a.lo := by exact_mod_cast h
    linarith
  · have le : (b.hi : ℝ) ≤ p.lo := by exact_mod_cast h
    linarith

theorem all_models (k : ℝ) (low : -2000 ≤ yearAtSeconds k) (high : yearAtSeconds k ≤ 3000)
    (d : ℝ → ℝ) (select : ∀ s, inWindow k s → ∃ p ∈ pieces,
      p.lo ≤ yearAtSeconds s ∧ yearAtSeconds s ≤ p.hi ∧ d s = value p (yearAtSeconds s)) :
    LocalModel k d := by
  obtain ⟨⟨a,b⟩,hab,domain⟩ := all_windows k low high
  apply window_model a b hab k d
  intro s hs
  obtain ⟨l,r⟩ := domain s hs (yearAtSeconds s) (by norm_num)
  obtain ⟨p,hp,pl,ph,eq⟩ := select s hs
  rw [eq]
  exact selected_pair p hp a b hab _ l r pl ph

/-- Use either legal ownership convention at equality. -/
noncomputable def pairOffset (a b : Piece) (leftAtKnot : Bool) (s : ℝ) :=
  let y := yearAtSeconds s
  if y < a.hi ∨ (leftAtKnot = true ∧ y = a.hi) then value a y else value b y

theorem pair_certified (a b : Piece) (mem : (a,b) ∈ joins) (leftAtKnot : Bool)
    (k : ℝ) (hk : yearAtSeconds k = a.hi) : LocalModel k (pairOffset a b leftAtKnot) := by
  apply certified_model a b mem k _ hk
  intro s lo hi
  obtain ⟨_,_,eq,_⟩ := certificates.2 (a,b) mem
  dsimp only [pairOffset]
  split_ifs with h
  · exact Or.inl ⟨lo,h.elim le_of_lt (fun e => e.2.le),rfl⟩
  · exact Or.inr ⟨by rw [← eq]; exact le_of_not_gt (fun e => h (.inl e)),hi,rfl⟩

theorem collision (F G : ℝ → ℝ) {a b : ℝ} (distinct : a ≠ b) (same : F a = F b) :
    ¬ (G (F a) = a ∧ G (F b) = b) := by
  rintro ⟨ha,hb⟩
  exact distinct (ha.symm.trans ((congrArg G same).trans hb))

theorem observation_from_utc (tt tai ut1 utc : ℝ) (a : tt-tai = 32.184)
    (b : tai-utc = 37) : tt-ut1 = 69.184-(ut1-utc) := by linarith

private theorem add_dist (x y z : ℝ) : |x-z| ≤ |x-y|+|y-z| := by
  simpa only [sub_add_sub_cancel] using abs_add_le (x-y) (y-z)

/-- Within one day of a knot, input and all three inverse trial times
    stay inside the certified neighborhood, even at the ancient joins. -/
private theorem window_step {d step : ℝ → ℝ} {k t r : ℝ}
    (model : LocalModel k d) (ht : |t-k| ≤ 133401) (hr : r ≤ 1)
    (rounds : ∀ s, inWindow k s → |step s-(t-d s)| ≤ r) {x : ℝ}
    (hx : inWindow k x) : inWindow k (step x) := by
  have h := rounds x hx
  have hm := model.magnitude x hx
  unfold inWindow
  have z := add_dist (step x) (t-d x) t
  rw [sub_sub_cancel_left, abs_neg] at z
  linarith [add_dist (step x) t k]

/-- End-to-end recovery of a UT input up to one day to either side of a
    certified knot. r includes the numerical evaluation/subtraction budget
    in seconds, f is the forward budget. Set both to zero for exact math. -/
theorem recover_ut {d step : ℝ → ℝ} {k u t f r : ℝ} (model : LocalModel k d)
    (near : |u-k| ≤ 86400) (hf : |t-(u+d u)| ≤ f) (fmax : f ≤ 1) (rmax : r ≤ 1)
    (rounds : ∀ s, inWindow k s → |step s-(t-d s)| ≤ r) :
    |step (step (step t))-u| ≤ ratePerSecond^3*47001+(1+ratePerSecond+ratePerSecond^2)*(joinGap+f+r) := by
  have hu : inWindow k u := by unfold inWindow; linarith
  have mag := model.magnitude u hu
  have e : |t-u| ≤ 47001 := by
    have h := add_dist t (u+d u) u
    rw [add_sub_cancel_left] at h; linarith
  have ht : |t-k| ≤ 133401 := by linarith [add_dist t u k]
  have h₀ : inWindow k t := by unfold inWindow; linarith
  have h₁ := window_step model ht rmax rounds h₀
  have h₂ := window_step model ht rmax rounds h₁
  have err (s : ℝ) (hs : inWindow k s) := inverse_step u t s (step s) d ratePerSecond joinGap f r hf
    (by simpa only [abs_sub_comm u s] using model.modulus u s hu hs) (rounds s hs)
  have h := three_steps |t-u| |step t-u| |step (step t)-u| |step (step (step t))-u| ratePerSecond (joinGap+f+r) (by norm_num [ratePerSecond])
    (by linarith only [err t h₀]) (by linarith only [err (step t) h₁]) (by linarith only [err (step (step t)) h₂])
  nlinarith only [h, mul_le_mul_of_nonneg_left e (by norm_num [ratePerSecond] : (0:ℝ) ≤ ratePerSecond^3)]

/-- TT residual, including a TT that lies inside a splice gap and has no
    real preimage. This argument uses successive differences, not a root. -/
theorem recover_tt {d step : ℝ → ℝ} {k t f r : ℝ} (model : LocalModel k d)
    (near : |t-k| ≤ 133401) (rmax : r ≤ 1)
    (rounds : ∀ s, inWindow k s → |step s-(t-d s)| ≤ r)
    (forward : ℝ → ℝ) (hf : ∀ s, inWindow k s → |forward s-(s+d s)| ≤ f) :
    |forward (step (step (step t)))-t| ≤
      ratePerSecond*(ratePerSecond*(ratePerSecond*47001+joinGap+2*r)+joinGap+2*r)+joinGap+r+f := by
  have h₀ : inWindow k t := by unfold inWindow; linarith
  have h₁ := window_step model near rmax rounds h₀
  have h₂ := window_step model near rmax rounds h₁
  have h₃ := window_step model near rmax rounds h₂
  have e₁ : |step t-t| ≤ 47001 := by
    have h := add_dist (step t) (t-d t) t
    rw [sub_sub_cancel_left, abs_neg] at h
    linarith [rounds t h₀, model.magnitude t h₀]
  have diff (x y : ℝ) (hx : inWindow k x) (hy : inWindow k y) :
      |step x-step y| ≤ ratePerSecond*|x-y|+joinGap+2*r := by
    have h := add_dist (step x) (t-d x) (step y)
    have h' := add_dist (t-d x) (t-d y) (step y)
    rw [sub_sub_sub_cancel_left, abs_sub_comm (d y) (d x), abs_sub_comm (t-d y)] at h'
    linarith [rounds x hx, rounds y hy, model.modulus x y hx hy]
  have e₂ := diff (step t) t h₁ h₀
  have e₃ := diff (step (step t)) (step t) h₂ h₁
  let x := step (step (step t))
  let y := step (step t)
  have h := hf x h₃
  have err := rounds y h₂
  have slope := model.modulus x y h₃ h₂
  have eq : forward x-t = (forward x-(x+d x)) + (step y-(t-d y)) + (d x-d y) := by dsimp [x,y]; ring
  rw [eq]
  have a := abs_add_le (forward x-(x+d x)) (step y-(t-d y))
  have b := abs_add_le ((forward x-(x+d x))+(step y-(t-d y))) (d x-d y)
  dsimp [x,y] at *
  norm_num [ratePerSecond] at *
  linarith

end Celestine.DeltaT
