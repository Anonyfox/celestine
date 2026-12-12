import Celestine.Catalogue
import Celestine.TimeArithmetic

/-! Observer geometry. UT and TT are separate inputs. To differentiate
    along an observation, supply a regular UT curve as a function of TT. -/
noncomputable section
namespace Celestine.Analytic
open Curve
variable {t : ℝ}

def gmst (ut : Curve t) :=
  let c := century ut
  scale (1/240) (scale 86400 (ut+const (1/2))+const 24110.54841+scale 8640184.812866 c+
    scale 0.093104 (sq c)-scale 0.0000062 (sq c*c))

theorem gmst_value (u : Curve t) :
    (gmst u).val = TimeArithmetic.gmstSeconds u.val (century u).val / 240 := by
  let c := (century u).val
  change 1/240*(86400*(u.val+1/2)+24110.54841+8640184.812866*c+
    0.093104*(c*c)-0.0000062*(c*c*c)) = _
  unfold TimeArithmetic.gmstSeconds
  dsimp [c]
  ring

def obliquity (c : Curve t) :=
  let n := radians (const 125.044555-scale 1934.136261 c)
  let f := radians (const 93.272091+scale 483202.017523 c)
  let d := radians (const 297.850195+scale 445267.111446 c)
  let m := radians (const 357.529109+scale 35999.050290 c)
  let ff := scale 2 (f+n)
  let a := ff-scale 2 d
  let mean := const 84381.448+c*(const (-46.815)+c*(const (-0.00059)+scale 0.001813 c))
  scale (rad/3600) (mean+(const 9.2052331+scale 0.0009086 c)*n.cos+
    scale 0.5730336 a.cos+scale 0.0978459 ff.cos-scale 0.0897492 (scale 2 n).cos+
    scale 0.0073871 m.cos+scale 0.0224386 (a+m).cos+scale 0.0200728 (ff-n).cos-
    scale 0.0095929 (a-m).cos-scale 0.0068982 (a-n).cos)

structure Site where
  latitude : ℝ
  longitude : ℝ
  elevation : ℝ
  valid : |latitude| ≤ 90 ∧ |longitude| ≤ 180 ∧ -6378137 < elevation

def Place.xyz (p : Place t) := (Polar.mk (radians p.longitude) (radians p.latitude) p.distance).xyz

structure Local (t : ℝ) where
  ray : XYZ t
  distance : Curve t
  equatorial : XYZ t
  altitude : Curve t
  azimuth : Curve t
  hour : Curve t

def observe (u : Curve t) (site : Site) (p : Place t) :=
  let c := century (time t)
  let eps := obliquity c
  let θ := radians (gmst u+nutation c*eps.cos+const site.longitude)
  let s := Real.sin (rad*site.latitude)
  let k := Real.cos (rad*site.latitude)
  let f := 1/298.257223563
  let e := f*(2-f)
  let n := 6378.137/Real.sqrt (1-e*s^2)
  let h := site.elevation/1000
  let r := (n+h)*k/au
  let z := (n*(1-e)+h)*s/au
  let β := r*au*7.292115e-5/299792.458
  let v := p.xyz.rotateX eps-XYZ.mk (scale r θ.cos) (scale r θ.sin) (const z)
  let w := v.rotateZ (-θ)
  let shift := scale β v.norm
  let east := w.y+shift
  let north := scale k w.z-scale s w.x
  let up := scale k w.x+scale s w.z
  let q := if v.norm.val = 0 then const 1 else v.norm/(v.norm+scale β w.y)
  let eq := (XYZ.mk (v.x-shift*θ.sin) (v.y+shift*θ.cos) v.z).times q
  Local.mk ⟨w.x,east,w.z⟩ v.norm eq
    (degrees (angle up (sq east+sq north).sqrt)) (degrees (angle east north))
    (degrees (angle (-east) w.x))

def separation (a b : XYZ t) := degrees (angle (a.cross b).norm (a.dot b))
def disk (km : ℝ) (r : Curve t) := degrees (const (km/au)/r).asin

def radius : Body → Option ℝ
  | .sun => some 695700 | .moon => some 1737.4 | .mercury => some 2439.4
  | .venus => some 6051.8 | .mars => some 3389.5 | .jupiter => some 69911
  | .saturn => some 58232 | .uranus => some 25362 | .neptune => some 24622
  | .pluto => some 1188.3 | .ceres => some 469.7 | .pallas => some 256.5
  | .juno => some 123.298 | .vesta => some 261.385 | .chiron => some 83
  | _ => none

inductive Horizon : Body → Type where
  | altitude {b} (x : ℝ) (valid : |x| ≤ 90) : Horizon b
  | sunrise : Horizon .sun
  | moonrise : Horizon .moon
  | civil : Horizon .sun
  | nautical : Horizon .sun
  | astronomical : Horizon .sun

def threshold {b : Body} (r : Curve t) : Horizon b → Curve t
  | .altitude x _ => const x
  | .sunrise => const (-34/60)-disk 695700 r
  | .moonrise => const (-34/60)-disk 1737.4 r
  | .civil => const (-6)
  | .nautical => const (-12)
  | .astronomical => const (-18)

def residual {b : Body} (p : Local t) (h : Horizon b) :=
  p.altitude-threshold p.distance h

theorem residual_rate {b : Body} (p : Local t) (h : Horizon b)
    (ha : p.altitude.regular) (hr : (threshold p.distance h).regular) :
    HasDerivAt (residual p h).path (p.altitude.rate-(threshold p.distance h).rate) t :=
  (residual p h).valid ⟨ha,hr⟩

def phase (moon sun : Place t) :=
  let e := moon.longitude-sun.longitude
  let b := radians moon.latitude
  let a := radians sun.latitude
  let v := b.sin*a.sin+b.cos*a.cos*(radians e).cos
  let c := if v.val > 1 then const 1 else if v.val < -1 then const (-1) else v
  let i := angle (sun.distance*(const 1-sq c).sqrt) (moon.distance-sun.distance*c)
  (wrap e.val,degrees i,scale (1/2) (const 1+i.cos),decide (wrap e.val < 180))

theorem illumination (i : ℝ) : 0 ≤ (1+Real.cos i)/2 ∧ (1+Real.cos i)/2 ≤ 1 := by
  constructor <;> linarith [Real.neg_one_le_cos i,Real.cos_le_one i]

/-- Diurnal aberration adds only an east component. All local directional
    calculations can share the unnormalized meridian, east and z. -/
theorem local_shift (x y θ d : ℝ) :
    let a := x-d*Real.sin θ
    let b := y+d*Real.cos θ
    Real.cos θ*a+Real.sin θ*b = Real.cos θ*x+Real.sin θ*y ∧
    Real.cos θ*b-Real.sin θ*a = Real.cos θ*y-Real.sin θ*x+d := by
  constructor
  · ring
  · nlinarith [congrArg (fun z : ℝ => d*z) (Real.sin_sq_add_cos_sq θ)]

end Celestine.Analytic
