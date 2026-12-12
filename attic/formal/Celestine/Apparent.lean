import Celestine.Analytic
/-! Observation geometry. Reception time and delay are TT days. Vectors
    are AU, angles are radians internally, public angles are degrees.
    The scalar laws use the adopted model constants, not idealized
    knowledge of actual planetary motion. -/
noncomputable section
namespace Celestine.Analytic
open Curve
variable {t : ℝ}

def rad : ℝ := Real.pi/180
def light : ℝ := 0.0057755183
def au : ℝ := 149597870.7
def century (x : Curve t) := scale (1/36525) (x-const 2451545)
def degrees (x : Curve t) := scale (1/rad) x
def radians (x : Curve t) := scale rad x
def sq (x : Curve t) := x*x

structure XYZ (t : ℝ) where
  x : Curve t
  y : Curve t
  z : Curve t

namespace XYZ
def sub (p q : XYZ t) : XYZ t := ⟨p.x-q.x,p.y-q.y,p.z-q.z⟩
def add (p q : XYZ t) : XYZ t := ⟨p.x+q.x,p.y+q.y,p.z+q.z⟩
instance : Add (XYZ t) := ⟨add⟩
instance : Sub (XYZ t) := ⟨sub⟩
def times (p : XYZ t) (s : Curve t) : XYZ t := ⟨p.x*s,p.y*s,p.z*s⟩
def dot (p q : XYZ t) := p.x*q.x+p.y*q.y+p.z*q.z
def cross (p q : XYZ t) : XYZ t :=
  ⟨p.y*q.z-p.z*q.y,p.z*q.x-p.x*q.z,p.x*q.y-p.y*q.x⟩
def norm (p : XYZ t) := (p.dot p).sqrt
def delay (p : XYZ t) := scale light p.norm
def lon (p : XYZ t) := angle p.y p.x
def lat (p : XYZ t) := angle p.z (sq p.x+sq p.y).sqrt

/-- Norm derivative with only one dot product and division. -/
theorem range_rate (p : XYZ t) (h : p.norm.val ≠ 0) :
    p.norm.rate = (p.x.val*p.x.rate+p.y.val*p.y.rate+p.z.val*p.z.rate)/p.norm.val := by
  change (p.x.rate*p.x.val+p.x.val*p.x.rate+(p.y.rate*p.y.val+p.y.val*p.y.rate)+
    (p.z.rate*p.z.val+p.z.val*p.z.rate))/(2*p.norm.val) = _
  field_simp
  ring

def rotateX (p : XYZ t) (e : Curve t) : XYZ t :=
  ⟨p.x,e.cos*p.y-e.sin*p.z,e.sin*p.y+e.cos*p.z⟩
def rotateZ (p : XYZ t) (e : Curve t) : XYZ t :=
  ⟨e.cos*p.x-e.sin*p.y,e.sin*p.x+e.cos*p.y,p.z⟩
end XYZ

structure Polar (t : ℝ) where
  lon : Curve t
  lat : Curve t
  radius : Curve t

def Polar.xyz (p : Polar t) : XYZ t :=
  let xy := p.radius*p.lat.cos
  ⟨xy*p.lon.cos,xy*p.lon.sin,p.radius*p.lat.sin⟩

/-- The TT-day Jacobian of the moving spherical frame. -/
theorem polar_rate (p : Polar t) :
    let rho := p.radius.val*Real.cos p.lat.val
    let drho := p.radius.rate*Real.cos p.lat.val-p.xyz.z.val*p.lat.rate
    p.xyz.x.rate = drho*Real.cos p.lon.val-p.xyz.y.val*p.lon.rate ∧
    p.xyz.y.rate = drho*Real.sin p.lon.val+p.xyz.x.val*p.lon.rate ∧
    p.xyz.z.rate = p.radius.rate*Real.sin p.lat.val+rho*p.lat.rate := by
  simp only [Polar.xyz,Curve.val, show ∀ a b : Curve t, a*b = Curve.mul a b from fun _ _ => rfl, Curve.mul,Curve.sin,Curve.cos]
  constructor
  · ring
  · constructor <;> ring

/-- These three angles map the J2000 ecliptic to the ecliptic of date.
    The frame uses reception time also for retarded targets. -/
def precessionAngles (T : Curve t) :=
  let arc := fun x : Curve t => scale (rad/3600) x
  let eta := arc (T*(const 47.0029+T*(const (-0.03302)+scale 0.00006 T)))
  let node := arc (const 629554.9824+T*(const (-869.8089)+scale 0.03536 T))
  let shift := arc (T*(const 5029.0966+T*(const 1.11113-scale 0.000006 T)))
  (eta,node,shift)

def precess (T : Curve t) (p : XYZ t) :=
  let (eta,node,shift) := precessionAngles T
  ((p.rotateZ (-node)).rotateX (-eta)).rotateZ (node+shift)

/-- Equivalence of the compact precession chart with two frame rotations
    before adding the final node and precession in longitude. -/
theorem precess_chart (x y z n e : ℝ) :
    let y₀ := Real.sin n*x-Real.cos n*y
    Real.cos (-n)*x-Real.sin (-n)*y = Real.cos n*x+Real.sin n*y ∧
    Real.cos (-e)*(Real.sin (-n)*x+Real.cos (-n)*y)-Real.sin (-e)*z =
      -(Real.cos e*y₀-Real.sin e*z) ∧
    Real.sin (-e)*(Real.sin (-n)*x+Real.cos (-n)*y)+Real.cos (-e)*z =
      Real.sin e*y₀+Real.cos e*z := by
  simp only [Real.cos_neg,Real.sin_neg]
  constructor
  · ring
  · constructor <;> ring

/-- Thirteen IAU longitude terms in milliarcseconds. The polynomial
    amplitude and every argument carry their TT derivative. -/
def nutation (T : Curve t) :=
  let l := radians (const 135+scale 477199 T)
  let m := radians (const 358+scale 35999 T)
  let f := radians (const 93.3+scale 483202.02 T)
  let d := radians (const 297.9+scale 445267.1 T)
  let n := radians (const 125.045-scale 1934.136 T)
  let ff := scale 2 (n+f)
  let aa := ff-scale 2 d
  let wave := fun a (x : Curve t) => scale a x.sin
  scale (1/3600000) ((const (-17206)-scale 17.5 T)*n.sin-wave 1317 aa-wave 228 ff+
    wave 207 (scale 2 n)+wave 148 m+wave 71 l-wave 52 (aa+m)-wave 39 (ff-n)-
    wave 30 (ff+l)+wave 22 (aa-m)+wave 16 (scale 2 d-l)+wave 13 (aa-n)+wave 12 (ff-l))

structure Place (t : ℝ) where
  longitude : Curve t
  latitude : Curve t
  distance : Curve t

def frame (truth : Bool) (p : Place t) : Place t :=
  if truth then {p with longitude := p.longitude+nutation (century (time t))} else p

structure Result where
  longitude : ℝ
  latitude : ℝ
  distance : ℝ
  longitudeSpeed : ℝ
  retrograde : Bool

def publish (speeds : Bool) (p : Place t) : Result :=
  let v := if speeds then p.longitude.rate else 0
  ⟨wrap p.longitude.val,p.latitude.val,p.distance.val,v,decide (v < 0)⟩

def Place.regular (p : Place t) :=
  p.longitude.regular ∧ p.latitude.regular ∧ p.distance.regular

theorem published (p : Place t) (h : p.regular) :
    let r := publish true p
    0 ≤ r.longitude ∧ r.longitude < 360 ∧
    r.longitude = p.longitude.liftAt t ∧
    HasDerivAt p.longitude.liftAt r.longitudeSpeed t ∧
    HasDerivAt p.latitude.path p.latitude.rate t ∧
    HasDerivAt p.distance.path p.distance.rate t ∧
    (r.retrograde = true ↔ r.longitudeSpeed < 0) := by
  exact ⟨(wrap_range _).1,(wrap_range _).2,rfl,(display _ h.1).2,
         p.latitude.valid h.2.1,p.distance.valid h.2.2,decide_eq_true_iff⟩

theorem same_position (p : Place t) :
    (publish false p).longitude = (publish true p).longitude ∧
    (publish false p).latitude = (publish true p).latitude ∧
    (publish false p).distance = (publish true p).distance ∧
    (publish false p).longitudeSpeed = 0 ∧ (publish false p).retrograde = false := by
  simp [publish]

/-- Short-arc interpolation. The selected revolution is locally constant
    except at antipodes. The blend has zero weight slope at both ends. -/
def smooth (u : Curve t) := u*u*(const 3-scale 2 u)
def mix (w a b : Curve t) := a+w*(b-a)
def mixAngle (period : ℝ) (w a b : Curve t) :=
  let x := (b.val-a.val)/period
  let n := if x < 0 then -⌊-x+1/2⌋ else ⌊x+1/2⌋
  mix w a (b-const (period*n))

theorem blend_rate (w a b : Curve t) :
    (mix w a b).rate =
      a.rate+w.val*(b.rate-a.rate)+w.rate*(b.val-a.val) := by
  change a.rate+(w.rate*(b.val-a.val)+w.val*(b.rate-a.rate)) = _
  ring

/-- Apparent Sun, mean frame. FK5 tilt affects latitude only. -/
def solar (earth : Polar t) : Place t :=
  let T := century (time t)
  let a := earth.lon+const Real.pi-radians (T*(const 1.397+scale 0.00031 T))
  ⟨degrees earth.lon+const 180-scale (1/3600) (const 0.09033+const 20.4898/earth.radius),
    -degrees earth.lat+scale (0.03916/3600) (a.cos-a.sin),earth.radius⟩

/-- Annual aberration of heliocentric models. The input ray is already
    geocentric. The solar argument depends on both moving longitudes. -/
def annual (earthLon : Curve t) (ray : XYZ t) (range : Curve t) : Place t :=
  let T := century (time t)
  let e := const 0.016708634-T*(const 0.000042037+scale 0.0000001267 T)
  let l := ray.lon
  let b := ray.lat
  let peri := radians (const 102.93735+T*(const 1.71946+scale 0.00046 T))-l
  let sun := earthLon+const Real.pi-l
  let k := scale (t := t) 0.0056932
  ⟨degrees l+k ((e*peri.cos-sun.cos)/b.cos),
   degrees b-k (b.sin*(sun.sin-e*peri.sin)),range⟩

/-- Bending uses the selected smooth extension at the clamp. -/
def bend (r e : XYZ t) :=
  let q := r+e
  let em := e.norm
  let qe := q.norm*em
  let raw := qe+q.dot e
  let cutoff := scale 0.000001 qe/(em*em)
  let denom := if raw.val > cutoff.val then raw else cutoff
  r+(e.times (r.dot r)-r.times (e.dot r)).times (const 0.0000000197412574336/(em*denom))

/-- Stellar aberration. The distance law is the geometric pre-bending
    range. Its tangent must use the same unbent vector pair. -/
def stellar (ray velocity : XYZ t) (range : Curve t) :=
  let g := (const 1-scale (light*light) (velocity.dot velocity)).sqrt
  let radial := scale light (ray.dot velocity)
  let factor := scale light (range+radial/(const 1+g))/g
  (ray+velocity.times factor,(range+radial)/g)

end Celestine.Analytic
