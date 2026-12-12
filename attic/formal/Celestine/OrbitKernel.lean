import Celestine.HarmonicSeries
import Celestine.PhaseGrid

namespace Celestine.OrbitKernel

/-! ## Fourier terms and derivative accumulation -/

/-- Factor a repeated frequency once. A and B have already absorbed
    amplitude and phase. All arguments are radians per Julian millennium. -/
theorem carrier (a b w t : ℝ) :
    a * Real.cos (b+w*t) =
      (a*Real.cos b)*Real.cos (w*t) - (a*Real.sin b)*Real.sin (w*t) := by
  rw [Real.cos_add]; ring

/-- Derivative after factoring a common frequency. -/
theorem carrier_rate (a b w t : ℝ) :
    -a*w*Real.sin (b+w*t) =
      -w*((a*Real.sin b)*Real.cos (w*t)+(a*Real.cos b)*Real.sin (w*t)) := by
  rw [Real.sin_add]; ring

/-- Velocity and acceleration of the shared Cartesian carrier. -/
theorem cartesian_rate (a b w t : ℝ) :
    HasDerivAt (fun x => a*Real.cos (w*x)+b*Real.sin (w*x))
      (w*(b*Real.cos (w*t)-a*Real.sin (w*t))) t := by
  have h := (hasDerivAt_id' t).const_mul w
  convert (h.cos.const_mul a).add (h.sin.const_mul b) using 1
  ring

/-- Acceleration of the same carrier. -/
theorem cartesian_accel (a b w t : ℝ) :
    HasDerivAt (fun x => w*(b*Real.cos (w*x)-a*Real.sin (w*x)))
      (-(w*w)*(a*Real.cos (w*t)+b*Real.sin (w*t))) t := by
  have h := (hasDerivAt_id' t).const_mul w
  convert ((h.cos.const_mul b).sub (h.sin.const_mul a)).const_mul w using 1
  ring

/-- Second derivative of a Fourier order folded by Horner, per Julian
    millennium squared. Velocity must be read before the first update. -/
theorem horner_acceleration {p v w : ℝ → ℝ} {a b t : ℝ}
    (hp : HasDerivAt p (v t) t) (hv : HasDerivAt v a t) (hw : HasDerivAt w b t) :
    HasDerivAt (fun x => v x*x+p x+w x) (a*t+2*v t+b) t := by
  convert ((hv.mul (hasDerivAt_id' t)).add hp).add hw using 1
  ring

/-- A tail can be skipped only with separate position and rate budgets. -/
theorem omitted_order (a b w t p dp : ℝ) :
    |p*(a*Real.cos (b+w*t))| ≤ |p| * |a| ∧
    |dp*(a*Real.cos (b+w*t))-p*a*w*Real.sin (b+w*t)| ≤
      |dp| * |a| + |p*a*w| := by
  have bound (x : ℝ) : |x*(a*Real.cos (b+w*t))| ≤ |x| * |a| := by
    rw [← mul_assoc, abs_mul]
    simpa [abs_mul] using mul_le_mul_of_nonneg_left (Real.abs_cos_le_one (b+w*t)) (abs_nonneg (x*a))
  refine ⟨bound _, (abs_sub ..).trans (add_le_add (bound _) ?_)⟩
  rw [abs_mul]
  simpa using mul_le_mul_of_nonneg_left (Real.abs_sin_le_one (b+w*t)) (abs_nonneg (p*a*w))

/-- The selected rates are a prefix measured in flat triple slots. -/
theorem split_loop (k n leading : ℕ) (full : Bool) (order : ℕ) (inside : k < n) :
    k < (if full then n else if order = 0 then min n leading else 0) ↔
      full = true ∨ (order = 0 ∧ k < leading) := by
  cases full <;> by_cases order = 0 <;> simp_all

/-! ## Packed coefficients and Chebyshev joins -/

/-- Printable radix encoding. A terminal stores the remaining quotient.
    The parity bit in the first digit suffices for every even radix. -/
theorem unpack (x base terminal : ℕ) (large : terminal ≤ x) :
    terminal + (x-terminal)%base + base*((x-terminal)/base) = x := by
  rw [add_assoc, Nat.mod_add_div]; omega

/-- Inverse of the unsigned signed-integer encoding. -/
theorem zigzag (n : ℤ) :
    let z := if 0 ≤ n then 2*n else -2*n-1
    (if z%2 = 0 then z/2 else -((z+1)/2)) = n := by
  dsimp; split_ifs <;> omega

/-- The five deployed radices use printable characters other than
    backslash. Continuation codes need only one addition to decode. -/
theorem digits (base d last : ℕ) (b : base ≤ 48) (cont : d < base)
    (terminal : last < 90-base) :
    let first := 35+base
    let code := first+last
    let emitted := if code < 92 then code else code+1
    35+d < first ∧ 35+d+(55-base) = d+(90-base) ∧
      first ≤ emitted ∧ emitted ≤ 125 ∧ emitted ≠ 92 ∧
      (if emitted < 92 then emitted-first else emitted-(first+1)) = last := by
  dsimp; split_ifs <;> omega

/-- After consuming a continuation, the remaining unsigned value
    preserves the same invariant. All partial sums are nonnegative. -/
theorem digit_step (s place digit base rest : ℕ)
    (small : s+place*(digit+base*rest) < 2^53) :
    s+place*digit+place*base*rest = s+place*(digit+base*rest) ∧
    s+place*digit < 2^53 ∧ place*digit < 2^53 := by
  rw [Nat.mul_add,← Nat.mul_assoc] at small
  refine ⟨by ring, ?_⟩
  omega

theorem digit_parity (lo base rest : ℕ) (even : base%2 = 0) :
    (lo+base*rest)%2 = lo%2 := by simp [Nat.add_mod,Nat.mul_mod,even]

/-- Extract the shared decimal exponent and integer mantissa exactly. -/
theorem decimal (m e : ℕ) (he : e < 8) :
    (8*m+e)/8=m ∧ (8*m+e)%8=e := by omega

/-- Endpoint values and normalized derivatives from the Chebyshev
    recurrence T_{k+1}=2x T_k-T_{k-1} and its derivative. -/
theorem endpoint_step (k x : ℤ) (edge : x=1 ∨ x= -1) (s : ℤ) :
    2*x*s-x*s = x*s ∧
    2*s+2*x*(x*s*k^2)-s*(k-1)^2 = s*(k+1)^2 := by
  rcases edge with rfl|rfl <;> constructor <;> ring

/-- At x = -1, T_k contributes (-1)^k and T'_k contributes
    -(-1)^k k². The preceding segment ends at x = 1. Its value and
    derivative determine the new constant and linear terms uniquely.
    The two segments have equal duration. Units are integer nano-AU. -/
theorem join (value slope evenSum signedSlope b0 b1 : ℤ) :
    (b0-b1+evenSum = value ∧ b1-signedSlope = slope) ↔
      (b1 = slope+signedSlope ∧ b0 = value+b1-evenSum) := by omega

/-- The measured degree is 18 and integer coefficients are below 2^35.
    Even a sum of 38 signed slope terms fits in a binary64 significand. -/
theorem join_exact (total term : ℤ) (count : ℕ) (n : count < 38)
    (bound : |total| ≤ count*324*(2:ℤ)^35) (one : |term| ≤ 324*(2:ℤ)^35) :
    |total+term| ≤ ((count:ℤ)+1)*324*2^35 ∧ |total+term| < 2^53 := by
  have := abs_add_le total term
  constructor <;> omega

/-- Three interleaved components, degree 0 through 18. -/
theorem join_index (k axis : ℕ) (hk : k < 19) (ha : axis < 3) :
    3*k+axis < 57 ∧ axis+3 < 57 := by omega

/-! ## Light time and solar deflection -/

/-- Delay in days for distance in AU, with one retarded emission update.
    The contraction factor is light days/AU times the speed bound in AU/day. -/
theorem delay_error (range : ℝ → ℝ) (c v d exact : ℝ)
    (pos : 0 ≤ c) (lip : ∀ a b, |range a-range b| ≤ v*|a-b|)
    (fixed : c*range exact = exact) :
    |c*range d-exact| ≤ c*v*|d-exact| := by
  calc
    _ = |c*(range d-range exact)| := by rw [mul_sub,fixed]
    _ ≤ _ := by rw [abs_mul,abs_of_nonneg pos,mul_assoc]; exact mul_le_mul_of_nonneg_left (lip ..) pos

/-- The derivative of an emitted coordinate includes the light-time rate. -/
theorem emission {p d : ℝ → ℝ} {t v q : ℝ} (hd : HasDerivAt d q t)
    (hp : HasDerivAt p v (t-d t)) :
    HasDerivAt (fun u => p (u-d u)) (v*(1-q)) t :=
  hp.comp t ((hasDerivAt_id' t).sub hd)

/-- Distance derivative away from zero range. -/
theorem norm_rate {rr : ℝ → ℝ} {t dot : ℝ}
    (h : HasDerivAt rr (2*dot) t) (pos : 0 < rr t) :
    HasDerivAt (fun x => Real.sqrt (rr x)) (dot/Real.sqrt (rr t)) t := by
  convert h.sqrt pos.ne' using 1
  ring

/-- Near solar conjunction the dot product is negative. Rationalize
    |q||e| + q·e with Lagrange's identity so the denominator adds
    magnitudes instead of subtracting nearly equal ones. Units AU². -/
theorem opposed (x y z a b c m : ℝ)
    (norms : m^2 = (x*x+y*y+z*z)*(a*a+b*b+c*c))
    (positive : 0 < m) (opposite : x*a+y*b+z*c < 0) :
    ((y*c-z*b)^2+(z*a-x*c)^2+(x*b-y*a)^2)/(m-(x*a+y*b+z*c)) =
      m+(x*a+y*b+z*c) := by
  rw [div_eq_iff (by linarith : m-(x*a+y*b+z*c) ≠ 0)]
  linear_combination -norms

/-- The unclamped denominator rate used in solar deflection. -/
theorem product_rate (e d a b : ℝ) (he : 0 < e) (hd : 0 < d) :
    (a*d+e*b)/(e*d) = a/e+b/d := by field_simp

/-- Relative derivative of the clamped denominator em * (qe*ε/em²). -/
theorem clamped {e q : ℝ → ℝ} {t a b eps : ℝ}
    (he : HasDerivAt e a t) (hq : HasDerivAt q b t) (pos : 0 < e t)
    (p : 0 < q t) :
    HasDerivAt (fun x => e x*(q x*eps/(e x*e x)))
      ((b/q t-a/e t)*(e t*(q t*eps/(e t*e t)))) t := by
  convert he.mul ((hq.mul_const eps).div (he.mul he) (mul_pos pos pos).ne') using 1
  simp only [Pi.mul_apply, Pi.div_apply]
  field_simp
  ring

/-- A scalar component of the solar bending correction, AU, TT days.
    D is the active denominator (including the observer distance).
    At equality of the two branches this gives a one-sided tangent
    of the selected smooth extension, not a derivative of max. -/
theorem bending {rr er e r d : ℝ → ℝ} {t a b v u w k : ℝ}
    (ha : HasDerivAt rr a t) (hb : HasDerivAt er b t)
    (hv : HasDerivAt e v t) (hu : HasDerivAt r u t)
    (hw : HasDerivAt d w t) (pos : 0 < d t) :
    HasDerivAt (fun x => k/d x*(rr x*e x-er x*r x))
      (k/d t*(a*e t+rr t*v-(b*r t+er t*u))-
       (w/d t)*(k/d t*(rr t*e t-er t*r t))) t := by
  convert ((hasDerivAt_const t k).div hw pos.ne').mul
    ((ha.mul hv).sub (hb.mul hu)) using 1
  simp only [Pi.mul_apply, Pi.sub_apply, Pi.div_apply]
  field_simp
  ring

/-- Sixth-order independent rate check. The even part cancels in
    symmetric pairs. The weights recover the linear coefficient for
    every polynomial of degree at most six, time in days. -/
theorem symmetric_check (a b c h : ℝ) (nz : h ≠ 0) :
    let odd := fun t => 2*(a*t+b*t^3+c*t^5)
    (45*odd h-9*odd (2*h)+odd (3*h))/(60*h) = a := by
  dsimp; field_simp; ring

/-! ## Mean-frame solar inversion -/

/-- Apparent mean-frame solar longitude in degrees. Time in TT days,
    longitude in radians, positive Earth radius in AU. Latitude and
    its FK5 offset do not enter this projection. -/
theorem solar_rate {l r : ℝ → ℝ} {t dl dr rad : ℝ}
    (hl : HasDerivAt l dl t) (hr : HasDerivAt r dr t) (pos : 0 < r t) :
    HasDerivAt (fun x => l x/rad+180-(0.09033+20.4898/r x)/3600)
      (dl/rad+20.4898*dr/(3600*r t*r t)) t := by
  convert ((hl.div_const rad).add_const 180).sub
    ((((hasDerivAt_const t (20.4898:ℝ)).div hr pos.ne').const_add 0.09033).div_const 3600) using 1
  field_simp
  ring

/-- Fixed mean-frame solar targets in degrees. On the monotone modern
    interval, when neither endpoint lies in the uncertainty strip, the
    affine centre alone decides existence of a unique strict crossing.
    The hypotheses include the endpoint tolerance in the radius. -/
theorem solar_window {f : ℝ → ℝ} {a b l u goal radius : ℝ}
    (ordered : a ≤ b) (continuous : ContinuousOn f (Set.Icc a b))
    (motion : StrictMonoOn f (Set.Icc a b))
    (left : |f a-l| ≤ radius) (right : |f b-u| ≤ radius)
    (awayL : radius < |goal-l|) (awayR : radius < |goal-u|) :
    (∃! t, t ∈ Set.Ioo a b ∧ f t = goal) ↔ l < goal ∧ goal < u := by
  have ha := Set.left_mem_Icc.mpr ordered
  have hb := Set.right_mem_Icc.mpr ordered
  rw [abs_le] at left right
  rw [lt_abs] at awayL awayR
  constructor
  · rintro ⟨t, ⟨ht, rfl⟩, _⟩
    have mid := Set.Ioo_subset_Icc_self ht
    have h₁ := motion ha mid ht.1
    have h₂ := motion mid hb ht.2
    constructor <;> rcases awayL with h|h <;> rcases awayR with j|j <;> linarith
  · rintro ⟨hl,hu⟩
    have lt : f a < goal := by rcases awayL with h|h <;> linarith
    have gt : goal < f b := by rcases awayR with h|h <;> linarith
    obtain ⟨t,ht,eq⟩ := intermediate_value_Icc ordered continuous
      (show goal ∈ Set.Icc (f a) (f b) from ⟨lt.le,gt.le⟩)
    have h₁ : a ≠ t := by intro h; rw [h,eq] at lt; exact lt_irrefl _ lt
    have h₂ : t ≠ b := by intro h; rw [← h,eq] at gt; exact lt_irrefl _ gt
    refine ⟨t, ⟨⟨lt_of_le_of_ne ht.1 h₁,lt_of_le_of_ne ht.2 h₂⟩,eq⟩,?_⟩
    exact fun y hy => motion.injOn (Set.Ioo_subset_Icc_self hy.1) ht (hy.2.trans eq.symm)

/-- Whole-turn enumeration for a closed solar longitude interval, in
    degrees. The same transform covers a fixed natal offset. -/
theorem solar_turns (l u offset angle : ℝ) (k : ℤ) :
    (⌈(l-offset-angle)/360⌉ ≤ k ∧ k ≤ ⌊(u-offset-angle)/360⌋) ↔
      l ≤ offset+angle+360*k ∧ offset+angle+360*k ≤ u := by
  rw [Int.ceil_le,Int.le_floor]
  constructor <;> rintro ⟨h,g⟩ <;> constructor <;> linarith

/-- Frozen-slope solar inversion. The secant to the exact root and the
    sampled tangent both obey the modern speed enclosure in degrees/day.
    A rounded update adds its own error in days. -/
theorem solar_contraction (t root goal lon slope secant next err : ℝ)
    (tangent : 0.94 ≤ slope ∧ slope ≤ 1.03)
    (chord : 0.94 ≤ secant ∧ secant ≤ 1.03)
    (eq : lon-goal = secant*(t-root))
    (roundoff : |next-(t-(lon-goal)/slope)| ≤ err) :
    |next-root| ≤ err + 0.096*|t-root| := by
  have pos : 0 < slope := by linarith
  have bound : |slope-secant|/slope ≤ 0.096 := by
    rw [div_le_iff₀ pos,abs_le]; constructor <;> linarith
  apply (abs_sub_le _ (t-(lon-goal)/slope) _).trans
  apply add_le_add roundoff
  rw [eq,show t-secant*(t-root)/slope-root = (slope-secant)/slope*(t-root) by
    field_simp; ring, abs_mul,abs_div,abs_of_pos pos]
  exact mul_le_mul_of_nonneg_right bound (abs_nonneg _)

end Celestine.OrbitKernel
