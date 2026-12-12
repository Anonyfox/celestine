import Celestine.Observer

/-! Small evaluation graphs for the analytic laws. Units follow the
    independent variable (days unless a harmonic argument uses tau). -/
noncomputable section
namespace Celestine.Analytic
open Curve
variable {t : ℝ}

/-- The third derivative is a scaled copy of the already accumulated
    velocity. There is no third trigonometric evaluation. -/
theorem carrier_jerk (a b w s : ℝ) :
    HasDerivAt (fun x => -(w*w)*(a*Real.cos (w*x)+b*Real.sin (w*x)))
      (-(w*w)*(w*(b*Real.cos (w*s)-a*Real.sin (w*s)))) s :=
  (OrbitKernel.cartesian_rate a b w s).const_mul _

theorem horner_jerk {a v b : ℝ → ℝ} {j k x : ℝ}
    (ha : HasDerivAt a j x) (hv : HasDerivAt v (a x) x) (hb : HasDerivAt b k x) :
    HasDerivAt (fun s => a s*s+2*v s+b s) (j*x+3*a x+k) x := by
  convert ((ha.mul (hasDerivAt_id' x)).add (hv.const_mul 2)).add hb using 1
  ring

/-- Fused Clenshaw tangent with normalized argument as the variable. -/
theorem clenshaw_step {a b : ℝ → ℝ} {u v x : ℝ} (c : ℝ)
    (ha : HasDerivAt a u x) (hb : HasDerivAt b v x) :
    HasDerivAt (fun y => 2*y*a y-b y+c) (2*(a x+x*u)-v) x := by
  convert ((((hasDerivAt_id' x).const_mul 2).mul ha).sub hb).add_const c using 1
  ring

/-- The nonuniform segment length is part of the physical rate. -/
theorem patch_rate {f : ℝ → ℝ} {a width s v : ℝ}
    (h : HasDerivAt f v (2*(s-a)/width-1)) :
    HasDerivAt (fun y => f (2*(y-a)/width-1)) (v*(2/width)) s := by
  have g := ((((hasDerivAt_id' s).sub_const a).const_mul 2).div_const width).sub_const 1
  simpa using h.comp s g

/-- A position and a tangent give inertial velocity without sampling
    a second TT instant. Position in km, rate in km per second. -/
def XYZ.velocity (p : XYZ t) : XYZ t :=
  ⟨const (p.x.rate/86400),const (p.y.rate/86400),const (p.z.rate/86400)⟩

def angularVelocity (c : Curve t) : XYZ t :=
  let (e,n,p) := precessionAngles c
  let l := n+p
  let h := scale n.rate e.sin
  (XYZ.mk (scale (-e.rate) l.cos+h*l.sin) (scale (-e.rate) l.sin-h*l.cos)
    (const p.rate+scale n.rate (const 1-e.cos))).times (const (1/86400))

def elements (a : Lunar) (t : ℝ) :=
  let r := (a.place (t := t) false).xyz.times (const au)
  let v := r.velocity-(angularVelocity (century (time t))).cross r
  let h := r.cross v
  let e := (v.cross h).times (const (1/403503.2355))-r.times (const 1/r.norm)
  (wrap (degrees (angle h.x (-h.y))).val,wrap (degrees (angle (-e.y) (-e.x))).val)

/-- Rotation about z contributes ω × r to the derivative. -/
theorem rotate_z_rate (p : XYZ t) (l : Curve t) :
    let q := p.rotateZ l
    q.x.rate = Real.cos l.val*p.x.rate-Real.sin l.val*p.y.rate-l.rate*q.y.val ∧
    q.y.rate = Real.sin l.val*p.x.rate+Real.cos l.val*p.y.rate+l.rate*q.x.val := by
  simp only [XYZ.rotateZ,Curve.val,
    show ∀ a b : Curve t, a*b = Curve.mul a b from fun _ _ => rfl,
    show ∀ a b : Curve t, a+b = Curve.add a b from fun _ _ => rfl,
    show ∀ a b : Curve t, a-b = Curve.sub a b from fun _ _ => rfl,
    Curve.add,Curve.sub,Curve.mul,Curve.sin,Curve.cos]
  constructor <;> ring

/-- Transport the three instantaneous rotation axes into the final frame.
    The input z axis cancels most of the final z rotation. -/
theorem precession_spin (e l dn de dp : ℝ) :
    let s := Real.sin l
    let c := Real.cos l
    let h := dn*Real.sin e
    (-de)*c-(-dn)*Real.sin e*s = -de*c+h*s ∧
    (-de)*s+(-dn)*Real.sin e*c = -de*s-h*c ∧
    dn+dp+(-dn)*Real.cos e = dp+dn*(1-Real.cos e) := by
  dsimp
  constructor
  · ring
  · constructor <;> ring

end Celestine.Analytic
