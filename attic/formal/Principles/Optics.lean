import Principles.DateFrame
import Principles.Aberration

/-! Geometric retarded position, first-order finite-distance monopole
    bending (ERFA ld, outside the occulted direction) and exact boost.
    The direction is scale free. Retain the geometric range separately.
    Positions AU, speeds AU/TDB day until the final TT reparametrization. -/
noncomputable section
namespace Principles.Optics
open Real DateFrame

def unit (p : Vec) := scaled (1/length p) p

theorem unit_norm (p : Vec) (pos : 0 < length p) : length (unit p) = 1 := by
  have sq : length (unit p)^2 = 1 := by
    have eq : dot (unit p) (unit p) = (1/length p)^2*dot p p := by
      simp only [dot,unit,scaled,Finset.mul_sum]
      apply Finset.sum_congr rfl
      intro i _; ring
    rw [length_sq,eq,← length_sq]; field_simp
  nlinarith [show 0 ≤ length (unit p) from sqrt_nonneg _]

def unitRate (p v : Vec) :=
  scaled (-(dot p v/length p)/length p^2) p + scaled (1/length p) v

theorem unit_rate {p : ℝ → Vec} {v : Vec} {t : ℝ} (dp : Tangent p v t)
    (pos : 0 < length (p t)) : Tangent (fun u => unit (p u)) (unitRate (p t) v) t := by
  have h : HasDerivAt (fun u => 1/length (p u)) (-(dot (p t) v/length (p t))/length (p t)^2) t := by
    convert (hasDerivAt_const t (1:ℝ)).div (length_rate _ _ _ dp pos) pos.ne' using 1
    ring
  exact dp.mul h

/-- p, e, q point observer→target, Sun→observer, Sun→target.
    k = 2 GM_sun/c² in AU. No arbitrary cap at conjunction. -/
def divisor (e q : Vec) := length e*(length q*length e + dot q e)
def bend (k : ℝ) (p e q : Vec) :=
  p + scaled (k/divisor e q) (cross p (cross e q))

theorem normalized (k : ℝ) (p e q : Vec)
    (ep : 0 < length e) (qp : 0 < length q) (pp : 0 < length p)
    (sep : 0 < divisor e q) :
    scaled (1/length p) (bend k p e q) =
      unit p + scaled (k/(length e*(1+dot (unit q) (unit e))))
        (cross (unit p) (cross (unit e) (unit q))) := by
  have norm : dot (unit q) (unit e) = dot q e/(length q*length e) := by
    simp [unit,scaled,dot,Fin.sum_univ_three]; ring
  rw [norm]
  unfold divisor at sep
  have s := pos_of_mul_pos_right sep ep.le
  have fac : k/(length e*(1+dot q e/(length q*length e))) =
      k/divisor e q*(length e*length q) := by
    unfold divisor
    rw [one_add_div (by positivity : length q*length e ≠ 0)]
    field_simp
  have prod (a b : ℝ) (x y : Vec) :
      cross (scaled a x) (scaled b y) = scaled (a*b) (cross x y) := by
    funext j; fin_cases j <;> simp [cross,scaled,area] <;> ring
  rw [fac]
  unfold unit
  rw [prod,prod]
  funext j
  simp only [bend,scaled,Pi.add_apply]
  field_simp

theorem nonzero (k : ℝ) (p e q : Vec) (hp : 0 < length p) :
    0 < length (bend k p e q) := by
  have a : dot p (bend k p e q) = length p^2 := by
    rw [length_sq]
    have eq : dot p (bend k p e q) = dot p p + k/divisor e q*dot p (cross p (cross e q)) := by
      simp [bend,scaled,dot,mul_add,Finset.sum_add_distrib,Finset.mul_sum,mul_left_comm]
    rw [eq,normal_left]; ring
  have le := (le_abs_self _).trans (cauchy p (bend k p e q))
  rw [a] at le
  exact pos_of_mul_pos_right ((sq_pos_of_pos hp).trans_le le) hp.le

def divisorRate (e a q b : Vec) :=
  let r := length e
  let d := length q
  let dr := dot e a/r
  let dd := dot q b/d
  dr*(d*r+dot q e)+r*(dd*r+d*dr+(dot b e+dot q a))

def bendRate (k : ℝ) (p v e a q b : Vec) :=
  v + (scaled (-(k*divisorRate e a q b)/divisor e q^2) (cross p (cross e q)) +
    scaled (k/divisor e q) (cross v (cross e q)+cross p (cross a q+cross e b)))

theorem bent {p e q : ℝ → Vec} {v a b : Vec} {t : ℝ} (k : ℝ) (dp : Tangent p v t)
    (de : Tangent e a t) (dq : Tangent q b t) (ep : 0 < length (e t))
    (qp : 0 < length (q t)) (sep : 0 < divisor (e t) (q t)) :
    Tangent (fun u => bend k (p u) (e u) (q u))
      (bendRate k (p t) v (e t) a (q t) b) t := by
  have dr := length_rate _ _ _ de ep
  have dd := length_rate _ _ _ dq qp
  have den : HasDerivAt (fun u => divisor (e u) (q u))
      (divisorRate (e t) a (q t) b) t :=
    dr.mul ((dd.mul dr).add (scalar_rate dq de))
  have df : HasDerivAt (fun u => k/divisor (e u) (q u))
      (-(k*divisorRate (e t) a (q t) b)/divisor (e t) (q t)^2) t := by
    convert (hasDerivAt_const t k).div den sep.ne' using 1; ring
  exact dp.sum ((dp.exterior (de.exterior dq)).mul df)

/-- Use the very same geometric retarded ray for the angle and
    the range. Solar self-deflection is excluded by construction. -/
def deflect (k : Option ℝ) (p e : State) : State :=
  match k with
  | none => p
  | some w => ⟨bend w p.p e.p (p.p+e.p),bendRate w p.p p.v e.p e.v (p.p+e.p) (p.v+e.v)⟩

def clear (k : Option ℝ) (p e : Vec) :=
  ∀ w, k = some w → 0 < length e ∧ 0 < length (p+e) ∧ 0 < divisor e (p+e)

def tracks (r : ℝ → State) (t : ℝ) := Tangent (fun u => (r u).p) (r t).v t

theorem deflection {p e : ℝ → State} {t : ℝ} (k : Option ℝ)
    (hp : tracks p t) (he : tracks e t) (ok : clear k (p t).p (e t).p)
    (pos : 0 < length (p t).p) :
    tracks (fun u => deflect k (p u) (e u)) t ∧ 0 < length (deflect k (p t) (e t)).p := by
  cases k with
  | none => exact ⟨hp,pos⟩
  | some w =>
    obtain ⟨a,b,c⟩ := ok w rfl
    exact ⟨bent w hp he (Tangent.sum hp he) a b c,nonzero _ _ _ _ pos⟩

def boost (p b : State) : State := ⟨Boost.ray p.p b.p,Boost.motion p.p p.v b.p b.v⟩
def geometric (l : Light) (u : ℝ) : State := ⟨l.line u,l.velocity u⟩
def retime (r : ℝ → State) (c : Law) (t : ℝ) : State :=
  let p := r (c.atDay t)
  ⟨p.p, scaled (c.slope t) p.v⟩

theorem reparameterize {r : ℝ → State} {c : Law} {t : ℝ} (h : tracks r (c.atDay t)) :
    tracks (retime r c) t := by
  intro i
  convert (h i).comp t (c.proof t) using 1
  simp only [retime,scaled,mul_comm]

def observed (l : Light) (k : Option ℝ) (e b : ℝ → State) (r : Rotation) (t : ℝ) :=
  r.apply t (retime (fun u => boost (deflect k (geometric l u) (e u)) (b u)) Law.tdb t)

structure Regular (l : Light) (k : Option ℝ) (e b : ℝ → State) (u : ℝ) : Prop where
  range : 0 < length (l.line u)
  speed : length (l.emission u).v < l.c
  emit : tracks l.target (u-l.delay u)
  receive : tracks l.observer u
  solar : tracks e u
  planet : tracks b u
  slow : length (b u).p < 1
  openRay : clear k (l.line u) (e u).p

theorem chain {l : Light} {k : Option ℝ} {e b : ℝ → State} {t : ℝ}
    (reg : Regular l k e b (Law.tdb.atDay t)) (r : Rotation) :
    tracks (observed l k e b r) t ∧ 0 < length (observed l k e b r t).p := by
  let u := Law.tdb.atDay t
  have dg : tracks (geometric l) u := l.line_rate u reg.range reg.speed reg.emit reg.receive
  obtain ⟨dp,pos⟩ := deflection k dg reg.solar reg.openRay reg.range
  have h : tracks (fun x => boost (deflect k (geometric l x) (e x)) (b x)) u :=
    Boost.rate dp reg.planet pos reg.slow
  have len := Boost.distance _ _ pos reg.slow
  refine ⟨r.rate (reparameterize (c := Law.tdb) (t := t) h),?_⟩
  change 0 < length (r.turn t (Boost.ray (deflect k (geometric l u) (e u)).p (b u).p))
  rw [r.range,len.1]; exact len.2

end Principles.Optics
