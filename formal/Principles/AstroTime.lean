import Principles.Sky

/-! Independent variable t is TT JD minus 2451545. A Law packages
    an expression and its proven derivative per TT day. All angles
    are continuous in radians until the display boundary. -/
noncomputable section
namespace Principles

structure Law where
  atDay : ℝ → ℝ
  slope : ℝ → ℝ
  proof : ∀ t, HasDerivAt atDay (slope t) t
  smooth : Continuous slope

namespace Law
theorem continuous (x : Law) : Continuous x.atDay :=
  continuous_iff_continuousAt.mpr fun t => (x.proof t).continuousAt

def fixed (x : ℝ) : Law := ⟨fun _ => x,fun _ => 0,fun t => hasDerivAt_const t x,continuous_const⟩
def day : Law := ⟨fun t => t,fun _ => 1,hasDerivAt_id',continuous_const⟩
def scale (k : ℝ) (x : Law) : Law :=
  ⟨fun t => k*x.atDay t,fun t => k*x.slope t,fun t => (x.proof t).const_mul k,
   continuous_const.mul x.smooth⟩
instance : Add Law := ⟨fun x y =>
  ⟨fun t => x.atDay t+y.atDay t,fun t => x.slope t+y.slope t,fun t => (x.proof t).add (y.proof t),
    x.smooth.add y.smooth⟩⟩
instance : Sub Law := ⟨fun x y =>
  ⟨fun t => x.atDay t-y.atDay t,fun t => x.slope t-y.slope t,fun t => (x.proof t).sub (y.proof t),
    x.smooth.sub y.smooth⟩⟩
instance : Mul Law := ⟨fun x y =>
  ⟨fun t => x.atDay t*y.atDay t,fun t => x.slope t*y.atDay t+x.atDay t*y.slope t,
    fun t => (x.proof t).mul (y.proof t),
    (x.smooth.mul y.continuous).add (x.continuous.mul y.smooth)⟩⟩
def sine (x : Law) : Law :=
  ⟨fun t => Real.sin (x.atDay t),fun t => Real.cos (x.atDay t)*x.slope t,fun t => (x.proof t).sin,
    (Real.continuous_cos.comp x.continuous).mul x.smooth⟩
def cosine (x : Law) : Law :=
  ⟨fun t => Real.cos (x.atDay t),fun t => -Real.sin (x.atDay t)*x.slope t,fun t => (x.proof t).cos,
    (Real.continuous_sin.comp x.continuous).neg.mul x.smooth⟩
def centuries := scale (1/36525) day
def secular (a b c d e f : ℝ) :=
  let T := centuries
  fixed a+T*(fixed b+T*(fixed c+T*(fixed d+T*(fixed e+scale f T))))
def degrees := scale (Real.pi/180)
def seconds := scale (Real.pi/648000)
def linear (a b : ℝ) := fixed a+scale b centuries

/-- USNO Circular 179, equation 2.6. Seven-term approximation at
    the geocentre. The result is a TDB offset in days, not seconds. -/
def term (a b : ℝ) := sine (linear b a)
def correction :=
  scale 1657 (term 628.3076 6.2401) +
  scale 22 (term 575.3385 4.2970) +
  scale 14 (term 1256.6152 6.1969) +
  scale 5 (term 606.9777 4.0212) +
  scale 5 (term 52.9691 0.4444) +
  scale 2 (term 21.3299 5.5431) +
  scale 10 (centuries*term 628.3076 4.2490)

def tdb := day + scale (1/86400000000) correction

theorem term_limits (a b t : ℝ) (freq : 0 ≤ a) :
    |(term a b).atDay t| ≤ 1 ∧ |(term a b).slope t| ≤ a/36525 := by
  refine ⟨Real.abs_sin_le_one _,?_⟩
  change |Real.cos _ * (0+a*(1/36525*1))| ≤ _
  rw [abs_mul,abs_of_nonneg (by positivity : 0 ≤ 0+a*(1/36525*1))]
  exact (mul_le_of_le_one_left (by positivity) (Real.abs_cos_le_one _)).trans (by ring_nf; exact le_rfl)

theorem term_bound (a b t k : ℝ) (freq : 0 ≤ a) (pos : 0 ≤ k) :
    |(scale k (term a b)).atDay t| ≤ k ∧ |(scale k (term a b)).slope t| ≤ k*a/36525 := by
  obtain ⟨p,v⟩ := term_limits a b t freq
  change |k*_| ≤ k ∧ |k*_| ≤ _
  rw [abs_mul,abs_mul,abs_of_nonneg pos]
  exact ⟨mul_le_of_le_one_right pos p,(mul_le_mul_of_nonneg_left v pos).trans (by rw [mul_div_assoc])⟩

private theorem combine {x y : Law} {a b c d t : ℝ}
    (l : |x.atDay t| ≤ a ∧ |x.slope t| ≤ b) (r : |y.atDay t| ≤ c ∧ |y.slope t| ≤ d) :
    |(x+y).atDay t| ≤ a+c ∧ |(x+y).slope t| ≤ b+d :=
  ⟨(abs_add_le ..).trans (add_le_add l.1 r.1),(abs_add_le ..).trans (add_le_add l.2 r.2)⟩

/-- Size of this model and its time-scale factor. This is not a
    truncation error estimate against a relativistic time ephemeris. -/
theorem bounds (t : ℝ) (domain : |centuries.atDay t| ≤ 5) :
    |(tdb.atDay t-t)*86400| ≤ 0.001755 ∧ |tdb.slope t-1| < 4/10^10 := by
  let z := term 628.3076 4.2490
  have zz : |z.atDay t| ≤ 1 ∧ |z.slope t| ≤ 628.3076/36525 :=
    term_limits _ _ _ (by norm_num)
  have last : |(scale 10 (centuries*z)).atDay t| ≤ 50 ∧
      |(scale 10 (centuries*z)).slope t| ≤ 10*(1+5*628.3076)/36525 := by
    change |10*(centuries.atDay t*z.atDay t)| ≤ _ ∧
      |10*(1/36525*1*z.atDay t+centuries.atDay t*z.slope t)| ≤ _
    have a := mul_le_mul domain zz.1 (abs_nonneg _) (by norm_num)
    have b := mul_le_mul domain zz.2 (abs_nonneg _) (by norm_num)
    have c := mul_le_mul_of_nonneg_left zz.1 (by norm_num : (0:ℝ) ≤ 1/36525*1)
    rw [abs_mul,abs_mul,abs_mul,abs_of_pos (by norm_num : (0:ℝ)<10)]
    have d := abs_add_le (1/36525*1*z.atDay t) (centuries.atDay t*z.slope t)
    rw [abs_mul,abs_of_pos (by norm_num : (0:ℝ)<1/36525*1),abs_mul] at d
    constructor <;> linarith
  have h := combine (combine (combine (combine (combine (combine
    (term_bound 628.3076 6.2401 t 1657 (by norm_num) (by norm_num))
    (term_bound 575.3385 4.2970 t 22 (by norm_num) (by norm_num)))
    (term_bound 1256.6152 6.1969 t 14 (by norm_num) (by norm_num)))
    (term_bound 606.9777 4.0212 t 5 (by norm_num) (by norm_num)))
    (term_bound 52.9691 0.4444 t 5 (by norm_num) (by norm_num)))
    (term_bound 21.3299 5.5431 t 2 (by norm_num) (by norm_num))) last
  have cap : |correction.atDay t| ≤ 1755 := h.1.trans (by norm_num)
  have vel : |correction.slope t| ≤ 32 := h.2.trans (by norm_num)
  change |(t+1/86400000000*correction.atDay t-t)*86400| ≤ _ ∧
    |1+1/86400000000*correction.slope t-1| < _
  rw [add_sub_cancel_left,add_sub_cancel_left,abs_mul,abs_mul,abs_mul]
  norm_num
  constructor <;> linarith

theorem forward (t : ℝ) (domain : |centuries.atDay t| ≤ 5) : 0 < tdb.slope t := by
  linarith [(abs_lt.mp (bounds t domain).2).1]
end Law
end Principles
