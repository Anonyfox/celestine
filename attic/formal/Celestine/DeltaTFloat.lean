import Celestine.DeltaT

namespace Celestine.DeltaT.FloatAudit

/-- Conservative binary64 error bound on finite operations in the modeled
    range. The tiny additive term also covers underflow. -/
def u : ℚ := 1/2^53
def tiny : ℚ := 1/2^100
def noise (m : ℚ) := u*m + tiny

structure Box where
  size : ℚ
  err : ℚ
def extent (b : Box) := b.size+b.err
def add (a b : Box) : Box :=
  ⟨a.size+b.size, a.err+b.err+noise (extent a+extent b)⟩
def mul (a b : Box) : Box :=
  ⟨a.size*b.size, extent a*b.err + a.err*b.size + noise (extent a*extent b)⟩
def divide (a : Box) (d : ℚ) : Box :=
  ⟨a.size/d, a.err/d + noise (extent a/d)⟩

def Fits (b : Box) (ideal actual : ℝ) :=
  |ideal| ≤ b.size ∧ |actual-ideal| ≤ b.err
def Rounded (x y : ℝ) := |y-x| ≤ (u:ℝ)*|x|+(tiny:ℝ)

private theorem ext_bound {b : Box} {x a : ℝ} (h : Fits b x a) : |a| ≤ (extent b : ℝ) := by
  have hh := abs_add_le (a-x) x
  rw [sub_add_cancel] at hh
  unfold extent
  push_cast
  linarith [h.1,h.2]

private theorem accumulated (v x z : ℝ) (e m : ℚ) (hx : |x-v| ≤ e) (hm : |x| ≤ m)
    (h : Rounded x z) : |z-v| ≤ ((e+noise m : ℚ) : ℝ) := by
  have hh := abs_add_le (z-x) (x-v)
  rw [sub_add_sub_cancel] at hh
  unfold noise; push_cast
  unfold Rounded at h
  linarith only [hh,hx,h,mul_le_mul_of_nonneg_left hm (by norm_num [u] : (0:ℝ) ≤ u)]

theorem fits_add {a b : Box} {x y s t v : ℝ} (hx : Fits a x s)
    (hy : Fits b y t) (h : Rounded (s+t) v) : Fits (add a b) (x+y) v := by
  constructor
  · simpa [add] using (abs_add_le x y).trans (add_le_add hx.1 hy.1)
  · apply accumulated _ (s+t) _ (a.err+b.err) _
    · rw [show s+t-(x+y) = (s-x)+(t-y) by ring]
      simpa using (abs_add_le ..).trans (add_le_add hx.2 hy.2)
    · simpa using (abs_add_le ..).trans (add_le_add (ext_bound hx) (ext_bound hy))
    · exact h

theorem fits_mul {a b : Box} {x y s t v : ℝ} (hx : Fits a x s)
    (hy : Fits b y t) (h : Rounded (s*t) v) : Fits (mul a b) (x*y) v := by
  constructor
  · rw [abs_mul]
    simpa [mul] using mul_le_mul hx.1 hy.1 (abs_nonneg _) ((abs_nonneg _).trans hx.1)
  · apply accumulated _ (s*t) _ (extent a*b.err+a.err*b.size) _
    · rw [show s*t-x*y = s*(t-y)+(s-x)*y by ring]
      apply (abs_add_le ..).trans
      rw [abs_mul,abs_mul]
      push_cast
      exact add_le_add (mul_le_mul (ext_bound hx) hy.2 (abs_nonneg _) ((abs_nonneg _).trans (ext_bound hx)))
        (mul_le_mul hx.2 hy.1 (abs_nonneg _) ((abs_nonneg _).trans hx.2))
    · rw [abs_mul]; push_cast
      exact mul_le_mul (ext_bound hx) (ext_bound hy) (abs_nonneg _) ((abs_nonneg _).trans (ext_bound hx))
    · exact h

theorem fits_div {a : Box} {x s v : ℝ} {d : ℚ} (hd : 0 < d) (hx : Fits a x s)
    (h : Rounded (s/d) v) : Fits (divide a d) (x/d) v := by
  have hp : (0:ℝ) < d := by exact_mod_cast hd
  constructor
  · rw [abs_div,abs_of_pos hp]; simpa [divide] using div_le_div_of_nonneg_right hx.1 hp.le
  · apply accumulated _ (s/d) _ (a.err/d) _
    · rw [← sub_div,abs_div,abs_of_pos hp]; simpa using div_le_div_of_nonneg_right hx.2 hp.le
    · rw [abs_div,abs_of_pos hp]; simpa using div_le_div_of_nonneg_right (ext_bound hx) hp.le
    · exact h

/-- Straight-line evaluation graph. diff uses an exactly stored year origin;
    division operands are positive exactly stored denominators. A knot leaf
    covers the small accumulated error in the build-time table decoder. -/
inductive E where
  | lit (c : ℚ) | knot (c : ℚ) | diff (origin : ℚ)
  | plus (a b : E) | times (a b : E) | div (a : E) (d : ℚ) | neg (a : E)
  deriving Inhabited

def box (lo hi : ℚ) : E → Box
  | .lit c => ⟨|c|,noise |c|⟩
  | .knot c => ⟨|c|,1/10^12⟩
  | .diff o => let m := max |lo-o| |hi-o|; ⟨m,noise m⟩
  | .plus a b => add (box lo hi a) (box lo hi b)
  | .times a b => mul (box lo hi a) (box lo hi b)
  | .div a d => divide (box lo hi a) d
  | .neg a => box lo hi a

noncomputable def ideal (y : ℝ) : E → ℝ
  | .lit c | .knot c => c
  | .diff o => y-o
  | .plus a b => ideal y a + ideal y b
  | .times a b => ideal y a * ideal y b
  | .div a d => ideal y a / d
  | .neg a => -ideal y a

inductive Runs (y : ℝ) : E → ℝ → Prop where
  | lit (c : ℚ) (r : ℝ) : Rounded c r → Runs y (.lit c) r
  | knot (c : ℚ) (r : ℝ) : |r-c| ≤ 1/10^12 → Runs y (.knot c) r
  | diff (o : ℚ) (r : ℝ) : Rounded (y-o) r → Runs y (.diff o) r
  | plus {a b s t v} : Runs y a s → Runs y b t → Rounded (s+t) v → Runs y (.plus a b) v
  | times {a b s t v} : Runs y a s → Runs y b t → Rounded (s*t) v → Runs y (.times a b) v
  | div {a : E} {d : ℚ} {s v : ℝ} : 0 < d → Runs y a s → Rounded (s/d) v → Runs y (.div a d) v
  | neg {a s} : Runs y a s → Runs y (.neg a) (-s)

theorem graph_error (lo hi : ℚ) (y : ℝ) (hl : lo ≤ y) (hh : y ≤ hi) {e v}
    (run : Runs y e v) : Fits (box lo hi e) (ideal y e) v := by
  induction run with
  | lit c r h => simpa [box,ideal,Fits,noise,Rounded] using h
  | knot c r h => simpa [box,ideal,Fits] using h
  | diff o r h =>
    let m := max |lo-o| |hi-o|
    have hm : |y-o| ≤ (m : ℝ) := by
      dsimp [m]; push_cast
      apply abs_le.mpr
      constructor
      · have hb := le_max_left |(lo:ℝ)-o| |(hi:ℝ)-o|
        linarith [neg_abs_le ((lo:ℝ)-o)]
      · exact (sub_le_sub_right hh _).trans ((le_abs_self _).trans (le_max_right ..))
    refine ⟨hm,?_⟩
    change |r-(y-o)| ≤ (noise m : ℝ)
    unfold noise Rounded at *; push_cast
    linarith only [h, mul_le_mul_of_nonneg_left hm (by norm_num [u] : (0:ℝ) ≤ u)]
  | plus _ _ h ha hb => exact fits_add ha hb h
  | times _ _ h ha hb => exact fits_mul ha hb h
  | div hd _ h ha => exact fits_div hd ha h
  | neg _ ha =>
    refine ⟨by simpa [box,ideal] using ha.1, ?_⟩
    simpa only [box, ideal, neg_sub_neg, abs_sub_comm] using ha.2


private def sum : List ℚ → List ℚ → List ℚ
  | [], b => b
  | a, [] => a
  | a::as, b::bs => (a+b) :: sum as bs

private def product (a : List ℚ) (b : List ℚ) : List ℚ :=
  match a with
  | [] => []
  | c::cs => sum (b.map (c*·)) (0::product cs b)

private def coefficients : E → List ℚ
  | .lit c | .knot c => [c]
  | .diff o => [-o,1]
  | .plus a b => sum (coefficients a) (coefficients b)
  | .times a b => product (coefficients a) (coefficients b)
  | .neg a => (coefficients a).map (-·)
  | .div a d => (coefficients a).map (·/d)

private theorem sum_val (x : ℝ) (a b : List ℚ) :
    horner x (sum a b) = horner x a + horner x b := by
  induction a generalizing b with
  | nil => simp [sum,horner]
  | cons c cs ih => cases b <;> simp [sum,horner,ih]; ring

private theorem scale_val (x : ℝ) (k : ℚ) (cs : List ℚ) :
    horner x (cs.map (k*·)) = k * horner x cs := by
  induction cs with
  | nil => simp [horner]
  | cons c cs ih => simp [horner,ih]; ring

private theorem prod_val (x : ℝ) (a b : List ℚ) :
    horner x (product a b) = horner x a * horner x b := by
  induction a with
  | nil => simp [product,horner]
  | cons c cs ih => rw [product,sum_val,scale_val]; simp [horner,ih]; ring

private theorem polynomial_identity (y : ℝ) (e : E) :
    horner y (coefficients e) = ideal y e := by
  induction e with
  | lit c | knot c => simp [ideal,coefficients,horner]
  | diff o => simp [ideal,coefficients,horner]; ring
  | plus a b ha hb => simp [ideal,coefficients,sum_val,ha,hb]
  | times a b ha hb => simp [ideal,coefficients,prod_val,ha,hb]
  | neg a ha =>
    simp only [coefficients,ideal]
    rw [show (fun z : ℚ => -z) = ((-1 : ℚ)*·) by funext; ring, scale_val, ha]
    simp
  | div a d ha =>
    simp only [coefficients,ideal]
    rw [show (fun z : ℚ => z/d) = (d⁻¹*·) by funext; ring, scale_val, ha]
    push_cast; ring

private def expand (x : E) : List ℚ → E
  | [] => .lit 0
  | c::cs => .plus (.lit c) (.times x (expand x cs))

private theorem expand_val (y : ℝ) (x : E) (cs : List ℚ) :
    ideal y (expand x cs) = horner (ideal y x) cs := by
  induction cs <;> simp [ideal,expand,horner, *]

private def reference (p : Piece) := E.plus
  (expand (.div (.diff p.origin) p.scale) p.coeff) (.times (.diff p.pivot) (.lit p.tilt))

/-- Source evaluation order of the retained real model. In particular the
    observed path multiplies by the interval numerator before dividing. -/
private def actual (p : Piece) : E := Id.run do
  let x := E.div (.diff p.origin) p.scale
  if p.lo < -500 then
    return .plus (.plus (.lit (-20)) (.times (.times (.lit 32) x) x)) (.lit (-0.02366094))
  if p.lo ≥ 2800 then return .plus (.times (.times (.lit 32.5) x) x) (.lit (-320))
  if 1800 ≤ p.lo && p.lo < 2026.75 then
    let a := p.coeff[0]!
    let b := a+p.coeff[1]!
    return .plus (.knot a) (.div (.times (.plus (.knot b) (.neg (.knot a))) (.diff p.lo)) (p.hi-p.lo))
  let base := expand x p.coeff
  if p.lo = 500 then return .plus base (.times (.lit 0.08711875) (.div (.neg (.diff 1000)) 500))
  if p.lo = 1501 then return .plus base (.neg (.times (.lit 0.25111454) (.div (.diff 1501) 99)))
  if p.lo = 1699 then return .plus base (.neg (.times (.lit 0.16212793) (.diff 1699)))
  return base

/-- Trailing zero coefficients can arise from the zero constant in Horner
    evaluation. Remove them for the symbolic identity certificate. -/
private def trim : List ℚ → List ℚ
  | [] => []
  | c::cs => match trim cs with
    | [] => if c = 0 then [] else [c]
    | d::ds => c::d::ds

private theorem trim_val (y : ℝ) (cs : List ℚ) : horner y (trim cs) = horner y cs := by
  induction cs with
  | nil => rfl
  | cons c cs ih =>
    rw [trim]
    split <;> rename_i h
    · rw [h] at ih
      have zero : horner y cs = 0 := ih.symm
      split_ifs with hc <;> simp [horner, *]
    · simp only [horner]
      rw [← ih, h]
      rfl

theorem graph_certificates : ∀ p ∈ pieces,
    trim (coefficients (actual p)) = trim (coefficients (reference p)) ∧
    (box p.lo p.hi (actual p)).err ≤ 1/10^9 := by
  set_option maxRecDepth 32768 in decide +kernel

theorem compiled_piece_error (p : Piece) (mem : p ∈ pieces) (y v : ℝ)
    (lo : p.lo ≤ y) (hi : y ≤ p.hi) (run : Runs y (actual p) v) :
    |v-value p y| ≤ 1/10^9 := by
  have ⟨eq,hb⟩ := graph_certificates p mem
  have id := congrArg (horner y) eq
  simp only [trim_val, polynomial_identity] at id
  simp only [reference,ideal,expand_val] at id
  have bound := (graph_error _ _ _ lo hi run).2
  rw [id] at bound
  exact bound.trans (by simpa using (Rat.cast_le (K := ℝ)).mpr hb)


private def tableTrace (first : Box) : List (ℚ × ℚ) → List Box
  | [] => [first]
  | (_,tenths)::tail =>
    first :: tableTrace (add first (divide ⟨|tenths|,noise |tenths|⟩ 10)) tail

/-- All 49 knot ordinates, including error from decoding incremental tenths. -/
theorem stored_knots : ∀ b ∈ tableTrace ⟨13.75612436,noise 13.75612436⟩ increments,
    b.err ≤ 1/10^12 := by set_option maxRecDepth 8192 in decide +kernel

private def decimalYear := E.plus (.lit 2000) (.div (.diff 2451545) 365.25)

theorem decimal_year_error (jd rounded : ℝ) (lo : 980000 ≤ jd) (hi : jd ≤ 2830000)
    (run : Runs jd decimalYear rounded) :
    |rounded - (2000+(jd-2451545)/365.25)| ≤ 2/10^12 := by
  have b := (graph_error 980000 2830000 jd (by simpa using lo) (by simpa using hi) run).2
  have cert : (box 980000 2830000 decimalYear).err ≤ 2/10^12 := by decide +kernel
  have h := b.trans ((Rat.cast_le (K := ℝ)).mpr cert)
  norm_num [decimalYear,ideal] at h ⊢
  exact h

/-- Include the possibility that year rounding selected the opposite side of
    a splice. Both years belong to the same adjacent pair in this bound. -/
theorem offset_error {a b : Piece} (mem : (a,b) ∈ joins) (y z d e v : ℝ)
    (hy : OnPair a b y d) (hz : OnPair a b z e) (input : |y-z| ≤ 2/10^12)
    (evaluation : |v-e| ≤ 1/10^9) : |v-d| ≤ 4/10^9 := by
  have h := knot_modulus a b mem y z d e hy hz
  have ht := abs_add_le (v-e) (e-d)
  rw [sub_add_sub_cancel,abs_sub_comm e d] at ht
  linarith

/-- Compose year conversion, branch ownership and the actual operation graph.
    A rounded year on the opposite side of the knot is explicitly allowed. -/
theorem evaluated_offset (a b : Piece) (mem : (a,b) ∈ joins) (jd z d v : ℝ)
    (lo : 980000 ≤ jd) (hi : jd ≤ 2830000)
    (hy : OnPair a b (2000+(jd-2451545)/365.25) d) (year : Runs jd decimalYear z)
    (branch : (a.lo ≤ z ∧ z ≤ a.hi ∧ Runs z (actual a) v) ∨
              (b.lo ≤ z ∧ z ≤ b.hi ∧ Runs z (actual b) v)) : |v-d| ≤ 4/10^9 := by
  have yr := decimal_year_error jd z lo hi year
  rw [abs_sub_comm] at yr
  have hp := List.of_mem_zip (show (a,b) ∈ pieces.zip pieces.tail from mem)
  rcases branch with ⟨l,h,r⟩ | ⟨l,h,r⟩
  · exact offset_error mem _ z d (value a z) v hy (.inl ⟨l,h,rfl⟩) yr
      (compiled_piece_error a hp.1 z v l h r)
  · have hb : b ∈ pieces := List.mem_of_mem_tail hp.2
    exact offset_error mem _ z d (value b z) v hy (.inr ⟨l,h,rfl⟩) yr
      (compiled_piece_error b hb z v l h r)

/-- Every evaluated year from −2000 through 3000, including the polynomial
    interiors, has the same 4 ns arithmetic limit. The exact and rounded
    selectors need only return pieces owning their respective inputs. -/
theorem catalog_offset (jd z v : ℝ) (p q : Piece) (hp : p ∈ pieces) (hq : q ∈ pieces)
    (low : -2000 ≤ 2000+(jd-2451545)/365.25) (high : 2000+(jd-2451545)/365.25 ≤ 3000)
    (pl : p.lo ≤ 2000+(jd-2451545)/365.25) (ph : 2000+(jd-2451545)/365.25 ≤ p.hi)
    (ql : q.lo ≤ z) (qh : z ≤ q.hi) (yr : Runs jd decimalYear z)
    (run : Runs z (actual q) v) : |v - value p (2000+(jd-2451545)/365.25)| ≤ 4/10^9 := by
  let k := (jd-2451545)*86400
  have eq : yearAtSeconds k = 2000+(jd-2451545)/365.25 := by unfold yearAtSeconds k; ring
  obtain ⟨⟨a,b⟩,hab,dom⟩ := all_windows k (by rwa [eq]) (by rwa [eq])
  have win : inWindow k k := by simp [inWindow]
  have err := decimal_year_error jd z (by norm_num at low; linarith only [low])
    (by norm_num at high; linarith only [high]) yr
  have h₁ := dom k win _ (show |yearAtSeconds k-yearAtSeconds k| ≤ 2/10^12 by norm_num)
  have h₂ := dom k win z (by rwa [eq])
  rw [eq] at h₁
  apply offset_error hab _ z _ (value q z) v
  · exact selected_pair p hp a b hab _ h₁.1 h₁.2 pl ph
  · exact selected_pair q hq a b hab _ h₂.1 h₂.2 ql qh
  · rwa [abs_sub_comm]
  · exact compiled_piece_error q hq z v ql qh run


/-- For one ceil(year-first) bucket the comparison selects the preceding
    or following segment. The generated index audit verifies the two outer
    endpoint bounds in every bucket. -/
theorem bucket_bracket (left candidate right y : ℝ) (lo : left ≤ y) (hi : y ≤ right) :
    if y ≤ candidate then left ≤ y ∧ y ≤ candidate else candidate ≤ y ∧ y ≤ right := by
  split_ifs with h
  · exact ⟨lo,h⟩
  · exact ⟨le_of_not_ge h,hi⟩

/-- A nearest binary64 has at most half the spacing of any representable
    grid covering its bin. At the modeled JDs, spacing 2⁻³¹ days suffices. -/
theorem nearest_grid (x z h : ℝ) (hp : 0 < h)
    (nearest : ∀ i : ℤ, |z-x| ≤ |(i:ℝ)*h-x|) : |z-x| ≤ h/2 := by
  let i := ⌊x/h+1/2⌋
  have a := Int.floor_le (x/h+1/2)
  have b := Int.lt_floor_add_one (x/h+1/2)
  change (i:ℝ) ≤ x/h+1/2 at a
  change x/h+1/2 < (i:ℝ)+1 at b
  apply (nearest i).trans
  apply abs_le.mpr
  have one := (le_div_iff₀ hp).mp (by linarith : (i:ℝ)-1/2 ≤ x/h)
  have two := (div_lt_iff₀ hp).mp (by linarith : x/h < (i:ℝ)+1/2)
  constructor <;> linarith

/-- Aggregate ΔT error, rounded seconds-to-days division and final JD
    add/subtract. The sign of the offset can be reversed for inversion. -/
theorem date_rounding (jd d v days result : ℝ) (hm : |d| ≤ 47000)
    (he : |v-d| ≤ 4/10^9) (hd : Rounded (v/86400) days)
    (hj : |result-(jd+days)| ≤ 1/2^32) :
    |(result-jd)*86400-d| ≤ 20121/10^9 := by
  have h := abs_add_le (v-d) d
  rw [sub_add_cancel] at h
  have hv : |v| ≤ 47001 := by linarith
  unfold Rounded at hd
  rw [abs_div] at hd
  norm_num [u,tiny] at hd
  have id : (result-jd)*86400-d = (result-(jd+days))*86400 + (days-v/86400)*86400 + (v-d) := by ring
  rw [id]
  have z := abs_add_le ((result-(jd+days))*86400 + (days-v/86400)*86400) (v-d)
  have w := abs_add_le ((result-(jd+days))*86400) ((days-v/86400)*86400)
  rw [abs_mul,abs_mul] at w
  norm_num at w hj
  linarith

/-- Plug the roundoff budgets into the two inverse bounds. Exact and
    binary64 numbers below are seconds (strict upper limits). -/
theorem numeric_limits :
    let q : ℚ := 27/31557600
    let j : ℚ := 1/400000000
    let r : ℚ := 20121/10^9
    q^3*47001+(1+q+q^2)*j < 2501/10^12 ∧
    q^3*47001+(1+q+q^2)*(j+r+r) < 4025/10^8 ∧
    q*(q*(q*47001+j+2*r)+j+2*r)+j+r+r < 4025/10^8 := by decide +kernel


/-- A rounded year still lies inside the same pair for every trial time in
    the inverse proof. The pair is substantially wider than the trial region. -/
theorem evaluation_domain (a b : Piece) (mem : (a,b) ∈ joins) (jd k z : ℝ)
    (hk : yearAtSeconds k = a.hi) (hw : inWindow k ((jd-2451545)*86400))
    (yr : |z-(2000+(jd-2451545)/365.25)| ≤ 2/10^12) :
    980000 ≤ jd ∧ jd ≤ 2830000 ∧ a.lo ≤ z ∧ z ≤ b.hi := by
  have limits : ∀ p ∈ joins, (-500:ℚ) ≤ p.1.hi ∧ p.1.hi ≤ 2800 := by
    set_option maxRecDepth 8192 in decide +kernel
  obtain ⟨hl,hh⟩ := limits (a,b) mem
  obtain ⟨_,_,eq,wl,wr,_⟩ := certificates.2 (a,b) mem
  have t₁ : (-500:ℝ) ≤ a.hi := by exact_mod_cast hl
  have t₂ : (a.hi:ℝ) ≤ 2800 := by exact_mod_cast hh
  have t₃ : (1/4:ℝ) ≤ (a.hi:ℝ)-a.lo := by simpa using (Rat.cast_le (K := ℝ)).mpr wl
  have t₄ : (1/4:ℝ) ≤ (b.hi:ℝ)-b.lo := by simpa using (Rat.cast_le (K := ℝ)).mpr wr
  have t₅ : (a.hi:ℝ) = b.lo := by exact_mod_cast eq
  have dist := abs_le.mp hw
  have err := abs_le.mp yr
  unfold yearAtSeconds at hk
  obtain ⟨dl,dr⟩ := dist
  obtain ⟨el,er⟩ := err
  norm_num at el er t₃ t₄
  exact ⟨by linarith only [hk,dl,t₁], by linarith only [hk,dr,t₂],
    by linarith only [hk,dl,el,t₃], by linarith only [hk,dr,er,t₄,t₅]⟩

theorem ut_bound_seconds {d step : ℝ → ℝ} {k u t : ℝ}
    (model : LocalModel k d) (near : |u-k| ≤ 86400)
    (hf : |t-(u+d u)| ≤ 20121/10^9)
    (hr : ∀ s, inWindow k s → |step s-(t-d s)| ≤ 20121/10^9) :
    |step (step (step t))-u| < 4025/10^8 :=
  (recover_ut model near hf (by norm_num) (by norm_num) hr).trans_lt (by norm_num [ratePerSecond,joinGap])

theorem tt_bound_seconds {d step : ℝ → ℝ} {k t : ℝ}
    (model : LocalModel k d) (near : |t-k| ≤ 133401)
    (hr : ∀ s, inWindow k s → |step s-(t-d s)| ≤ 20121/10^9)
    (forward : ℝ → ℝ) (hf : ∀ s, inWindow k s → |forward s-(s+d s)| ≤ 20121/10^9) :
    |forward (step (step (step t)))-t| < 4025/10^8 :=
  (recover_tt model near (by norm_num) hr forward hf).trans_lt (by norm_num [ratePerSecond,joinGap])

end Celestine.DeltaT.FloatAudit
