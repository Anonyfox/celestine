import Celestine.OrbitLaws

/-! Independent polynomial fits do not automatically form a differentiable
    trajectory. Test equality before assuming an endpoint derivative. -/
noncomputable section
namespace Celestine.Analytic
open Set Filter Topology

def stitch (a : ℝ) (p q : ℝ → ℝ) (x : ℝ) := if x ≤ a then p x else q x

theorem jump {a : ℝ} {p q : ℝ → ℝ} (hq : ContinuousAt q a) (gap : p a ≠ q a) :
    ¬ DifferentiableAt ℝ (stitch a p q) a := by
  intro hd
  have hr : Tendsto (stitch a p q) (𝓝[>] a) (𝓝 (q a)) := by
    refine (hq.continuousWithinAt (s := Ioi a)).tendsto.congr' ?_
    filter_upwards [self_mem_nhdsWithin] with x hx
    exact (if_neg (not_le.mpr hx)).symm
  have eq := tendsto_nhds_unique
    (hd.continuousAt.continuousWithinAt (s := Ioi a)).tendsto hr
  exact gap (by simpa [stitch] using eq)

theorem joined {a v : ℝ} {p q : ℝ → ℝ} (hp : HasDerivAt p v a)
    (hq : HasDerivAt q v a) (same : p a = q a) :
    HasDerivAt (stitch a p q) v a := by
  have left : HasDerivWithinAt (stitch a p q) v (Iic a) a :=
    hp.hasDerivWithinAt.congr (fun _ hx => if_pos hx) (if_pos le_rfl)
  have right : HasDerivWithinAt (stitch a p q) v (Ici a) a := by
    refine hq.hasDerivWithinAt.congr ?_ (by simp [stitch,same])
    intro x hx
    rcases (show a ≤ x from hx).eq_or_lt with rfl | h
    · simp [stitch,same]
    · exact if_neg (not_le.mpr h)
  simpa using left.union right

/-- Cubic with left value/rate (a,u) and right value/rate (b,v)
    in the unit coordinate. For a patch of width h days multiply both
    physical rates by h. Apply to endpoint residuals, not absolute angles. -/
def hermite (a u b v x : ℝ) :=
  a+x*(u+x*(3*(b-a)-2*u-v+x*(u+v-2*(b-a))))

theorem hermite_endpoints (a u b v : ℝ) :
    hermite a u b v 0 = a ∧ hermite a u b v 1 = b ∧
    HasDerivAt (hermite a u b v) u 0 ∧ HasDerivAt (hermite a u b v) v 1 := by
  have rate (x : ℝ) : HasDerivAt (hermite a u b v)
      (u+2*x*(3*(b-a)-2*u-v)+3*x^2*(u+v-2*(b-a))) x := by
    unfold hermite
    let h := hasDerivAt_id' x
    convert (h.mul ((h.mul ((h.mul_const (u+v-2*(b-a))).const_add
      (3*(b-a)-2*u-v))).const_add u)).const_add a using 1
    simp only [Pi.mul_apply]
    ring
  refine ⟨by simp [hermite],by unfold hermite; ring,by simpa using rate 0,?_⟩
  convert rate 1 using 1
  ring

/-- Bound on position disturbance for a repair with no extrapolation.
    The sum of absolute tangent weights is x(1−x) ≤ 1/4. -/
theorem repair_bound {x A V a b u v : ℝ} (hx : x ∈ Icc (0:ℝ) 1)
    (ha : |a| ≤ A) (hb : |b| ≤ A) (hu : |u| ≤ V) (hv : |v| ≤ V) :
    |hermite a u b v x| ≤ A+V/4 := by
  obtain ⟨h0,h1⟩ := hx
  have h : 0 ≤ 1-x := by linarith
  have eq : hermite a u b v x =
      (1-x)^2*(1+2*x)*a+x^2*(3-2*x)*b+x*(1-x)^2*u-x^2*(1-x)*v := by
    unfold hermite
    ring
  rw [eq]
  have h3 : 0 ≤ 3-2*x := by linarith
  have m := mul_le_mul_of_nonneg_left ha (show 0 ≤ (1-x)^2*(1+2*x) by positivity)
  have n := mul_le_mul_of_nonneg_left hb (show 0 ≤ x^2*(3-2*x) by positivity)
  have i := mul_le_mul_of_nonneg_left hu (show 0 ≤ x*(1-x)^2 by positivity)
  have j := mul_le_mul_of_nonneg_left hv (show 0 ≤ x^2*(1-x) by positivity)
  have aux {w y z : ℝ} (hw : 0 ≤ w) (hy : w*|y| ≤ w*z) :
      -(w*z) ≤ w*y ∧ w*y ≤ w*z := by
    rw [← abs_le,abs_mul,abs_of_nonneg hw]
    exact hy
  have d := mul_nonneg (sq_nonneg (x-1/2)) ((abs_nonneg u).trans hu)
  rw [abs_le]
  constructor <;> linarith [aux (by positivity) m,aux (by positivity) n,
    aux (by positivity) i,aux (by positivity) j]

/-- Integer Clenshaw check, so a packed-coefficient witness needs no
    transcendental or floating-point evaluation. -/
def recurrence (x : ℤ) (cs : List ℤ) :=
  cs.foldr (fun c z => (c+2*x*z.1-z.2,z.1)) (0,0)

theorem cheb_integer (x : Law) (s : ℝ) (i : ℤ) (hx : x.eval s = i)
    (a : ℤ) (cs : List ℤ) :
    (cheb x ((a::cs).map Int.cast)).eval s =
      ((a+i*(recurrence i cs).1-(recurrence i cs).2 : ℤ) : ℝ) := by
  let pair := fun l : List ℤ => (l.map (Int.cast : ℤ → ℝ)).foldr
    (fun c z => (Law.k c+Law.k 2*x*z.1-z.2,z.1)) (Law.k 0,Law.k 0)
  have aux (l : List ℤ) : (pair l).1.eval s = (recurrence i l).1 ∧
      (pair l).2.eval s = (recurrence i l).2 := by
    induction l with
    | nil => simp [pair,recurrence,Law.eval]
    | cons c tail ih =>
      change ((c:ℝ)+2*x.eval s*(pair tail).1.eval s+ -1*(pair tail).2.eval s =
        ((c+2*i*(recurrence i tail).1-(recurrence i tail).2 : ℤ) : ℝ)) ∧
        (pair tail).1.eval s = (recurrence i tail).1
      rw [ih.1,ih.2,hx]
      push_cast
      exact ⟨by ring,rfl⟩
  change (a:ℝ)+x.eval s*(pair cs).1.eval s+ -1*(pair cs).2.eval s = _
  rw [(aux cs).1,(aux cs).2,hx]
  push_cast
  ring

/-- Chiron, JD 2451596.5 TT. Coefficients in units of 8e-6 AU from
    the adjoining decoded radius series, independently read by joins.py. -/
def before : List ℤ := [-17308,5876,4241,1484,178,-659,-472,-29,105,81,16,-15,-12,-4,2,2]
def after : List ℤ := [15014,-4085,1224,-759,198,67,-352,-167,170,65,-59,-12,13,3,10,-5]

open Law in
theorem chiron_jump (base : ℝ → ℝ) (hc : ContinuousAt base 2451596.5) :
    let a : ℝ := 2451596.5
    let x := k 1 + k (2/9700)*(day-k a)
    let y := k (-1) + k (2/13500)*(day-k a)
    let p := cheb x ((16303::before).map Int.cast)
    let q := cheb y ((30870::after).map Int.cast)
    p.eval a = 9789 ∧ q.eval a = 9759 ∧
    ¬ DifferentiableAt ℝ (stitch a (fun s => base s+8e-6*p.eval s)
      (fun s => base s+8e-6*q.eval s)) a := by
  intro a x y p q
  have hp : p.eval a = 9789 := by
    unfold p
    rw [cheb_integer x a 1 (by change (1:ℝ)+2/9700*(a+ -1*a) = _; norm_num)]
    exact_mod_cast (show (16303:ℤ)+1*(recurrence 1 before).1-(recurrence 1 before).2 = 9789 by decide)
  have hq : q.eval a = 9759 := by
    unfold q
    rw [cheb_integer y a (-1) (by change (-1:ℝ)+2/13500*(a+ -1*a) = _; norm_num)]
    exact_mod_cast (show (30870:ℤ)+(-1)*(recurrence (-1) after).1-(recurrence (-1) after).2 = 9759 by decide)
  refine ⟨hp,hq,jump (hc.add (continuousAt_const.mul (q.correct a).continuousAt)) ?_⟩
  simp only [hp,hq]
  linarith

end Celestine.Analytic
