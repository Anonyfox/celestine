import Principles.Coupled
import Principles.Contracts

/-! Continuity of the analytical rates. Single-time differentiability
    of a ray alone would not exclude a speed jump. -/
noncomputable section
namespace Principles.SmoothRay
open Optics DateFrame Real

variable {p q : ℝ → Vec} {t : ℝ}

theorem scalar (a : ContinuousAt p t) (b : ContinuousAt q t) :
    ContinuousAt (fun u => dot (p u) (q u)) t :=
  by
    have d (i : Fin 3) := (continuousAt_pi.mp a i).mul (continuousAt_pi.mp b i)
    simp only [dot,Fin.sum_univ_three]
    exact ((d 0).add (d 1)).add (d 2)

theorem radial (a : ContinuousAt p t) : ContinuousAt (fun u => length (p u)) t :=
  (scalar a a).sqrt

theorem exterior (a : ContinuousAt p t) (b : ContinuousAt q t) :
    ContinuousAt (fun u => cross (p u) (q u)) t := by
  apply continuousAt_pi.mpr
  intro i
  have hp := continuousAt_pi.mp a
  have hq := continuousAt_pi.mp b
  fin_cases i <;> simp only [cross,area,Matrix.cons_val_zero,Matrix.cons_val_one,
    Fin.zero_eta,Fin.mk_one] <;> exact ((hp _).mul (hq _)).sub ((hp _).mul (hq _))

theorem scale {c : ℝ → ℝ} (a : ContinuousAt c t) (b : ContinuousAt p t) :
    ContinuousAt (fun u => scaled (c u) (p u)) t :=
  continuousAt_pi.mpr fun i => a.mul (continuousAt_pi.mp b i)

structure Path (s : ℝ → State) (t : ℝ) : Prop where
  position : ContinuousAt (fun u => (s u).p) t
  velocity : ContinuousAt (fun u => (s u).v) t

variable {r s : ℝ → State}
theorem atRay (h : tracks r t) : ContinuousAt (fun u => (r u).p) t :=
  continuousAt_pi.mpr fun i => (h i).continuousAt

theorem solar {k : Option ℝ} (a : Path r t) (b : Path s t) (valid : clear k (r t).p (s t).p) :
    Path (fun u => deflect k (r u) (s u)) t := by
  cases k with
  | none => exact a
  | some k =>
    obtain ⟨de,dq,dd⟩ := valid k rfl
    have e := b.position
    have v := b.velocity
    have y := a.position.add e
    have w := a.velocity.add v
    have h := radial e
    have j := radial y
    have d := h.mul ((j.mul h).add (scalar y e))
    have dr := (scalar e v).div h de.ne'
    have dy := (scalar y w).div j dq.ne'
    have rate := (dr.mul ((j.mul h).add (scalar y e))).add
      (h.mul (((dy.mul h).add (j.mul dr)).add ((scalar w e).add (scalar y v))))
    have c := exterior e y
    have g := exterior a.position c
    have factor := (continuousAt_const (y := k)).div d dd.ne'
    exact ⟨a.position.add (scale factor g),
      a.velocity.add ((scale ((continuousAt_const.mul rate).neg.div (d.pow 2)
        (pow_pos dd 2).ne') g).add (scale factor ((exterior a.velocity c).add
          (exterior a.position ((exterior v y).add (exterior e w))))))⟩

theorem aberration (a : Path r t) (b : Path s t) (pos : 0 < length (r t).p)
    (slow : length (s t).p < 1) : Path (fun u => boost (r u) (s u)) t := by
  have p := a.position
  have v := a.velocity
  have w := b.position
  have z := b.velocity
  have g : ContinuousAt (fun u => Boost.g (s u).p) t :=
    (continuousAt_const.sub (scalar w w)).sqrt
  have j : 0 < Boost.g (s t).p := sqrt_pos.mpr (Boost.positive slow)
  have f := (continuousAt_const (y := (1:ℝ))).add g
  have nn : 1+Boost.g (s t).p ≠ 0 := by positivity
  have dg := (scalar w z).neg.div g j.ne'
  have k := (scalar p w).div f nn
  have u := (radial p).add k
  have du := ((scalar p v).div (radial p) pos.ne').add
    ((((scalar v w).add (scalar p z)).sub (k.mul dg)).div f nn)
  exact ⟨(scale g p).add (scale u w),
    (((scale g v).add (scale dg p)).add (scale u z)).add (scale du w)⟩

theorem geometry (l : Light)
    (range : 0 < length (l.line t)) (speed : length (l.emission t).v < l.c)
    (emit : tracks l.target (t-l.delay t)) (receive : tracks l.observer t)
    (e : ContinuousAt (fun u => (l.target u).v) (t-l.delay t))
    (o : ContinuousAt (fun u => (l.observer u).v) t) :
    Path (geometric l) t := by
  have d := (l.delay_rate t range speed emit receive).continuousAt
  have v : ContinuousAt (fun u => (l.emission u).v) t :=
    e.comp (f := fun u => u-l.delay u) (continuousAt_id.sub d)
  have p : ContinuousAt l.line t := continuousAt_pi.mpr fun i =>
    (l.line_rate t range speed emit receive i).continuousAt
  have pos : 0 < l.c*length (l.line t)+dot (l.line t) (l.emission t).v := by
    linarith [(abs_le.mp (cauchy (l.line t) (l.emission t).v)).1,
      mul_lt_mul_of_pos_left speed range]
  have k := (scalar p (v.sub o)).div ((continuousAt_const.mul (radial p)).add (scalar p v)) pos.ne'
  exact ⟨p,continuousAt_pi.mpr fun i =>
    ((continuousAt_pi.mp v i).mul (continuousAt_const.sub k)).sub (continuousAt_pi.mp o i)⟩

theorem clock (a : Law) (h : Path r (a.atDay t)) : Path (retime r a) t :=
  ⟨h.position.comp (f := a.atDay) a.continuous.continuousAt,
    scale a.smooth.continuousAt (h.velocity.comp (f := a.atDay) a.continuous.continuousAt)⟩

def Preserves (f : Rotation) := ∀ {r : ℝ → State} {t : ℝ},
  Path r t → Path (fun u => f.apply u (r u)) t

theorem around_x (a : Law) : Preserves (aroundX a) := by
  intro r t h
  have u := a.continuous.continuousAt (x := t)
  have du := a.smooth.continuousAt (x := t)
  have p0 := continuousAt_pi.mp h.position 0
  have p1 := continuousAt_pi.mp h.position 1
  have p2 := continuousAt_pi.mp h.position 2
  have v0 := continuousAt_pi.mp h.velocity 0
  have v1 := continuousAt_pi.mp h.velocity 1
  have v2 := continuousAt_pi.mp h.velocity 2
  constructor <;> apply continuousAt_pi.mpr <;> intro i <;> fin_cases i <;>
    simp [Rotation.apply,aroundX,x,spinX] <;> fun_prop

theorem around_z (a : Law) : Preserves (aroundZ a) := by
  intro r t h
  have u := a.continuous.continuousAt (x := t)
  have du := a.smooth.continuousAt (x := t)
  have p0 := continuousAt_pi.mp h.position 0
  have p1 := continuousAt_pi.mp h.position 1
  have p2 := continuousAt_pi.mp h.position 2
  have v0 := continuousAt_pi.mp h.velocity 0
  have v1 := continuousAt_pi.mp h.velocity 1
  have v2 := continuousAt_pi.mp h.velocity 2
  constructor <;> apply continuousAt_pi.mpr <;> intro i <;> fin_cases i <;>
    simp [Rotation.apply,aroundZ,z,spinZ] <;> fun_prop

theorem Preserves.seq {a b : Rotation} (x : Preserves a) (y : Preserves b) :
    Preserves (a.followedBy b) := by
  intro r t h
  simpa only [Rotation.apply,Rotation.followedBy,b.add,add_assoc] using y (x h)

theorem axes (truth : Bool) : Preserves (ecliptic truth) :=
  Preserves.seq (Preserves.seq (Preserves.seq (around_z _) (around_x _)) (around_z _)) (around_z _)

end Principles.SmoothRay
