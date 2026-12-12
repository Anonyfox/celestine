import Celestine.Lattice

/-! A finite certificate of C¹ matching. All checks use integer arithmetic
    on the actual coefficients, including the unequal duration ratio. -/
namespace Celestine.Analytic
open Law

structure Entry where
  value : ℤ
  slope : ℤ

def clenshaw (i : ℤ) (cs : List ℤ) :=
  cs.foldr (fun a z =>
    (Entry.mk (a+2*i*z.1.value-z.2.value)
      (2*(z.1.value+i*z.1.slope)-z.2.slope),z.1))
    (Entry.mk 0 0,Entry.mk 0 0)

def endpoint (i : ℤ) : List ℤ → Entry
  | [] => ⟨0,0⟩
  | a::cs =>
    let (b,c) := clenshaw i cs
    ⟨a+i*b.value-c.value,b.value+i*b.slope-c.slope⟩

noncomputable def exactAt (x : Law) (s : ℝ) (j : Entry) :=
  x.eval s = j.value ∧ x.D.eval s = j.slope

theorem step_exact (a : ℤ) (x y z : Law) (s : ℝ) (i : ℤ) (b c : Entry)
    (hx : x.eval s = i) (dx : x.D.eval s = 1)
    (hy : exactAt y s b) (hz : exactAt z s c) :
    exactAt (k a+x*y-z) s
      ⟨a+i*b.value-c.value,b.value+i*b.slope-c.slope⟩ := by
  obtain ⟨y₀,y₁⟩ := hy
  obtain ⟨z₀,z₁⟩ := hz
  change (a:ℝ)+x.eval s*y.eval s+ -1*z.eval s = _ ∧
    0+(x.D.eval s*y.eval s+x.eval s*y.D.eval s)+(0*z.eval s+ -1*z.D.eval s) = _
  rw [hx,dx,y₀,y₁,z₀,z₁]
  simp only [Int.cast_sub,Int.cast_add,Int.cast_mul]
  constructor <;> ring

noncomputable def pair (cs : List ℤ) := (cs.map (Int.cast : ℤ → ℝ)).foldr
  (fun a z => (k a+k 2*day*z.1-z.2,z.1)) (k 0,k 0)

theorem pair_exact (i : ℤ) (cs : List ℤ) :
    exactAt (pair cs).1 i (clenshaw i cs).1 ∧ exactAt (pair cs).2 i (clenshaw i cs).2 := by
  induction cs with
  | nil => simp [exactAt,pair,clenshaw,Law.eval,Law.D]
  | cons a cs ih =>
    let b := (clenshaw i cs).1
    let c := (clenshaw i cs).2
    refine ⟨?_,ih.1⟩
    change exactAt (k a+k 2*day*(pair cs).1-(pair cs).2) i
      ⟨a+2*i*b.value-c.value,2*(b.value+i*b.slope)-c.slope⟩
    have e := ih.1
    have f := ih.2
    change exactAt _ _ b at e
    change exactAt _ _ c at f
    let y := (pair cs).1
    let z := (pair cs).2
    change (a:ℝ)+2*i*y.eval i+ -1*z.eval i = _ ∧
      0+((0*i+2*1)*y.eval i+2*i*y.D.eval i)+(0*z.eval i+ -1*z.D.eval i) = _
    change exactAt y _ b at e
    change exactAt z _ c at f
    rw [e.1,e.2,f.1,f.2]
    simp only [Int.cast_sub,Int.cast_add,Int.cast_mul,Int.cast_ofNat]
    constructor <;> ring

noncomputable def polynomial (cs : List ℤ) := cheb day (cs.map Int.cast)

theorem endpoint_exact (i : ℤ) (cs : List ℤ) :
    exactAt (polynomial cs) i (endpoint i cs) := by
  cases cs with
  | nil => simp [exactAt,polynomial,cheb,endpoint,Law.eval,Law.D]
  | cons a cs =>
    obtain ⟨h,g⟩ := pair_exact i cs
    exact step_exact a day _ _ i i _ _ rfl rfl h g

noncomputable def chart (a w : ℝ) (i : ℤ) (cs : List ℤ) (s : ℝ) :=
  (polynomial cs).eval (i+(2/w)*(s-a))

theorem chart_exact (a w : ℝ) (i : ℤ) (cs : List ℤ) :
    chart a w i cs a = (endpoint i cs).value ∧
    HasDerivAt (chart a w i cs) ((endpoint i cs).slope*(2/w)) a := by
  obtain ⟨hp,hv⟩ := endpoint_exact i cs
  have h := (polynomial cs).correct i
  rw [hv] at h
  have f := (((hasDerivAt_id' a).sub_const a).const_mul (2/w)).const_add (i:ℝ)
  simp only [mul_one] at f
  refine ⟨by simpa [chart] using hp,?_⟩
  exact (show HasDerivAt (polynomial cs).eval ((endpoint i cs).slope:ℝ)
    (i+2/w*(a-a)) by simpa using h).comp a f

/-- Two integer comparisons suffice. Widths are positive integer multiples
    of a common grain in days. Both patches use one coefficient quantum. -/
theorem certified_join (a g : ℝ) (l r : List ℤ) (m n : ℤ)
    (hg : 0 < g) (hm : 0 < m) (hn : 0 < n)
    (value : (endpoint 1 l).value = (endpoint (-1) r).value)
    (slope : (endpoint 1 l).slope*n = (endpoint (-1) r).slope*m) :
    HasDerivAt (stitch a (chart a (g*m) 1 l) (chart a (g*n) (-1) r))
      ((endpoint 1 l).slope*(2/(g*m))) a := by
  obtain ⟨p,h⟩ := chart_exact a (g*m) 1 l
  obtain ⟨q,k⟩ := chart_exact a (g*n) (-1) r
  have hs : ((endpoint 1 l).slope:ℝ)*n = ((endpoint (-1) r).slope:ℝ)*m := by
    exact_mod_cast slope
  refine joined h ?_ (by rw [p,q,value])
  convert k using 1
  field_simp
  linarith

end Celestine.Analytic

namespace Celestine.Analytic

/-- In a block with matching physical slopes, only the first patch
    needs its constant and linear coefficients stored. This remains
    exact with unequal durations, using one integer quotient per axis. -/
def recover (m n : ℤ) (left : Entry) (tail : List ℤ) :=
  let rest := endpoint (-1) (0::0::tail)
  let b := left.slope*n/m-rest.slope
  (left.value+b-rest.value,b)

theorem restore (m n : ℤ) (left : Entry) (a b : ℤ) (tail : List ℤ)
    (width : 0 < m)
    (value : left.value = (endpoint (-1) (a::b::tail)).value)
    (slope : left.slope*n = (endpoint (-1) (a::b::tail)).slope*m) :
    recover m n left tail = (a,b) := by
  unfold recover
  rw [slope,Int.mul_ediv_cancel _ width.ne',value]
  simp only [endpoint,clenshaw,List.foldr_cons]
  congr 1 <;> ring

end Celestine.Analytic

namespace Celestine.Analytic
open Curve

/-- At the shared day the emitted trajectory may sample both patches,
    even if emission time reverses direction. Differentiate the actual
    piecewise function. The base law is in physical units, q converts
    one integer residual to radians or AU. -/
theorem delayed_join {t : ℝ} (g q : ℝ) (l r : List ℤ) (m n : ℤ)
    (base emission : Curve t) (hb : base.regular) (he : emission.regular)
    (hg : 0 < g) (hm : 0 < m) (hn : 0 < n)
    (value : (endpoint 1 l).value = (endpoint (-1) r).value)
    (slope : (endpoint 1 l).slope*n = (endpoint (-1) r).slope*m) :
    let a := emission.val
    let fit := stitch a (chart a (g*m) 1 l) (chart a (g*n) (-1) r)
    HasDerivAt (fun s => base.path s+q*fit (emission.path s))
      (base.rate+q*((endpoint 1 l).slope*(2/(g*m))*emission.rate)) t :=
  (base.valid hb).add (((certified_join emission.val g l r m n hg hm hn value slope).comp
    t (emission.valid he)).const_mul q)

/-- A centered sample can report retrograde even with a strictly
    positive advance on each side. The step must be positive and the
    longitude must be lifted before applying this test. -/
theorem false_retrograde (p q a b h : ℝ) (step : 0 < h) :
    ((b-q)+(p-a)+(q-p))/(2*h) < 0 ↔ (b-q)+(p-a) < p-q := by
  rw [div_neg_iff]
  have hp := mul_pos (by norm_num : (0:ℝ) < 2) step
  constructor
  · rintro (⟨_,_⟩|⟨_,_⟩) <;> linarith
  · intro j
    right
    constructor <;> linarith

end Celestine.Analytic
