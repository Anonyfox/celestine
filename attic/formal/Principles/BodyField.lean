import Principles.Spin
import Principles.Locked

/-! Exterior gravity in inertial AU. Body axes are held fixed only
    during spatial differentiation. Their orientation may vary in time.
    No latitude, longitude, pole division or fitted trajectory. -/
noncomputable section
namespace Principles.Figure
open Real

/-- A potential with a verified Cartesian gradient away from the origin. -/
structure Field where
  value : Vec → ℝ
  grad : Vec → Vec
  law : ∀ {p : ℝ → Vec} {v : Vec} {t : ℝ}, 0 < length (p t) →
    (∀ i, HasDerivAt (fun s => p s i) (v i) t) →
    HasDerivAt (fun s => value (p s)) (dot (grad (p t)) v) t

namespace Field
def const (k : ℝ) : Field := ⟨fun _ => k, fun _ _ => 0, by
  intro p v t _ _
  simpa [dot] using hasDerivAt_const t k⟩

def axis (u : Vec) : Field := ⟨dot u, fun _ => u, by
  intro p v t _ h
  exact HasDerivAt.fun_sum fun i _ => (h i).const_mul _⟩

def invRadius : Field := ⟨fun p => 1/length p,Principles.field 1,by
  intro p v t valid h
  have d := (hasDerivAt_const t (1:ℝ)).div (length_rate p v t h valid) valid.ne'
  have e : dot (Principles.field 1 (p t)) v = -dot (p t) v / length (p t)^3 := by
    simp only [dot,Principles.field,Fin.sum_univ_three]; ring
  rw [e]
  convert d using 1
  field_simp
  ring⟩

def plus (x y : Field) : Field := ⟨fun p => x.value p+y.value p,
    fun p => x.grad p+y.grad p,by
  intro p v t valid h
  convert (x.law valid h).add (y.law valid h) using 1
  simp [dot,add_mul,Finset.sum_add_distrib]⟩

def times (x y : Field) : Field := ⟨fun p => x.value p*y.value p,
    fun p i => x.grad p i*y.value p+x.value p*y.grad p i,by
  intro p v t valid h
  convert (x.law valid h).mul (y.law valid h) using 1
  simp only [dot,Finset.sum_mul,Finset.mul_sum,← Finset.sum_add_distrib]
  apply Finset.sum_congr rfl
  intro i _; ring⟩

instance : Add Field := ⟨plus⟩
instance : Mul Field := ⟨times⟩
instance : Sub Field := ⟨fun x y => x + const (-1)*y⟩
def sq (x : Field) := x*x

/-- Dimensionless exterior real solid harmonics, unnormalized,
    without the Condon–Shortley sign. The base is R/r. Standard
    Legendre recurrence applied to cos(mλ) and sin(mλ) separately. -/
structure Axes where
  x : Vec
  y : Vec
  z : Vec

def ratio (R : ℝ) := const R*invRadius
def argument (R : ℝ) (u : Vec) := ratio R*invRadius*axis u
def sector (R : ℝ) (a : Axes) : ℕ → Field × Field
  | 0 => (ratio R,const 0)
  | m+1 =>
    let (c,s) := sector R a m
    let x := argument R a.x
    let y := argument R a.y
    let k := const (2*(m:ℝ)+1)
    (k*(x*c-y*s),k*(y*c+x*s))

/-- The order is m and the degree is m+d. -/
def zonal (R : ℝ) (z : Vec) (m : ℕ) (u : Field) : ℕ → Field
  | 0 => u
  | 1 => const (2*(m:ℝ)+1)*argument R z*u
  | d+2 =>
    let n : ℝ := m+d+2
    const (1/(d+2:ℝ))*(const (2*n-1)*argument R z*zonal R z m u (d+1) -
      const (n+m-1)*sq (ratio R)*zonal R z m u d)

def harmonic (R : ℝ) (a : Axes) (m d : ℕ) (C S : ℝ) :=
  let (x,y) := sector R a m
  zonal R a.z m (const C*x + const S*y) d

/-- μ/R is supplied outside the dimensionless expansion. Only
    degrees >= 2 belong here when the centre already has a monopole. -/
structure Moment where
  m : ℕ
  d : ℕ
  high : 2 ≤ m+d
  C : ℝ
  S : ℝ

def figure (R : ℝ) (a : Axes) (terms : List Moment) :=
  const (1/R)*terms.foldr (fun q acc => harmonic R a q.m q.d q.C q.S + acc) (const 0)

theorem exterior (R : ℝ) (a : Axes) (terms : List Moment) {p : ℝ → Vec}
    {v : Vec} {t : ℝ} (pos : 0 < R) (far : R < length (p t))
    (h : ∀ i, HasDerivAt (fun s => p s i) (v i) t) :
    HasDerivAt (fun s => (figure R a terms).value (p s))
      (dot ((figure R a terms).grad (p t)) v) t :=
  (figure R a terms).law (pos.trans far) h

@[simp] theorem eval_add (x y : Field) (p : Vec) :
    (x+y).value p = x.value p+y.value p := rfl
@[simp] theorem eval_mul (x y : Field) (p : Vec) :
    (x*y).value p = x.value p*y.value p := rfl
@[simp] theorem eval_const (x : ℝ) (p : Vec) : (const x).value p = x := rfl
@[simp] theorem eval_sub (x y : Field) (p : Vec) :
    (x-y).value p = x.value p-y.value p := by
  change x.value p+ -1*y.value p = _
  ring

/-- Anchor signs, scaling and normalization to the separately
    derived quadrupole. C₂₀ = -J₂, C₂₂ is positive along x. -/
theorem degree_two (R J C S : ℝ) (a : Axes) (p : Vec)
    (rp : 0 < R) (far : 0 < length p) :
    (harmonic R a 0 2 (-J) 0 + harmonic R a 2 0 C S).value p/R =
      potential (J*R^2) (length p) (dot a.z p) +
      3*R^2/length p^5*(C*(dot a.x p^2-dot a.y p^2)+2*S*dot a.x p*dot a.y p) := by
  simp [harmonic,zonal,sector,sq,argument,ratio,axis,invRadius,potential]
  field_simp
  ring

end Field
end Principles.Figure
