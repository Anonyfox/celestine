import Celestine.SmoothJoin

/-! Exact change of variable for a Chebyshev expansion near a common
    endpoint. Evaluate the difference of the two power series, preserving
    cancellation before taking absolute values. All coefficients are integers. -/
namespace Celestine.Overlap
open Analytic Analytic.Law Packed

abbrev Poly := List ℤ

def add : Poly → Poly → Poly
  | [],p => p
  | p,[] => p
  | a::p,b::q => (a+b)::add p q

def scale (c : ℤ) (p : Poly) := p.map (c*·)
def sub (p q : Poly) := add p (scale (-1) q)

def step (c f x : ℤ) (p q : Poly) :=
  add [c] (sub (scale f (add (scale x p) (0::p))) q)

def recur (x : ℤ) (cs : Poly) := cs.foldr
  (fun c z => (step c 2 x z.1 z.2,z.1)) (([] : Poly),([] : Poly))

def expand (x : ℤ) : Poly → Poly
  | [] => []
  | c::cs => step c 1 x (recur x cs).1 (recur x cs).2

noncomputable def eval (t : ℝ) : Poly → ℝ
  | [] => 0
  | c::cs => c+t*eval t cs

theorem plus (t : ℝ) (p q : Poly) : eval t (add p q) = eval t p+eval t q := by
  induction p generalizing q with
  | nil => simp [add,eval]
  | cons a p ih =>
    cases q with
    | nil => simp [add,eval]
    | cons b q =>
      simp only [add,eval,ih,Int.cast_add]
      ring

theorem times (t : ℝ) (p : Poly) (k : ℤ) : eval t (scale k p) = k*eval t p := by
  induction p with
  | nil => simp [scale,eval]
  | cons a p ih =>
    change eval t ((k*a)::scale k p) = _
    rw [eval,ih,eval,Int.cast_mul]
    ring

theorem step_correct (t : ℝ) (c f x : ℤ) (p q : Poly) :
    eval t (step c f x p q) = c+f*(x+t)*eval t p-eval t q := by
  simp only [step,sub,plus,times,eval,Int.cast_zero,Int.cast_neg,Int.cast_one]
  ring

theorem recentered (x : ℤ) (t : ℝ) (cs : Poly) :
    eval t (expand x cs) = (polynomial cs).eval (x+t) := by
  have aux (l : Poly) : eval t (recur x l).1 = (Analytic.pair l).1.eval (x+t) ∧
      eval t (recur x l).2 = (Analytic.pair l).2.eval (x+t) := by
    induction l with
    | nil => simp [eval,recur,Analytic.pair,Law.eval]
    | cons a l ih =>
      refine ⟨?_,ih.1⟩
      change eval t (step a 2 x (recur x l).1 (recur x l).2) =
        (a:ℝ)+2*(x+t)*(Analytic.pair l).1.eval (x+t)+ -1*(Analytic.pair l).2.eval (x+t)
      rw [step_correct,ih.1,ih.2]
      push_cast
      ring
  cases cs with
  | nil => rfl
  | cons a cs =>
    change eval t (step a 1 x (recur x cs).1 (recur x cs).2) =
      (a:ℝ)+(x+t)*(Analytic.pair cs).1.eval (x+t)+ -1*(Analytic.pair cs).2.eval (x+t)
    rw [step_correct,(aux cs).1,(aux cs).2]
    push_cast
    ring

def majorant (r : ℚ) : Poly → ℚ
  | [] => 0
  | a::cs => |(a:ℚ)| + r*majorant r cs

theorem majorizes {r : ℚ} {t : ℝ} (h : |t| ≤ r) (cs : Poly) :
    |eval t cs| ≤ (majorant r cs:ℝ) := by
  induction cs with
  | nil => simp [eval,majorant]
  | cons a l ih =>
    rw [eval,majorant]
    push_cast
    apply (abs_add_le ..).trans
    rw [abs_mul]
    exact add_le_add le_rfl (mul_le_mul h ih (abs_nonneg _) ((abs_nonneg _).trans h))

def bound (r : ℚ) (p q : Poly) :=
  majorant r (sub (expand (-1) q) (expand 1 p))

theorem bound_sound {r : ℚ} {t : ℝ} (h : |t| ≤ r) (p q : Poly) :
    |(polynomial q).eval (-1+t)-(polynomial p).eval (1+t)| ≤ (bound r p q:ℝ) := by
  have b := majorizes h (sub (expand (-1) q) (expand 1 p))
  simpa only [sub,plus,times,recentered,Int.cast_neg,Int.cast_one,neg_one_mul,
    sub_eq_add_neg,bound] using b

/-- R is the overlap half-width in TT days. 365250 × 0.201 = 73415.25
    days is the half-width of the fitted catalogue. -/
def radius (n : Nat) (R : ℚ) : ℚ := n*R/(7341525/100)

def verify (ps : Array Patch) (R limit : ℚ) : Bool :=
  let r := radius ps.size R
  decide (0 < R ∧ 0 < r ∧ r < 1) &&
    (ps.toList.zip (ps.toList.drop 1)).all fun (p,q) =>
      p.axes.size == 3 && q.axes.size == 3 &&
      (p.axes.zip q.axes).toList.all fun (a,b) => decide (bound r a b ≤ limit)

theorem displacement {ps : Array Patch} {R limit : ℚ} (h : verify ps R limit)
    {p q : Patch} (adjacent : (p,q) ∈ ps.toList.zip (ps.toList.drop 1))
    {a b : Poly} (axis : (a,b) ∈ p.axes.zip q.axes)
    {t u : ℝ} (time : |t| ≤ radius ps.size R) (hu : u ∈ Set.Icc (0:ℝ) 1) :
    let l := (polynomial a).eval (1+t)
    let r := (polynomial b).eval (-1+t)
    let v := l+SmoothJoin.weight u*(r-l)
    |v-l| ≤ limit ∧ |v-r| ≤ limit := by
  simp only [verify,Bool.and_eq_true,List.all_eq_true] at h
  have hh := (h.2 _ adjacent).2
  simp only [Array.mem_toList_iff] at hh
  have small : bound (radius ps.size R) a b ≤ limit := of_decide_eq_true (hh (a,b) axis)
  exact SmoothJoin.disturbance hu ((bound_sound time a b).trans (by exact_mod_cast small))

end Celestine.Overlap
