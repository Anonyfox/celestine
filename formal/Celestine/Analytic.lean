import Celestine.OrbitKernel
import Mathlib.Analysis.SpecialFunctions.Trigonometric.ArctanDeriv
import Mathlib.Analysis.SpecialFunctions.Trigonometric.InverseDeriv
import Mathlib.Analysis.SpecialFunctions.Complex.Arg

/-! Local differential calculus for TT days. A curve contains the unrounded
    real coordinate law and its tangent, with explicit domain obligations.
    The independent variable is reception time even inside a delayed orbit. -/
noncomputable section
namespace Celestine.Analytic

/-- Entire laws use only constants, time, arithmetic, and trigonometry.
    Taking any number of derivatives stays in the same language. -/
inductive Law where
  | k (v : ℝ)
  | day
  | plus (x y : Law)
  | times (x y : Law)
  | sine (x : Law)
  | cosine (x : Law)

namespace Law
instance : Add Law := ⟨plus⟩
instance : Mul Law := ⟨times⟩
instance : Neg Law := ⟨fun x => k (-1)*x⟩
instance : Sub Law := ⟨fun x y => x + -y⟩

def eval : Law → ℝ → ℝ
  | k v => fun _ => v
  | day => id
  | plus x y => fun t => x.eval t + y.eval t
  | times x y => fun t => x.eval t * y.eval t
  | sine x => fun t => Real.sin (x.eval t)
  | cosine x => fun t => Real.cos (x.eval t)

def D : Law → Law
  | k _ => k 0
  | day => k 1
  | plus x y => plus x.D y.D
  | times x y => plus (times x.D y) (times x y.D)
  | sine x => times (cosine x) x.D
  | cosine x => times (times (k (-1)) (sine x)) x.D

theorem correct (x : Law) (t : ℝ) : HasDerivAt x.eval (x.D.eval t) t := by
  induction x with
  | k v => exact hasDerivAt_const t v
  | day => exact hasDerivAt_id t
  | plus x y hx hy => exact hx.add hy
  | times x y hx hy => exact hx.mul hy
  | sine x hx => exact hx.sin
  | cosine x hx => simpa [eval,D] using hx.cos

def poly (t : Law) (a : List ℝ) := a.foldr (fun c z => k c + t*z) (k 0)
def sum {α} (rows : List α) (term : α → Law) :=
  rows.foldl (fun s r => s + term r) (k 0)
end Law

/-- An orbit is differentiated on one smooth chart at a time. The
    'regular' predicate is constructed from primitive domain checks. -/
structure Curve (t : ℝ) where
  path : ℝ → ℝ
  rate : ℝ
  regular : Prop
  valid : regular → HasDerivAt path rate t

namespace Curve
variable {t : ℝ}

def val (x : Curve t) := x.path t
def const (a : ℝ) : Curve t :=
  ⟨fun _ => a, 0, True, fun _ => hasDerivAt_const t a⟩
def time (t : ℝ) : Curve t := ⟨id,1,True,fun _ => hasDerivAt_id t⟩
def add (x y : Curve t) : Curve t :=
  ⟨fun s => x.path s + y.path s, x.rate+y.rate, x.regular ∧ y.regular,
   fun h => (x.valid h.1).add (y.valid h.2)⟩
def sub (x y : Curve t) : Curve t :=
  ⟨fun s => x.path s - y.path s, x.rate-y.rate, x.regular ∧ y.regular,
   fun h => (x.valid h.1).sub (y.valid h.2)⟩
def mul (x y : Curve t) : Curve t :=
  ⟨fun s => x.path s * y.path s, x.rate*y.val+x.val*y.rate, x.regular ∧ y.regular,
   fun h => (x.valid h.1).mul (y.valid h.2)⟩
def div (x y : Curve t) : Curve t :=
  ⟨fun s => x.path s / y.path s, (x.rate*y.val-x.val*y.rate)/y.val^2,
   x.regular ∧ y.regular ∧ y.val ≠ 0, fun h => (x.valid h.1).div (y.valid h.2.1) h.2.2⟩
def neg (x : Curve t) : Curve t :=
  ⟨fun s => -x.path s, -x.rate, x.regular, fun h => (x.valid h).neg⟩
instance : Add (Curve t) := ⟨add⟩
instance : Sub (Curve t) := ⟨sub⟩
instance : Mul (Curve t) := ⟨mul⟩
instance : Div (Curve t) := ⟨div⟩
instance : Neg (Curve t) := ⟨neg⟩

def sin (x : Curve t) : Curve t :=
  ⟨fun s => Real.sin (x.path s), Real.cos x.val*x.rate, x.regular, fun h => (x.valid h).sin⟩
def cos (x : Curve t) : Curve t :=
  ⟨fun s => Real.cos (x.path s), -Real.sin x.val*x.rate, x.regular, fun h => (x.valid h).cos⟩
def sqrt (x : Curve t) : Curve t :=
  ⟨fun s => Real.sqrt (x.path s), x.rate/(2*Real.sqrt x.val), x.regular ∧ 0 < x.val,
   fun h => (x.valid h.1).sqrt h.2.ne'⟩
def asin (x : Curve t) : Curve t :=
  ⟨fun s => Real.arcsin (x.path s), 1/Real.sqrt (1-x.val^2)*x.rate,
   x.regular ∧ -1 < x.val ∧ x.val < 1, fun h =>
   (Real.hasDerivAt_arcsin h.2.1.ne' h.2.2.ne).comp t (x.valid h.1)⟩

/-- Substitute reception or emission time. This also handles acceleration
    and jerk at emission by substituting into the differentiated law. -/
def sample (a : Law) (x : Curve t) : Curve t :=
  ⟨fun s => a.eval (x.path s), a.D.eval x.val*x.rate, x.regular,
   fun h => (a.correct x.val).comp t (x.valid h)⟩

/-- Local unwrapped angle. At the epoch the origin of the chart is atan2.
    The dot product is strictly positive in a neighbourhood of a nonzero
    projected ray. The signed change uses cross/dot, including at a cut. -/
def lifted (a b x y : ℝ) :=
  Complex.arg ⟨a,b⟩ + Real.arctan ((a*y-b*x)/(a*x+b*y))

theorem lifted_center (a b : ℝ) : lifted a b a b = Complex.arg ⟨a,b⟩ := by
  simp [lifted,mul_comm]

theorem lifted_rate {x y : ℝ → ℝ} {u v : ℝ} (hx : HasDerivAt x u t)
    (hy : HasDerivAt y v t) (nz : x t*x t+y t*y t ≠ 0) :
    HasDerivAt (fun s => lifted (x t) (y t) (x s) (y s))
      ((x t*v-y t*u)/(x t*x t+y t*y t)) t := by
  have ha := (hy.const_mul (x t)).sub (hx.const_mul (y t))
  have hb := (hx.const_mul (x t)).add (hy.const_mul (y t))
  have h := ((ha.div hb nz).arctan).const_add (Complex.arg ⟨x t,y t⟩)
  convert h using 1
  simp only [Pi.div_apply,Pi.sub_apply,Pi.add_apply]
  rw [show x t*y t-y t*x t=0 by ring]
  simp
  field_simp

def angle (y x : Curve t) : Curve t :=
  ⟨fun s => lifted x.val y.val (x.path s) (y.path s),
   (x.val*y.rate-y.val*x.rate)/(x.val*x.val+y.val*y.val),
   x.regular ∧ y.regular ∧ x.val*x.val+y.val*y.val ≠ 0,
   fun h => lifted_rate (x.valid h.1) (y.valid h.2.1) h.2.2⟩

theorem angle_value (y x : Curve t) :
    (angle y x).val = Complex.arg ⟨x.val,y.val⟩ := lifted_center ..

/-- Circular longitude in degrees. The stored speed is the derivative
    of a lift even when the displayed angle moves through zero. -/
def wrap (x : ℝ) := x - 360*(⌊x/360⌋ : ℝ)

theorem wrap_range (x : ℝ) : 0 ≤ wrap x ∧ wrap x < 360 := by
  unfold wrap
  constructor <;> linarith [Int.floor_le (x/360),Int.lt_floor_add_one (x/360)]

def liftAt (x : Curve t) (s : ℝ) := x.path s - 360*(⌊x.val/360⌋ : ℝ)

theorem display (x : Curve t) (h : x.regular) :
    liftAt x t = wrap x.val ∧ HasDerivAt (liftAt x) x.rate t :=
  ⟨rfl,(x.valid h).sub_const _⟩

end Curve
end Celestine.Analytic

noncomputable section
namespace Celestine.Analytic.Curve

/-- The lift follows the same ray throughout its open chart. In
    particular the local derivative does not depend on atan2's cut. -/
theorem lifted_ray (a b x y : ℝ) (dot : 0 < a*x+b*y) :
    ∃ r : ℝ, 0 < r ∧ r*Real.cos (lifted a b x y) = x ∧
                      r*Real.sin (lifted a b x y) = y := by
  let z : ℂ := ⟨a,b⟩
  have ha : 0 < a^2+b^2 := by
    rcases (sq_nonneg a).eq_or_lt with h|h
    · have h' : a = 0 := by nlinarith
      have hb : b ≠ 0 := by intro e; simp [h',e] at dot
      nlinarith [sq_pos_of_ne_zero hb]
    · nlinarith [sq_nonneg b]
  have hn : z ≠ 0 := by
    intro e
    have e₁ : a = 0 := congrArg Complex.re e
    have e₂ : b = 0 := congrArg Complex.im e
    simp [e₁,e₂] at dot
  let u := (a*y-b*x)/(a*x+b*y)
  have hz : 0 < ‖z‖ := norm_pos_iff.mpr hn
  have hu : 0 < Real.sqrt (1+u^2) := by positivity
  refine ⟨‖z‖*Real.sqrt (1+u^2)*(a*x+b*y)/(a^2+b^2), by positivity, ?_, ?_⟩
  · change _ * Real.cos (z.arg + Real.arctan u) = _
    rw [Real.cos_add,Complex.cos_arg hn,Complex.sin_arg,Real.sin_arctan,Real.cos_arctan]
    change _ * (a / ‖z‖ * _ - b / ‖z‖ * _) = _
    field_simp
    unfold u
    field_simp
    ring
  · change _ * Real.sin (z.arg + Real.arctan u) = _
    rw [Real.sin_add,Complex.cos_arg hn,Complex.sin_arg,Real.sin_arctan,Real.cos_arctan]
    change _ * (b / ‖z‖ * _ + a / ‖z‖ * _) = _
    field_simp
    unfold u
    field_simp
    ring

variable {t : ℝ}

/-- Select a local expression. The branch at a tie is deliberate. When
    two expressions meet with different slopes, only the derivative of
    the selected extension is claimed. -/
def choose (condition : Prop) [Decidable condition] (yes no : Curve t) :=
  if condition then yes else no

theorem local_branch (x : Curve t) (f : ℝ → ℝ)
    (same : ∀ᶠ s in nhds t, x.path s = f s) (h : x.regular) :
    HasDerivAt f x.rate t :=
  (x.valid h).congr_of_eventuallyEq (Filter.EventuallyEq.symm same)

/-- An exact unit change cannot introduce a rate sample. -/
def scale (a : ℝ) (x : Curve t) : Curve t :=
  ⟨fun s => a*x.path s, a*x.rate, x.regular, fun h => (x.valid h).const_mul a⟩

/-- A fully unrolled, differentiable Newton step for Kepler's equation.
    The stop count is fixed on each open branch of the iteration. -/
def keplerStep (m e x : Curve t) :=
  x + (m+e*x.sin-x)/(const 1-e*x.cos)

theorem kepler_denom (e x : ℝ) (he : |e| < 1) : 0 < 1-e*Real.cos x := by
  have h : |e*Real.cos x| ≤ |e| := by
    rw [abs_mul]
    simpa using mul_le_mul_of_nonneg_left (Real.abs_cos_le_one x) (abs_nonneg e)
  linarith [le_abs_self (e*Real.cos x)]

/-- Implicit tangent of the converged solution. The changing eccentricity
    contributes even when the semimajor axis is constant. -/
theorem kepler_rate (m e x : Curve t) (hm : m.regular) (he : e.regular)
    (hx : x.regular) (elliptic : |e.val| < 1)
    (eq : ∀ᶠ s in nhds t, x.path s-e.path s*Real.sin (x.path s) = m.path s) :
    x.rate = (m.rate+e.rate*Real.sin x.val)/(1-e.val*Real.cos x.val) := by
  have h := local_branch (x-e*x.sin) m.path eq ⟨hx,he,hx⟩
  have u := h.unique (m.valid hm)
  change x.rate-(e.rate*Real.sin x.val+e.val*(Real.cos x.val*x.rate)) = m.rate at u
  rw [eq_div_iff (kepler_denom e.val x.val elliptic).ne']
  linarith

theorem kepler_error (m e x root : ℝ) (elliptic : |e| < 1)
    (eq : root-e*Real.sin root=m) :
    |x-root| ≤ |x-e*Real.sin x-m|/(1-|e|) := by
  have a := abs_add_le (x-e*Real.sin x-m) (e*(Real.sin x-Real.sin root))
  rw [show (x-e*Real.sin x-m)+e*(Real.sin x-Real.sin root) = x-root by linarith,abs_mul] at a
  rw [le_div_iff₀ (by linarith : 0 < 1-|e|)]
  nlinarith [mul_le_mul_of_nonneg_left (HarmonicSeries.sin_shift x root) (abs_nonneg e)]

end Celestine.Analytic.Curve
