import Celestine.OrbitLaws

/-! Minor planets and Pluto. Segment selection is by evaluation time,
    so a delayed target can use a different segment than its range seed.
    Angles are in radians, distances in AU. -/
noncomputable section
namespace Celestine.Analytic
open Curve Law
variable {t : ℝ}

def newton (m e : Curve t) : ℕ → Curve t → Curve t
  | 0, x => x
  | n+1, x =>
    let dx := (m+e*x.sin-x)/(const 1-e*x.cos)
    if |dx.val| < 1e-12 then x+dx else newton m e n (x+dx)

def eccentric (m e : Curve t) := newton m e 20 m

structure Elements where
  a : ℝ
  e : ℝ
  inc : ℝ
  node : ℝ
  peri : ℝ
  anomaly : ℝ
  motion : ℝ
  de : ℝ
  di : ℝ
  dn : ℝ
  dp : ℝ
  da : ℝ

def Elements.atDay (o : Elements) (jd : Curve t) : Polar t :=
  let drift := fun a b => const a+scale b (century jd)
  let e := drift o.e o.de
  let i := drift o.inc o.di
  let p := drift o.peri o.dp
  let m := const o.anomaly+scale o.motion (jd-const 2451545)
  let E := eccentric m e
  let x := E.cos-e
  let y := (const 1-sq e).sqrt*E.sin
  let u := p.cos*x-p.sin*y
  let v := p.sin*x+p.cos*y
  let r := const 1-e*E.cos
  ⟨drift o.node o.dn+angle (i.cos*v) u,(i.sin*v/r).asin,drift o.a o.da*r⟩

structure Ellipse where
  e : ℝ
  anomaly : ℝ
  motion : ℝ
  x : ℝ × ℝ
  y : ℝ × ℝ
  z : ℝ × ℝ

def Ellipse.atOffset (o : Ellipse) (days : Curve t) : Polar t :=
  let E := eccentric (const o.anomaly+scale o.motion days) (const o.e)
  let axis := fun c : ℝ × ℝ => scale c.1 (E.cos-const o.e)+scale c.2 E.sin
  let p := XYZ.mk (axis o.x) (axis o.y) (axis o.z)
  ⟨p.lon,p.lat,p.norm⟩

structure Corrections where
  lon : List ℝ
  lat : List ℝ
  radius : List ℝ

structure Segment where
  start : ℝ
  width : ℝ
  residual : Corrections

structure Fit where
  elements : Elements
  scale : ℝ
  first : Segment
  rest : List Segment

def Fit.atDay (o : Fit) (jd : Curve t) :=
  let s := o.rest.foldl (fun (old : Segment) row =>
    if jd.val > old.start+old.width then row else old) o.first
  let x := k (2/s.width)*(day-k s.start)-k 1
  let correction := fun cs => sample (cheb x cs) jd
  let a := o.elements.atDay jd
  Polar.mk (a.lon+Curve.scale (1/o.scale) (correction s.residual.lon))
    (a.lat+Curve.scale (1/o.scale) (correction s.residual.lat))
    (a.radius+correction s.residual.radius)

structure Extension where
  fit : Fit
  ellipse : Ellipse
  limit : ℝ

structure Minor where
  central : Fit
  early : Extension
  late : Extension

def interpolate (u : Curve t) (p q : Polar t) : Polar t :=
  let w := smooth u
  ⟨mixAngle (2*Real.pi) w p.lon q.lon,mix w p.lat q.lat,mix w p.radius q.radius⟩

def Minor.atDay (o : Minor) (jd : Curve t) :=
  let early := jd.val < 2378496.75
  let edge := if early then 2378496.75 else 2524594.25
  let ext := if early then o.early else o.late
  let d := if early then const edge-jd else jd-const edge
  let reach := if early then edge-ext.limit else ext.limit-edge
  let a := o.central.atDay jd
  let b := ext.fit.atDay jd
  let c := ext.ellipse.atOffset (jd-const ext.limit)
  if d.val ≤ 0 then a else if d.val < 4 then interpolate (scale (1/4) d) a b
  else if d.val ≤ reach-4 then b else if d.val ≥ reach then c
  else interpolate (scale (1/4) (d-const (reach-4))) b c

def minorPlace (o : Minor) (earth : Polar t) :=
  let now := time t
  let ray := fun jd => precess (century now) (o.atDay jd).xyz-earth.xyz
  let r := ray (now-(ray now).delay)
  annual earth.lon r r.norm

structure PlutoTerm where
  j : ℝ
  s : ℝ
  p : ℝ
  lon : ℝ × ℝ
  lat : ℝ × ℝ
  radius : ℝ × ℝ

structure Pluto where
  terms : List PlutoTerm
  history : Corrections
  future : Corrections

def Pluto.atDay (o : Pluto) (jd : Curve t) : Polar t :=
  let angleLaw := fun a b => k rad*(k a+k b*T)
  let series := fun (field : PlutoTerm → ℝ × ℝ) => sample (Law.sum o.terms fun r =>
    let x := k r.j*angleLaw 34.35 3034.9057+k r.s*angleLaw 50.08 1222.1138+
      k r.p*angleLaw 238.96 144.96
    k (field r).1*sine x+k (field r).2*cosine x) jd
  let correct := fun (field : Corrections → List ℝ) =>
    let taper := fun mid half left right rows =>
      let a := scale (1/left) (jd-const (mid-half))
      let b := scale (1/right) (const (mid+half)-jd)
      let w := if a.val < b.val then a else b
      let x := (day-k mid)*k (1/half)
      smooth (if w.val < 1 then w else const 1)*sample (cheb x (field rows)) jd
    if 2376674 < jd.val ∧ jd.val < 2409542 then
      taper 2393110 16436 1826.25 365.25 o.history
    else if 2488069 < jd.val ∧ jd.val < 2526421 then
      taper 2507245 19176 365.25 1826.25 o.future
    else const 0
  let angular := fun x y => scale 1e-6 (series x+scale (5000/3600) (correct y))
  ⟨radians (const 238.957866+scale 144.9594066 (century jd)+angular PlutoTerm.lon Corrections.lon),
   radians (const (-3.908224)+angular PlutoTerm.lat Corrections.lat),
   const 40.7242889+scale 1e-7 (series PlutoTerm.radius+scale 10 (correct Corrections.radius))⟩

def plutoPlace (o : Pluto) (earth : Polar t) :=
  let now := time t
  let m := radians (const 14.89+scale 0.003969 (now-const 2451545))
  let d := scale (light*39.48) (const 1-scale 0.2488 (m+scale 0.2488 m.sin).cos)
  let r := precess (century now) (o.atDay (now-d)).xyz-earth.xyz
  annual earth.lon r r.norm

end Celestine.Analytic
