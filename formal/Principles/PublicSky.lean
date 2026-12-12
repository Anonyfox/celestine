import Principles.ApparentPlace
import Celestine.LunarLaws

/-! Public real equations. The only imported lunar model here is the
    compact named node/apside convention. Osculating elements are
    obtained independently from the world state. No ephemeris fits. -/
noncomputable section
namespace Principles
open DateFrame Direction Optics

inductive Point where
  | north | south | trueNorth | trueSouth | lilith | trueLilith
  deriving DecidableEq, Repr

abbrev Body := Sum Physical Point

/-- Bridge the pre-existing convention (absolute TT JD, degrees)
    to offset TT days and radians. Reuse its analytic derivative. -/
def named (apsis : Bool) : Law :=
  let q := Celestine.Analytic.pointSeries apsis
  Law.degrees ⟨fun d => q.eval (d+2451545),fun d => q.D.eval (d+2451545),by
    intro t
    simpa using (q.correct (t+2451545)).comp t ((hasDerivAt_id' t).add_const 2451545),by
    apply continuous_iff_continuousAt.mpr
    intro t
    exact ((q.D.correct (t+2451545)).comp t ((hasDerivAt_id' t).add_const 2451545)).continuousAt⟩

def Point.angle : Point → Law
  | .north => meanNode
  | .south => meanNode + Law.fixed Real.pi
  | .trueNorth => named false
  | .trueSouth => named false + Law.fixed Real.pi
  | .lilith => meanApogee
  | .trueLilith => named true

def Point.ray (p : Point) (truth : Bool) := Lunar.meanRay (p.angle+longitudeShift truth)

theorem Point.path (p : Point) (truth : Bool) (t : ℝ) :
    tracks (p.ray truth) t ∧ longitudeRate (p.ray truth t).p (p.ray truth t).v =
      p.angle.slope t+(longitudeShift truth).slope t := Lunar.mean_motion ..

theorem Point.plane (p : Point) (truth : Bool) (t : ℝ) :
    let r := (p.ray truth t).p
    plan r r = 1 ∧ latitude r = 0 := by
  let a := (p.angle+longitudeShift truth).atDay t
  change plan (z a ![1,0,0]) (z a ![1,0,0]) = 1 ∧ latitude (z a ![1,0,0]) = 0
  constructor
  · simp [plan,z,← sq,Real.cos_sq_add_sin_sq]
  · have zero : z a ![1,0,0] 2 = 0 := rfl
    unfold latitude
    rw [zero]
    exact Complex.arg_ofReal_of_nonneg (norm_nonneg _)

theorem opposite (t : ℝ) (truth : Bool) (p : Point)
    (north : p = .north ∨ p = .trueNorth) :
    let q := if p = .north then Point.south else Point.trueSouth
    q.angle.atDay t = p.angle.atDay t+Real.pi ∧
    longitudeRate (q.ray truth t).p (q.ray truth t).v =
      longitudeRate (p.ray truth t).p (p.ray truth t).v := by
  intro q
  rw [(q.path truth t).2,(p.path truth t).2]
  suffices q.angle.atDay t = p.angle.atDay t+Real.pi ∧ q.angle.slope t = p.angle.slope t from
    ⟨this.1,by rw [this.2]⟩
  rcases north with rfl|rfl
  · exact ⟨rfl,add_zero _⟩
  · exact ⟨rfl,add_zero _⟩

namespace Sky
variable {ι : Type} [Fintype ι] [DecidableEq ι] (x : Sky ι)

def direction (b : Body) (truth : Bool) :=
  match b with
  | .inl id => x.ray id truth
  | .inr p => p.ray truth

def distanceOf (b : Body) (t : ℝ) :=
  match b with
  | .inl id => x.range id t
  | .inr _ => 0

def result (b : Body) (truth speed : Bool) (t : ℝ) :=
  read (x.direction b truth t) (x.distanceOf b t) speed

def regular (b : Body) (truth : Bool) (t : ℝ) : Prop :=
  match b with
  | .inl id => x.Visible id t ∧ 0 < plan (x.ray id truth t).p (x.ray id truth t).p
  | .inr _ => True

/-- At a pole the requested longitude has no unique value. -/
def checked (b : Body) (truth speed : Bool) (t : ℝ) : Option Place := by
  classical
  exact if x.regular b truth t then some (x.result b truth speed t) else none

theorem catalogue (b : Body) (truth : Bool) (t : ℝ) (ok : x.regular b truth t) :
    let p := x.direction b truth
    let r := x.result b truth true t
    HasDerivAt (fun u => degrees (lift (p t).p (p u).p)) r.speed t ∧
    (r.retrograde = true ↔ area (p t).p (p t).v < 0) ∧
    0 ≤ r.lon ∧ r.lon < 360 := by
  intro p r
  have data : tracks p t ∧ 0 < plan (p t).p (p t).p := by
    cases b with
    | inl i =>
      obtain ⟨visible,reg⟩ := ok
      exact ⟨(physical visible truth).1,reg⟩
    | inr l =>
      exact ⟨(l.path truth t).1,by
        change 0 < plan (l.ray truth t).p (l.ray truth t).p
        rw [(l.plane truth t).1]; norm_num⟩
  refine ⟨Direction.speed data.1 data.2 _,?_,display _⟩
  exact (stationary (p t) _ true).trans (by simp [data.2])

theorem disabled (b : Body) (truth : Bool) (t : ℝ) :
    x.result b truth false t = { x.result b truth true t with speed := 0, retrograde := false } := by
  simp [result,Direction.read]

def batch (b : List Body) (truth speed : Bool) (t : ℝ) :=
  b.map fun i => x.result i truth speed t

theorem lookup (bs : List Body) (truth speed : Bool) (t : ℝ) (i : ℕ) (h : i < bs.length) :
    (x.batch bs truth speed t)[i]? = some (x.result bs[i] truth speed t) := by
  simp [batch,List.getElem?_eq_getElem h]

def lunarOrbit (t : ℝ) :=
  (degrees (longitude (x.ascending false t).p),degrees (longitude (x.apogee false t).p))

def phase (t : ℝ) :=
  Phenomena.phase (x.vector .moon false t) (x.vector .sun false t)

theorem phase_bounds (t : ℝ) :
    0 ≤ (x.phase t).illumination ∧ (x.phase t).illumination ≤ 1 :=
  let h := Phenomena.bounds (x.vector .moon false t) (x.vector .sun false t)
  ⟨h.2.2.2.2.1,h.2.2.2.2.2.1⟩

/-- Paired UT1 and TT offsets supplied by the Time module. -/
structure Instant where
  ut : ℝ
  tt : ℝ

def observe (b : Physical) (time : Instant) (o : Site.Observer) :=
  Site.observe o (Site.theta time.ut time.tt o)
    (DateFrame.x ((epsilon true).atDay time.tt) (x.vector b true time.tt))

def line (b : Physical) (time : Instant) (o : Option Site.Observer) :=
  match o with
  | none => x.vector b false time.tt
  | some site => (x.observe b time site).vector

def pair (b c : Physical) (time : Instant) (o : Option Site.Observer) :=
  Phenomena.geometry (x.line b time o) (x.line c time o)

theorem pair_limits (b c : Physical) (time : Instant) (o : Option Site.Observer) :
    0 ≤ (x.pair b c time o).separation ∧ (x.pair b c time o).separation ≤ 180 :=
  Phenomena.pair_bounds ..

def altitude (b : Physical) (h : Phenomena.Horizon b) (time : Instant) (o : Site.Observer) :=
  Phenomena.residual h (x.observe b time o)

theorem horizon_event (b : Physical) (h : Phenomena.Horizon b) (time : Instant) (o : Site.Observer) :
    x.altitude b h time o = 0 ↔
      (x.observe b time o).altitude = Phenomena.threshold (x.observe b time o).distance h :=
  sub_eq_zero

end Sky
end Principles
