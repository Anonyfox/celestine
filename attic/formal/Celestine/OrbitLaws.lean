import Celestine.Apparent

/-! Solar-system trajectories in TT days. Tables are decoded real coefficients.
    Time scales and the two different velocity contracts are explicit. -/
noncomputable section
namespace Celestine.Analytic
open Curve Law
variable {t : ℝ}

def T := (day-k 2451545)*k (1/36525)
def tau := T*k (1/10)

structure Fourier where
  a : ℝ
  b : ℝ
  c : ℝ

abbrev Orders := List (List Fourier)
def harmonics (rows : List Fourier) :=
  Law.sum rows fun r => k r.a * cosine (k r.b+k r.c*tau)
def vsop (o : Orders) :=
  k (1/10^8)*o.foldr (fun rows z => harmonics rows+tau*z) (k 0)

/-- Only the displacement estimate uses the truncated velocity. The
    derivative of the reception position must use the whole series. -/
def leading (o : Orders) (mean : ℝ) :=
  k (1/36525000000000)*(k mean + Law.sum ((o.headD []).take 6)
    (fun r => k (-r.a*r.c)*sine (k r.b+k r.c*tau)))

structure Spherical where
  l : Orders
  b : Orders
  r : Orders

def Spherical.atDay (o : Spherical) (x : Curve t) : Polar t :=
  ⟨sample (vsop o.l) x,sample (vsop o.b) x,sample (vsop o.r) x⟩

def traditional (o : Spherical) (earth : Polar t) (giant : Bool) (offset : ℝ) :=
  let now := time t
  let p := o.atDay now
  let d := (p.xyz-earth.xyz).delay
  let move := fun (s : Curve t) (rows : Orders) (m : ℝ) =>
    s-d*sample (if giant then (vsop rows).D else leading rows m) now
  let mean := (((o.l.drop 1).headD []).headD ⟨0,0,0⟩).a
  let q : Polar t := ⟨move p.lon o.l mean, move p.lat o.b 0, move p.radius o.r 0⟩
  let r := q.xyz-earth.xyz
  let a := annual earth.lon (if giant then bend r earth.xyz else r) r.norm
  {a with longitude := a.longitude+const offset}

/-- Clenshaw for ascending coefficients, full constant term. -/
def cheb (x : Law) : List ℝ → Law
  | [] => k 0
  | a::rest =>
    let b := rest.foldr (fun c z => (k c+k 2*x*z.1-z.2,z.1)) (k 0,k 0)
    k a+x*b.1-b.2

structure Carrier where
  w : ℝ
  c : Law
  s : Law

def Carrier.osc (a : Carrier) :=
  a.c*cosine (k a.w*tau)+a.s*sine (k a.w*tau)

structure Band where
  w : ℝ
  patches : List (List ℝ × List ℝ)

def Band.atEpoch (b : Band) (jd : ℝ) :=
  let n := b.patches.length
  let u := tau.eval jd*(n/0.201)+n
  let i := min (n-1) ⌊u/2⌋₊
  let x := tau*k (n/0.201)+k (n-(2*(i:ℝ)+1))
  let p := b.patches[i]?.getD ([],[])
  Carrier.osc ⟨b.w,cheb x p.1,cheb x p.2⟩

structure Axis where
  orders : List (List Carrier)
  bands : List Band

def Axis.law (a : Axis) (jd : ℝ) (slow : Bool) :=
  let f := a.orders.foldr (fun rows z => Law.sum rows Carrier.osc+tau*z) (k 0)
  Law.sum a.bands (fun b => b.atEpoch jd) + if slow then k 0 else k 1e-11*f

structure Orbit where
  x : Axis
  y : Axis
  z : Axis

structure VectorLaw where
  x : Law
  y : Law
  z : Law

def Orbit.law (o : Orbit) (jd : ℝ) (slow := false) : VectorLaw :=
  ⟨o.x.law jd slow,o.y.law jd slow,o.z.law jd slow⟩
def VectorLaw.D (p : VectorLaw) : VectorLaw := ⟨p.x.D,p.y.D,p.z.D⟩
def VectorLaw.atDay (p : VectorLaw) (x : Curve t) : XYZ t :=
  ⟨sample p.x x,sample p.y x,sample p.z x⟩

def extrapolate (p : Law) (origin target : Curve t) :=
  let h := target-origin
  sample p origin+h*(sample p.D origin+scale (1/2) h*sample p.D.D origin)

/-- Optimized tangent. The jerk is multiplied by the origin rate,
    not the final emission rate. It vanishes on the first fitted pass. -/
theorem extrapolate_rate (p : Law) (a b : Curve t) :
    let h := b.val-a.val
    (extrapolate p a b).rate =
      b.rate*(p.D.eval a.val+h*p.D.D.eval a.val)+
        (h*h/2)*a.rate*p.D.D.D.eval a.val := by
  let h := b.val-a.val
  change p.D.eval a.val*a.rate+((b.rate-a.rate)*(p.D.eval a.val+
    (1/2*h)*p.D.D.eval a.val)+h*(p.D.D.eval a.val*a.rate+
    (1/2*(b.rate-a.rate)*p.D.D.eval a.val+(1/2*h)*(p.D.D.D.eval a.val*a.rate)))) = _
  dsimp [h]
  ring

def barycentric (earth : VectorLaw) (target : Orbit) (sun : Option VectorLaw)
    (retard : Bool) (now : Curve t) :=
  let e := earth.atDay now
  let start := (target.law now.val retard).atDay now
  let d₀ := (start-e).delay
  let a := if retard then now-d₀ else now
  let p := target.law a.val
  let emit := fun d =>
    let axis := fun law => extrapolate law a (now-d)
    XYZ.sub ⟨axis p.x,axis p.y,axis p.z⟩ e
  let r := emit (emit d₀).delay
  let ray := match sun with
    | none => r
    | some s => bend r (e-s.atDay now)
  let apparent := stellar ray (earth.D.atDay now) r.norm
  let q := precess (century now) apparent.1
  Place.mk (degrees q.lon) (degrees (q.z/apparent.2).asin) r.norm

def align (p : Place t) :=
  let c := century (time t)
  let u := if c.val ≤ -2 then const (-2) else if 2 ≤ c.val then const 2 else c
  {p with longitude := p.longitude-scale (1/3600) (const 0.20738301+scale 0.1711276 u)}

def transition (legacy fitted : Place t) :=
  let x := sample tau (time t)
  let u := if x.val < 0 then -x else x
  if u.val > 0.201 then legacy else if u.val ≤ 0.2 then fitted else
  let w := smooth (scale 1000 (const 0.201-u))
  let a := legacy.longitude.liftAt t
  let b := fitted.longitude.liftAt t
  let shift := if b-a > 180 then -360 else if b-a < -180 then 360 else 0
  let arc := fitted.longitude-legacy.longitude+
    const ((b-a+shift)-(fitted.longitude.val-legacy.longitude.val))
  Place.mk (legacy.longitude+w*arc)
    (mix w legacy.latitude fitted.latitude) (mix w legacy.distance fitted.distance)

end Celestine.Analytic
