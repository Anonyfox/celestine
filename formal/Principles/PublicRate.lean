import Principles.RayContinuity
import Principles.Longitude

/-! Regularity of all 21 public speed outputs. These are derivatives of
    local longitude lifts. The displayed value wraps, the rate does not. -/
noncomputable section
namespace Principles.Sky
open Resolved Optics SmoothRay Direction Set

variable {ι : Type} [Fintype ι] [DecidableEq ι] {x : Sky ι} {b : Physical} {t : ℝ}

theorem acceleration_continuous {u : ℝ} (h : Solves x.model x.world u) :
    ContinuousAt (fun v => Resolved.acceleration x.model x.world v x.earth) u :=
  (Flow.linear_motion x.model (x := pack x.world u) h.separate x.earth).continuousAt.comp
    (f := pack x.world) (Flow.components h).continuousAt

def atEmission (x : Sky ι) (b : Physical) (t : ℝ) :=
  let u := Law.tdb.atDay t
  Solves x.model x.world (u-(x.light b).delay u)

theorem smooth (h : x.Visible b t) (past : x.atEmission b t) (truth : Bool) :
    Path (x.ray b truth) t := by
  let l := x.light b
  let u := Law.tdb.atDay t
  have reg := connect h
  have e : ContinuousAt (fun v => (l.target v).v) (u-l.delay u) := by
    have d : ContinuousAt (fun v => (x.world.orbit v (x.id b)).v) (u-l.delay u) :=
      continuousAt_pi.mpr fun i => (past.velocity (x.id b) i).continuousAt
    apply d.congr
    filter_upwards [isOpen_Ioo.mem_nhds ((x.segment b).emission h.history)] with v hv
    exact congrArg (fun z => (x.world.orbit z (x.id b)).v)
      ((x.segment b).unchanged (Ioo_subset_Icc_self hv)).symm
  have v (j : ι) : ContinuousAt (fun z => (x.world.orbit z j).v) u :=
    continuousAt_pi.mpr fun i => (h.solution.velocity j i).continuousAt
  have g := geometry l reg.range reg.speed reg.emit reg.receive e (v x.earth)
  have sun : Path x.solarRay u :=
    ⟨atRay reg.solar,(v x.earth).sub (v x.model.sun)⟩
  have earth : Path x.beta u := ⟨atRay reg.planet,scale continuousAt_const
    (acceleration_continuous (x := x) h.solution)⟩
  have pos := (deflection (x.bending b) (p := geometric l)
    (l.line_rate u reg.range reg.speed reg.emit reg.receive) reg.solar reg.openRay reg.range).2
  exact axes truth (clock Law.tdb (aberration (solar g sun reg.openRay) earth pos reg.slow))

theorem continuous_speed {id : Body} {truth : Bool} (ok : x.regular id truth t)
    (past : ∀ b, id = .inl b → x.atEmission b t) (enabled : Bool) :
    ContinuousAt (fun u => (x.result id truth enabled u).speed) t := by
  cases enabled with
  | false => exact continuousAt_const
  | true =>
    cases id with
    | inr p =>
      change ContinuousAt (fun u => degrees (longitudeRate (p.ray truth u).p (p.ray truth u).v)) t
      simp only [(p.path truth _).2]
      exact ((p.angle.smooth.continuousAt.add (DateFrame.longitudeShift truth).smooth.continuousAt).mul
        continuousAt_const).div_const _
    | inl i =>
      obtain ⟨h,regular⟩ := ok
      have r := smooth h (past i rfl) truth
      have p := continuousAt_pi.mp r.position
      have v := continuousAt_pi.mp r.velocity
      have a := ((p 0).mul (v 1)).sub ((p 1).mul (v 0))
      have d := ((p 0).mul (p 0)).add ((p 1).mul (p 1))
      exact ((a.div d regular.ne').mul continuousAt_const).div_const _

theorem displayed {id : Body} {truth : Bool} (ok : x.regular id truth t) (speed : Bool) :
    let p := x.direction id truth
    ∀ᶠ u in nhds t, degrees (wrap (lift (p t).p (p u).p)) = (x.result id truth speed u).lon := by
  intro p
  have path : tracks p t ∧ 0 < plan (p t).p (p t).p := by
    cases id with
    | inl b => exact ⟨(physical ok.1 truth).1,ok.2⟩
    | inr b => exact ⟨(b.path truth t).1,by
        change 0 < plan (b.ray truth t).p (b.ray truth t).p
        rw [(b.plane truth t).1]; norm_num⟩
  exact (neighbourhood path.1 path.2).mono fun _ e => congrArg degrees e

end Principles.Sky
