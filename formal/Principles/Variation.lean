import Principles.Resolved
import Mathlib.Analysis.ODE.PicardLindelof
import Mathlib.Analysis.SpecialFunctions.Sqrt

/-! Regularity with *all* source and target states allowed to vary.
    In particular, spatial differentiability at fixed orientation
    alone would not justify an initial value solver. -/
noncomputable section
namespace Principles.Variation
open Figure.Field

variable {E : Type} [NormedAddCommGroup E] [NormedSpace ℝ E]
  {x : E} {p q : E → Vec} {k : E → ℝ} {a : E → Axes}

theorem scalar (h : ContDiffAt ℝ 1 p x) (g : ContDiffAt ℝ 1 q x) :
    ContDiffAt ℝ 1 (fun t => dot (p t) (q t)) x :=
  ContDiffAt.sum fun i _ => (contDiffAt_pi.mp h i).mul (contDiffAt_pi.mp g i)

theorem scale (h : ContDiffAt ℝ 1 k x) (g : ContDiffAt ℝ 1 p x) :
    ContDiffAt ℝ 1 (fun t => scaled (k t) (p t)) x :=
  contDiffAt_pi.mpr fun i => h.mul (contDiffAt_pi.mp g i)

theorem exterior (h : ContDiffAt ℝ 1 p x) (g : ContDiffAt ℝ 1 q x) :
    ContDiffAt ℝ 1 (fun t => cross (p t) (q t)) x := by
  have hp := contDiffAt_pi.mp h
  have hq := contDiffAt_pi.mp g
  apply contDiffAt_pi.mpr
  intro i
  fin_cases i <;> simp only [cross,area,Matrix.cons_val_zero,Matrix.cons_val_one,Fin.zero_eta,Fin.mk_one] <;> exact
    ((hp _).mul (hq _)).sub ((hp _).mul (hq _))

theorem radial (h : ContDiffAt ℝ 1 p x) (pos : 0 < length (p x)) :
    ContDiffAt ℝ 1 (fun t => length (p t)) x :=
  (scalar h h).sqrt (by rw [← length_sq]; exact (pow_pos pos 2).ne')

structure Varies (x : E) (p : E → Vec) (f : E → Figure.Field) : Prop where
  value : ContDiffAt ℝ 1 (fun t => (f t).value (p t)) x
  grad : ContDiffAt ℝ 1 (fun t => (f t).grad (p t)) x

namespace Varies
variable {f g : E → Figure.Field}

theorem fixed (x : E) (p : E → Vec) (c : ℝ) : Varies x p (fun _ => const c) :=
  ⟨contDiffAt_const,contDiffAt_const⟩

theorem add (h : Varies x p f) (j : Varies x p g) :
    Varies x p (fun t => f t+g t) := ⟨h.value.add j.value,h.grad.add j.grad⟩

theorem mul (h : Varies x p f) (j : Varies x p g) :
    Varies x p (fun t => f t*g t) :=
  ⟨h.value.mul j.value,contDiffAt_pi.mpr fun i =>
    ((contDiffAt_pi.mp h.grad i).mul j.value).add (h.value.mul (contDiffAt_pi.mp j.grad i))⟩

theorem sub (h : Varies x p f) (j : Varies x p g) :
    Varies x p (fun t => f t-g t) := h.add ((fixed x p (-1)).mul j)

theorem inverse (h : ContDiffAt ℝ 1 p x) (pos : 0 < length (p x)) :
    Varies x p (fun _ => invRadius) := by
  have r := radial h pos
  exact ⟨contDiffAt_const.div r pos.ne',contDiffAt_pi.mpr fun i =>
    (contDiffAt_const.mul (contDiffAt_pi.mp h i)).div (r.pow 3) (pow_pos pos 3).ne'⟩
end Varies

structure Regular (x : E) (p : E → Vec) (a : E → Axes) : Prop where
  point : ContDiffAt ℝ 1 p x
  far : 0 < length (p x)
  X : ContDiffAt ℝ 1 (fun t => (a t).x) x
  Y : ContDiffAt ℝ 1 (fun t => (a t).y) x
  Z : ContDiffAt ℝ 1 (fun t => (a t).z) x

theorem arg (h : ContDiffAt ℝ 1 p x) (pos : 0 < length (p x)) (j : ContDiffAt ℝ 1 q x) (R : ℝ) :
    Varies x p (fun t => argument R (q t)) :=
  let inv := Varies.inverse h pos
  (((Varies.fixed x p R).mul inv).mul inv).mul
    (show Varies x p (fun t => axis (q t)) from ⟨scalar j h,j⟩)

theorem sectoral (h : Regular x p a) (R : ℝ) (m : ℕ) :
    Varies x p (fun t => (sector R (a t) m).1) ∧
    Varies x p (fun t => (sector R (a t) m).2) := by
  induction m with
  | zero => exact ⟨(Varies.fixed _ _ R).mul (Varies.inverse h.point h.far),Varies.fixed _ _ 0⟩
  | succ m ih =>
    have u := arg h.point h.far h.X R
    have v := arg h.point h.far h.Y R
    have k := Varies.fixed x p (2*(m:ℝ)+1)
    exact ⟨k.mul ((u.mul ih.1).sub (v.mul ih.2)),k.mul ((v.mul ih.1).add (u.mul ih.2))⟩

theorem latitudinal (h : Regular x p a) (R : ℝ) (m : ℕ) {u : E → Figure.Field}
    (j : Varies x p u) (d : ℕ) :
    Varies x p (fun t => zonal R (a t).z m (u t) d) := by
  have z := arg h.point h.far h.Z R
  have r := (Varies.fixed x p R).mul (Varies.inverse h.point h.far)
  induction d using Nat.twoStepInduction with
  | zero => exact j
  | one => exact ((Varies.fixed _ _ (2*(m:ℝ)+1)).mul z).mul j
  | more d left right =>
    let n : ℝ := m+d+2
    exact (Varies.fixed _ _ (1/(d+2:ℝ))).mul
      ((((Varies.fixed _ _ (2*n-1)).mul z).mul right).sub
        (((Varies.fixed _ _ (n+m-1)).mul (r.mul r)).mul left))

theorem moments (h : Regular x p a) (R : ℝ) (ms : List Moment) :
    Varies x p (fun t => figure R (a t) ms) := by
  unfold figure
  apply (Varies.fixed x p (1/R)).mul
  induction ms with
  | nil => exact Varies.fixed _ _ 0
  | cons m ms tail =>
    have s := sectoral h R m.m
    have u := ((Varies.fixed x p m.C).mul s.1).add ((Varies.fixed x p m.S).mul s.2)
    exact (latitudinal h R m.m u m.d).add tail

open Optics Figure.Response
variable {r v w : E → Vec}

theorem invPow (n : ℕ) (h : ContDiffAt ℝ 1 k x) (g : ContDiffAt ℝ 1 p x)
    (pos : 0 < length (p x)) :
    ContDiffAt ℝ 1 (fun t => k t / length (p t)^n) x :=
  h.div ((radial g pos).pow n) (pow_pos pos n).ne'

theorem pn {U T : E → ℝ} (f : ContDiffAt ℝ 1 U x) (g : ContDiffAt ℝ 1 T x)
    (h : ContDiffAt ℝ 1 r x) (pos : 0 < length (r x))
    (u : ContDiffAt ℝ 1 v x) (j : ContDiffAt ℝ 1 w x) (acc : ContDiffAt ℝ 1 p x) :
    ContDiffAt ℝ 1 (fun t => PN.term (U t) (T t) (r t) (v t) (w t) (p t)) x := by
  have d := radial h pos
  have α := ((((((contDiffAt_const (c := (-4:ℝ)) |>.mul f).sub g).add (scalar u u)).add
    (contDiffAt_const (c := (2:ℝ)) |>.mul (scalar j j))).sub
    (contDiffAt_const (c := (4:ℝ)) |>.mul (scalar u j))).sub
    (contDiffAt_const (c := (3/2:ℝ)) |>.mul (((scalar h j).div d pos.ne').pow 2))).sub
    ((scalar h acc).div_const 2)
  apply contDiffAt_pi.mpr
  intro i
  exact (((invPow 3 (contDiffAt_pi.mp h i).neg h pos).mul α).add
    ((invPow 3 ((contDiffAt_const.mul (scalar h u)).sub (contDiffAt_const.mul (scalar h j))) h pos).mul
      ((contDiffAt_pi.mp u i).sub (contDiffAt_pi.mp j i)))).add
      ((contDiffAt_const.mul (contDiffAt_pi.mp acc i)).div d pos.ne')

theorem spin (z : Vec) (K : ℝ) (h : ContDiffAt ℝ 1 p x) (g : ContDiffAt ℝ 1 v x)
    (pos : 0 < length (p x)) :
    ContDiffAt ℝ 1 (fun t => Spin.acceleration K z (p t) (v t)) x := by
  have j : ContDiffAt ℝ 1 (fun t => Spin.precession K z (p t)) x :=
    contDiffAt_pi.mpr fun i => (invPow 3 contDiffAt_const h pos).mul (contDiffAt_const.add
      (invPow 2 ((contDiffAt_const.mul (scalar contDiffAt_const h)).mul (contDiffAt_pi.mp h i)) h pos))
  exact scale contDiffAt_const (exterior j g)

theorem bulge_regular (K lag : ℝ) (hw : ContDiffAt ℝ 1 w x) (hr : ContDiffAt ℝ 1 r x)
    (hv : ContDiffAt ℝ 1 v x) (hp : ContDiffAt ℝ 1 p x)
    (raised : 0 < length (r x)) (far : 0 < length (p x)) :
    ContDiffAt ℝ 1 (fun t => bulge K lag (w t) (r t) (v t) (p t)) x := by
  have ri := radial hr raised
  have d := scalar hp hp
  have u : ContDiffAt ℝ 1 (fun t => unit (r t)) x :=
    scale (contDiffAt_const.div ri raised.ne') hr
  have k := invPow 3 (contDiffAt_const (c := K)) hr raised
  have h := scalar u hp
  have v' : ContDiffAt ℝ 1 (fun t => lagVelocity (w t) (r t) (v t)) x :=
    (exterior hw hr).sub hv
  have du : ContDiffAt ℝ 1 (fun t => unitRate (r t) (lagVelocity (w t) (r t) (v t))) x :=
    (scale (invPow 2 ((scalar hr v').div ri raised.ne').neg hr raised) hr).add
      (scale (contDiffAt_const.div ri raised.ne') v')
  have dh := scalar du hp
  have dk := (contDiffAt_const (c := (-3:ℝ)) |>.mul k).mul (invPow 2 (scalar hr v') hr raised)
  have shape := (contDiffAt_const (c := (5:ℝ)) |>.mul (h.pow 2)).sub d
  have g (i : Fin 3) := (shape.mul (contDiffAt_pi.mp hp i)).sub
    (((contDiffAt_const (c := (2:ℝ)) |>.mul h).mul d).mul (contDiffAt_pi.mp u i))
  have base : ContDiffAt ℝ 1 (fun t => static K (r t) (p t)) x :=
    contDiffAt_pi.mpr fun i => (invPow 7 ((contDiffAt_const.mul k).div_const 2) hp far).mul (g i)
  apply base.add
  apply scale contDiffAt_const
  apply contDiffAt_pi.mpr
  intro i
  exact ((invPow 7 ((contDiffAt_const.mul dk).div_const 2) hp far).mul (g i)).add
    ((invPow 7 ((contDiffAt_const.mul k).div_const 2) hp far).mul
      ((((contDiffAt_const.mul h).mul dh).mul (contDiffAt_pi.mp hp i)).sub
        ((contDiffAt_const.mul d).mul
          ((dh.mul (contDiffAt_pi.mp u i)).add (h.mul (contDiffAt_pi.mp du i))))))

end Principles.Variation
