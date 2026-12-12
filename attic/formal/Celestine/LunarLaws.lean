import Celestine.OrbitLaws

/-! ELP arguments and point models use different angular origins. All D
    operators are per TT day, including those inside light-time terms. -/
noncomputable section
namespace Celestine.Analytic
open Law Curve
variable {t : ℝ}

def meanNode := poly T [125.0445479,-1934.1362891,0.0020754,1/467441,-1/60616000]
def meanApogee := poly T [263.3532465,4069.0137287,-0.01032,-1/80053,1/18999000]

def pointSeries (apogee : Bool) :=
  let d := k rad*poly T [297.8501921,445267.1114034,-0.0018819,1/545868,-1/113065000]
  let m := k rad*poly T [357.5291092,35999.0502909,-0.0001536,1/24490000]
  let p := k rad*poly T [134.9633964,477198.8675055,0.0087414,1/69699,-1/14712000]
  let f := k rad*poly T [93.272095,483202.0175233,-0.0036539,-1/3526000,1/863310000]
  let a := k 2*d
  let b := k 2*p
  let c := k 2*f
  let w := fun r x => k r*sine x
  if apogee then
    meanApogee-w 1.6769 (a-p)+w 0.4589 a-w 0.1856 p-w 0.112 c+w 0.0455 (a-b)-
      w 0.0387 d-w 0.0291 b+w 0.0234 (a-m)-w 0.0197 (d-p)+w 0.0182 (a+p)-
      w 0.0143 (a-m-p)-w 0.0121 m+w 0.0118 (d+p)-w 0.0111 (c-a)+w 0.0074 (a+m)
  else
    meanNode-w 1.4979 (a-c)-w 0.15 m-w 0.1226 a+w 0.1176 c-w 0.0801 (b-c)+
      w 0.0943 (a+c)+w 0.0582 (a-p)-w 0.0539 (p-c)-w 0.0458 (a-m)+w 0.0327 (a+p)-
      w 0.0304 (p+c)-w 0.0173 (a-b)-w 0.0168 (m+c)+w 0.0119 p+w 0.0107 (m-c)-
      w 0.0102 (a+m)-w 0.0081 b

def lunarPoint (a : Law) (south : Bool) : Place t :=
  ⟨sample a (time t)+const (if south then 180 else 0),const 0,const 0⟩

theorem opposite_rate (a : Law) :
    (lunarPoint (t := t) a true).longitude.rate = (lunarPoint (t := t) a false).longitude.rate :=
  rfl

structure Periodic where
  phaseSteps : ℝ
  frequency : ℝ
  amplitude : ℝ
  rc : ℝ
  rs : ℝ

def Periodic.argument (a : Periodic) :=
  k (a.phaseSteps*Real.pi/512)+k a.frequency*T
def Periodic.wave (a : Periodic) := k a.amplitude*sine a.argument

structure Delaunay where
  i : ℝ
  j : ℝ
  m : ℝ
  n : ℝ
  amplitude : ℝ
  radius : ℝ

def Delaunay.argument (a : Delaunay) :=
  k (rad/3600)*(
    k a.i*poly T [1072260.75173,1602961601.10551,-6.82614,0.006595,-3.184e-5]+
    k a.j*poly T [1287104.68961,129596581.064,-0.549465,0.00012714,-1.1229e-5]+
    k a.m*poly T [485868.00745,1717915923.01278,31.41676,0.051651,-0.0002447]+
    k a.n*poly T [335779.5599,1739527262.99716,-13.20534,-0.001021,4.17e-6])

def Delaunay.factor (a : Delaunay) :=
  let e := poly T [1,-0.002516,-0.0000074]
  if a.j = 0 then k 1 else if |a.j| = 1 then e else e*e

structure Lunar where
  planetary : List Periodic
  distancePert : List Periodic
  latitudePert : List Periodic
  longitudeRange : List Delaunay
  latitude : List Delaunay

def Lunar.range (a : Lunar) :=
  let planet := Law.sum a.planetary fun p =>
    k p.rc*sine p.argument+k p.rs*cosine p.argument
  let main := Law.sum a.longitudeRange fun p => k p.radius*p.factor*cosine p.argument
  k (1/au)*(k 385000.509722820+k (1/1000)*(planet+main+Law.sum a.distancePert Periodic.wave))

def Lunar.longitude (a : Lunar) :=
  let mean := poly T [785939.85046,1732564372.20913,-5.7409052,0.00668364,-5.5547e-5,-3.83e-8]
  let main := Law.sum a.longitudeRange fun p => k p.amplitude*p.factor*sine p.argument
  k (1/3600)*mean+k 1e-6*(Law.sum a.planetary Periodic.wave+main)

def Lunar.place (a : Lunar) (apparent : Bool) : Place t :=
  let delay := if apparent then k light*a.range else k 0
  let retard := fun x : Law => x-delay*x.D
  let main := Law.sum a.latitude fun p => k p.amplitude*p.factor*sine (retard p.argument)
  let lat := k 1e-6*(Law.sum a.latitudePert Periodic.wave+main)
  ⟨sample (retard a.longitude) (time t),sample lat (time t),sample a.range (time t)⟩

theorem lunar_regular (a : Lunar) (apparent : Bool) :
    (a.place (t := t) apparent).regular := ⟨trivial,trivial,trivial⟩

/-- Only one sin/cos pair is needed for all three orders. -/
theorem wave_acceleration (a p : Law) (s : ℝ) :
    (Law.times a (sine p)).D.D.eval s =
      (a.D.D.eval s-a.eval s*(p.D.eval s)^2)*Real.sin (p.eval s)+
      (2*a.D.eval s*p.D.eval s+a.eval s*p.D.D.eval s)*Real.cos (p.eval s) := by
  simp only [Law.D,Law.eval]
  ring

theorem delayed_rate (l d : Law) (s : ℝ) :
    (l-d*l.D).D.eval s =
    (1-d.D.eval s)*l.D.eval s-d.eval s*l.D.D.eval s := by
  change l.D.eval s+(0*(d.eval s*l.D.eval s)+ -1*(d.D.eval s*l.D.eval s+
    d.eval s*l.D.D.eval s)) = _
  ring

end Celestine.Analytic
