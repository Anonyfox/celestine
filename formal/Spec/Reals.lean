/-!
# The real numbers the spec builds on

Every spec theorem is proved for any `R` with `[Reals R]`: an ordered field with floor, square
root, the circular functions and their inverses, derivatives, and completeness in the form of the
mean value and intermediate value theorems. Each field below is a standard fact of real analysis
(true of ℝ); the spec proves only its own formulas on top of them, in plain Lean (`grind` does the
ring, field and linear-order reasoning).
-/

open Classical

-- Nat and Int casts into R, from the ring structure (core Lean keeps them local).
attribute [instance] Lean.Grind.Semiring.natCast Lean.Grind.Ring.intCast

namespace Reals

variable {R : Type} [Lean.Grind.Field R] [LE R]

/-- |x|. -/
noncomputable def abs (x : R) : R := if 0 ≤ x then x else -x

/-- n! in R. -/
def fact : Nat → R
  | 0 => 1
  | n + 1 => fact n * ((n + 1 : Nat) : R)

/-- Σ_{k<n} (−1)ᵏ x^(2k+1+e)/(2k+1+e)!: the sine's Taylor polynomial (e = 0) or, with e = −1
    written as the even terms, the cosine's (`taylor x n false`). -/
def taylor (x : R) : Nat → Bool → R
  | 0, _ => 0
  | k + 1, odd =>
    let m := if odd then 2 * k + 1 else 2 * k
    taylor x k odd + (if k % 2 = 0 then 1 else -1) * x ^ m / fact m

end Reals

/-- The laws of the real numbers the spec uses. -/
class Reals (R : Type) extends Lean.Grind.Field R, LE R, LT R, Std.IsLinearOrder R,
    Std.LawfulOrderLT R, Lean.Grind.OrderedRing R, Lean.Grind.IsCharP R 0 where
  floor : R → Int
  floor_le : ∀ x, (floor x : R) ≤ x
  lt_floor_add_one : ∀ x, x < (floor x : R) + 1
  sqrt : R → R
  sqrt_nonneg : ∀ x, 0 ≤ sqrt x
  sqrt_mul_self : ∀ x, 0 ≤ x → sqrt x * sqrt x = x
  pi : R
  pi_gt_three : 3 < pi
  pi_lt : pi < 315 / 100
  sin : R → R
  cos : R → R
  sin_zero : sin 0 = 0
  cos_zero : cos 0 = 1
  sin_pi_div_two : sin (pi / 2) = 1
  sin_neg : ∀ x, sin (-x) = -sin x
  cos_neg : ∀ x, cos (-x) = cos x
  sin_sq_add_cos_sq : ∀ x, sin x * sin x + cos x * cos x = 1
  sin_add : ∀ x y, sin (x + y) = sin x * cos y + cos x * sin y
  cos_add : ∀ x y, cos (x + y) = cos x * cos y - sin x * sin y
  /-- sin is positive on (0, π). -/
  sin_pos : ∀ x, 0 < x → x < pi → 0 < sin x
  /-- Taylor: `|sin x − Σ_{k<n} (−1)ᵏ x^(2k+1)/(2k+1)!| ≤ |x|^(2n+1)/(2n+1)!`; likewise cos. -/
  sin_taylor : ∀ n x, Reals.abs (sin x - Reals.taylor x n true) ≤ Reals.abs x ^ (2 * n + 1) / Reals.fact (2 * n + 1)
  cos_taylor : ∀ n x, Reals.abs (cos x - Reals.taylor x n false) ≤ Reals.abs x ^ (2 * n) / Reals.fact (2 * n)
  /-- The angle of the point (x, y) ≠ 0, in (−π, π]. -/
  arg : R → R → R
  arg_cos : ∀ x y, (x ≠ 0 ∨ y ≠ 0) → cos (arg x y) * sqrt (x * x + y * y) = x
  arg_sin : ∀ x y, (x ≠ 0 ∨ y ≠ 0) → sin (arg x y) * sqrt (x * x + y * y) = y
  arg_range : ∀ x y, -pi < arg x y ∧ arg x y ≤ pi
  arcsin : R → R
  sin_arcsin : ∀ x, -1 ≤ x → x ≤ 1 → sin (arcsin x) = x
  arcsin_range : ∀ x, -(pi / 2) ≤ arcsin x ∧ arcsin x ≤ pi / 2
  arctan : R → R
  arctan_tan : ∀ x, sin (arctan x) = x * cos (arctan x)
  arctan_range : ∀ x, -(pi / 2) < arctan x ∧ arctan x < pi / 2
  exp : R → R
  exp_zero : exp 0 = 1
  exp_pos : ∀ x, 0 < exp x
  exp_add : ∀ x y, exp (x + y) = exp x * exp y
  /-- `x ^ p` for `x > 0` and real `p`. -/
  rpow : R → R → R
  rpow_pos : ∀ x p, 0 < x → 0 < rpow x p
  rpow_one : ∀ x, 0 < x → rpow x 1 = x
  rpow_add : ∀ x p q, 0 < x → rpow x (p + q) = rpow x p * rpow x q
  /-- `f` has derivative `d` at `x`. -/
  HasDeriv : (R → R) → R → R → Prop
  deriv_id : ∀ x, HasDeriv (fun t => t) 1 x
  deriv_const : ∀ c x, HasDeriv (fun _ => c) 0 x
  deriv_add : ∀ {f g f' g' x}, HasDeriv f f' x → HasDeriv g g' x →
    HasDeriv (fun t => f t + g t) (f' + g') x
  deriv_mul : ∀ {f g f' g' x}, HasDeriv f f' x → HasDeriv g g' x →
    HasDeriv (fun t => f t * g t) (f' * g x + f x * g') x
  deriv_neg : ∀ {f f' x}, HasDeriv f f' x → HasDeriv (fun t => -f t) (-f') x
  deriv_inv : ∀ {f f' x}, HasDeriv f f' x → f x ≠ 0 →
    HasDeriv (fun t => (f t)⁻¹) (-f' / (f x * f x)) x
  deriv_comp : ∀ {f g f' g' x}, HasDeriv g g' (f x) → HasDeriv f f' x →
    HasDeriv (fun t => g (f t)) (g' * f') x
  deriv_sin : ∀ x, HasDeriv sin (cos x) x
  deriv_cos : ∀ x, HasDeriv cos (-sin x) x
  deriv_exp : ∀ x, HasDeriv exp (exp x) x
  deriv_rpow : ∀ p x, 0 < x → HasDeriv (fun t => rpow t p) (p * rpow x (p - 1)) x
  deriv_sqrt : ∀ x, 0 < x → HasDeriv sqrt (1 / (2 * sqrt x)) x
  deriv_arcsin : ∀ x, -1 < x → x < 1 → HasDeriv arcsin (1 / sqrt (1 - x * x)) x
  deriv_arctan : ∀ x, HasDeriv arctan (1 / (1 + x * x)) x
  deriv_unique : ∀ {f a b x}, HasDeriv f a x → HasDeriv f b x → a = b
  deriv_congr : ∀ {f g d x}, (∀ t, f t = g t) → HasDeriv f d x → HasDeriv g d x
  /-- Mean value theorem, for `f` differentiable on `[a, b]`. -/
  mvt : ∀ {f f' : R → R} {a b}, a < b → (∀ x, a ≤ x → x ≤ b → HasDeriv f (f' x) x) →
    ∃ c, a < c ∧ c < b ∧ f b - f a = f' c * (b - a)
  /-- Intermediate value theorem, for `f` differentiable on `[a, b]`. -/
  ivt : ∀ {f f' : R → R} {a b y}, a ≤ b → (∀ x, a ≤ x → x ≤ b → HasDeriv f (f' x) x) →
    f a ≤ y → y ≤ f b → ∃ x, a ≤ x ∧ x ≤ b ∧ f x = y

namespace Reals

variable {R : Type} [Reals R]

/-! ## Derived toolkit (proved from the laws) -/

theorem sq_nonneg' (x : R) : 0 ≤ x * x := by
  have := Lean.Grind.OrderedRing.sq_nonneg (a := x); grind

theorem mul_pos' {a b : R} (ha : 0 < a) (hb : 0 < b) : 0 < a * b := Lean.Grind.OrderedRing.mul_pos ha hb

theorem mul_nonneg' {a b : R} (ha : 0 ≤ a) (hb : 0 ≤ b) : 0 ≤ a * b :=
  Lean.Grind.OrderedRing.mul_nonneg ha hb

theorem abs_of_nonneg {x : R} (h : 0 ≤ x) : abs x = x := by simp [abs, h]
theorem abs_of_neg {x : R} (h : x < 0) : abs x = -x := by
  have : ¬ 0 ≤ x := by grind
  simp [abs, this]
theorem abs_nonneg (x : R) : 0 ≤ abs x := by unfold abs; split <;> grind
theorem le_abs (x : R) : x ≤ abs x ∧ -x ≤ abs x := by unfold abs; split <;> grind
theorem abs_le {x e : R} : abs x ≤ e ↔ -e ≤ x ∧ x ≤ e := by unfold abs; split <;> grind
theorem abs_neg (x : R) : abs (-x) = abs x := by unfold abs; (repeat' split) <;> grind
/-- The triangle inequality. -/
theorem abs_add_le (x y : R) : abs (x + y) ≤ abs x + abs y := by
  have := le_abs x; have := le_abs y; exact abs_le.2 ⟨by grind, by grind⟩
theorem mul_self_eq_zero {x : R} (h : x * x = 0) : x = 0 :=
  Classical.byContradiction fun c => by
    by_cases hx : 0 < x
    · have := mul_pos' hx hx; grind
    · have := Lean.Grind.OrderedRing.mul_pos_of_neg_of_neg (show x < 0 by grind) (show x < 0 by grind)
      grind

/-- Nonnegative numbers with equal squares are equal. -/
theorem eq_of_sq_eq {a b : R} (ha : 0 ≤ a) (hb : 0 ≤ b) (h : a * a = b * b) : a = b := by
  have hp : (a - b) * (a + b) = 0 := by grind
  by_cases hs : a + b = 0
  · grind
  · have : a - b = 0 := by
      have e : (a - b) = (a - b) * (a + b) / (a + b) := by grind
      rw [e, hp]; grind
    grind

theorem abs_mul_self (x : R) : abs x * abs x = x * x := by unfold abs; split <;> grind

theorem abs_mul (x y : R) : abs (x * y) = abs x * abs y :=
  eq_of_sq_eq (abs_nonneg _) (mul_nonneg' (abs_nonneg _) (abs_nonneg _)) (by
    have h1 := abs_mul_self (x * y); have h2 := abs_mul_self x; have h3 := abs_mul_self y
    grind)

theorem inv_pos' {a : R} (h : 0 < a) : 0 < a⁻¹ := by
  have e : a * a⁻¹ = 1 := by grind
  apply Classical.byContradiction; intro hn
  have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_left (show a⁻¹ ≤ 0 by grind) (Std.le_of_lt h)
  grind

/-- Dividing by a positive number keeps the order. -/
theorem div_le_div {a b c : R} (h : a ≤ b) (hc : 0 < c) : a / c ≤ b / c := by
  have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_right h (Std.le_of_lt (inv_pos' hc))
  grind

theorem div_lt_div {a b c : R} (h : a < b) (hc : 0 < c) : a / c < b / c := by
  have := Lean.Grind.OrderedRing.mul_lt_mul_of_pos_right h (inv_pos' hc)
  grind

/-- `x² ≤ e²` with `e ≥ 0` bounds `x` by `e`. -/
theorem abs_le_of_sq_le {x e : R} (he : 0 ≤ e) (h : x * x ≤ e * e) : -e ≤ x ∧ x ≤ e := by
  constructor <;> apply Classical.byContradiction <;> intro hn
  · have := mul_pos' (show 0 < -x - e by grind) (show 0 < -x - e by grind)
    have := mul_nonneg' he (show 0 ≤ -x - e by grind); grind
  · have := mul_pos' (show 0 < x - e by grind) (show 0 < x - e by grind)
    have := mul_nonneg' he (show 0 ≤ x - e by grind); grind

/-! ### sin, cos, tan -/

theorem sin_le_one (x : R) : -1 ≤ sin x ∧ sin x ≤ 1 := by
  apply abs_le_of_sq_le (by grind)
  have := sin_sq_add_cos_sq x; have := sq_nonneg' (cos x); grind

theorem cos_le_one (x : R) : -1 ≤ cos x ∧ cos x ≤ 1 := by
  apply abs_le_of_sq_le (by grind)
  have := sin_sq_add_cos_sq x; have := sq_nonneg' (sin x); grind

theorem cos_pi_div_two : cos (pi / 2 : R) = 0 := by
  have h := sin_sq_add_cos_sq (pi / 2 : R); rw [sin_pi_div_two] at h
  exact mul_self_eq_zero (by grind)

theorem sin_add_pi_div_two (x : R) : sin (x + pi / 2) = cos x := by
  rw [sin_add, sin_pi_div_two, cos_pi_div_two]; grind
theorem cos_add_pi_div_two (x : R) : cos (x + pi / 2) = -sin x := by
  rw [cos_add, sin_pi_div_two, cos_pi_div_two]; grind
theorem sin_pi : sin (pi : R) = 0 := by
  have := sin_add_pi_div_two (pi / 2 : R); rw [cos_pi_div_two] at this; grind
theorem cos_pi : cos (pi : R) = -1 := by
  have := cos_add_pi_div_two (pi / 2 : R); rw [sin_pi_div_two] at this; grind
theorem sin_add_pi (x : R) : sin (x + pi) = -sin x := by rw [sin_add, sin_pi, cos_pi]; grind
theorem cos_add_pi (x : R) : cos (x + pi) = -cos x := by rw [cos_add, sin_pi, cos_pi]; grind
theorem sin_sub (x y : R) : sin (x - y) = sin x * cos y - cos x * sin y := by
  have := sin_add x (-y); rw [sin_neg, cos_neg] at this; grind
theorem cos_sub (x y : R) : cos (x - y) = cos x * cos y + sin x * sin y := by
  have := cos_add x (-y); rw [sin_neg, cos_neg] at this; grind

/-- cos is positive on (−π/2, π/2). -/
theorem cos_pos {x : R} (h1 : -(pi / 2) < x) (h2 : x < pi / 2) : 0 < cos x := by
  have hp : pi / 2 + pi / 2 = (pi : R) := by grind
  have := sin_pos (x + pi / 2) (by grind) (by grind); rwa [sin_add_pi_div_two] at this

noncomputable def tan (x : R) : R := sin x / cos x

/-! ### Int casts, floor, fract -/

theorem natCast_nonneg (n : Nat) : 0 ≤ (n : R) := by
  induction n with
  | zero => grind
  | succ n ih => grind

theorem intCast_le {a b : Int} (h : a ≤ b) : (a : R) ≤ (b : R) := by
  obtain ⟨n, hn⟩ := Int.le.dest h
  have := natCast_nonneg (R := R) n
  have e := Lean.Grind.Ring.intCast_add (α := R) a n
  rw [hn, Lean.Grind.Ring.intCast_natCast] at e
  grind

theorem intCast_lt {a b : Int} (h : a < b) : (a : R) + 1 ≤ (b : R) := by
  have := intCast_le (R := R) (show a + 1 ≤ b by omega); grind

/-- The floor is the unique integer `k` with `k ≤ x < k + 1`. -/
theorem floor_eq {x : R} {k : Int} (h1 : (k : R) ≤ x) (h2 : x < (k : R) + 1) : floor x = k := by
  have a := floor_le x; have b := lt_floor_add_one x
  apply Classical.byContradiction; intro hne
  rcases Int.lt_or_gt_of_ne hne with h | h
  · have := intCast_lt (R := R) h; grind
  · have := intCast_lt (R := R) h; grind

noncomputable def fract (x : R) : R := x - (floor x : R)
theorem fract_nonneg (x : R) : 0 ≤ fract x := by have := floor_le x; unfold fract; grind
theorem fract_lt_one (x : R) : fract x < 1 := by have := lt_floor_add_one x; unfold fract; grind

/-! ### sqrt -/

theorem sqrt_pos {x : R} (h : 0 < x) : 0 < sqrt x := by
  have h1 := sqrt_nonneg x; have h2 := sqrt_mul_self x (by grind)
  exact Classical.byContradiction fun c => by
    have : sqrt x = 0 := by grind
    rw [this] at h2; grind

/-! ### Calculus consequences of the mean value theorem -/

theorem slope_ge {f f' : R → R} {m a b : R} (hd : ∀ x, a ≤ x → x ≤ b → HasDeriv f (f' x) x)
    (hm : ∀ x, a ≤ x → x ≤ b → m ≤ f' x) (ab : a ≤ b) : m * (b - a) ≤ f b - f a := by
  by_cases h : a < b
  · obtain ⟨c, h1, h2, hc⟩ := mvt h hd
    have := Lean.Grind.OrderedRing.mul_le_mul_of_nonneg_right (hm c (by grind) (by grind))
      (show 0 ≤ b - a by grind)
    grind
  · have : a = b := by grind
    subst this; grind

theorem slope_le {f f' : R → R} {m a b : R} (hd : ∀ x, a ≤ x → x ≤ b → HasDeriv f (f' x) x)
    (hm : ∀ x, a ≤ x → x ≤ b → f' x ≤ m) (ab : a ≤ b) : f b - f a ≤ m * (b - a) := by
  have := slope_ge (f := fun t => -f t) (f' := fun t => -f' t) (m := -m)
    (fun x h1 h2 => deriv_neg (hd x h1 h2)) (fun x h1 h2 => by have := hm x h1 h2; grind) ab
  grind

/-- A positive derivative on [a, b] makes f strictly increasing there. -/
theorem strict_mono {f f' : R → R} {a b : R} (hd : ∀ x, a ≤ x → x ≤ b → HasDeriv f (f' x) x)
    (hp : ∀ x, a ≤ x → x ≤ b → 0 < f' x) {x y : R} (hx : a ≤ x) (xy : x < y) (hy : y ≤ b) :
    f x < f y := by
  obtain ⟨c, h1, h2, hc⟩ := mvt (f := f) (f' := f') xy (fun t h1 h2 => hd t (by grind) (by grind))
  have := mul_pos' (hp c (by grind) (by grind)) (show 0 < y - x by grind); grind

/-! ## 3-vectors -/

structure V3 (R : Type) where
  x : R
  y : R
  z : R

namespace V3
def dot (a b : V3 R) : R := a.x * b.x + a.y * b.y + a.z * b.z
def cross (a b : V3 R) : V3 R := ⟨a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x⟩
def smul (s : R) (a : V3 R) : V3 R := ⟨s * a.x, s * a.y, s * a.z⟩
def add (a b : V3 R) : V3 R := ⟨a.x + b.x, a.y + b.y, a.z + b.z⟩
def sub (a b : V3 R) : V3 R := ⟨a.x - b.x, a.y - b.y, a.z - b.z⟩

theorem dot_cross_self (a b : V3 R) : dot b (cross a b) = 0 := by simp only [dot, cross]; grind
theorem dot_cross_self' (a b : V3 R) : dot a (cross a b) = 0 := by simp only [dot, cross]; grind
end V3

end Reals
