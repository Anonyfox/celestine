import Principles.Reception
import Principles.Resolved
import Principles.LunarAxes
import Principles.Phenomena

/-! Composition from the resolved physical system to observed
    directions. Inertial positions are equatorial GCRS, not legacy
    ecliptic seeds. In this model Earth is the receiving centre.
    All six lunar points are directions with no physical range. -/
noncomputable section
namespace Principles

structure Sky (ι : Type) where
  model : Resolved.Model ι
  world : Resolved.World ι
  earth : ι
  id : Physical → ι
  sun : id .sun = model.sun
  distinct : Function.Injective id
  external : ∀ i, id i ≠ earth
  segment : ∀ i, Reception.Segment (fun t => world.orbit t (id i)) model.c

namespace Sky
open Optics DateFrame Direction
variable {ι : Type} (x : Sky ι)

def earthState (u : ℝ) := x.world.orbit u x.earth
def light (b : Physical) := (x.segment b).light x.earthState

def solarRay (u : ℝ) : State :=
  let p := x.world.orbit u x.model.sun
  ⟨(x.earthState u).p-p.p,(x.earthState u).v-p.v⟩

def bending (b : Physical) :=
  if b = .sun then none else some (2*x.model.mass x.model.sun/x.model.c^2)

def moon (u : ℝ) : State :=
  let p := x.world.orbit u (x.id .moon)
  ⟨p.p-(x.earthState u).p,p.v-(x.earthState u).v⟩

def μ := x.model.mass x.earth + x.model.mass (x.id .moon)

variable [Fintype ι] [DecidableEq ι]

def beta (u : ℝ) : State :=
  ⟨scaled (1/x.model.c) (x.earthState u).v,
    scaled (1/x.model.c) (Resolved.acceleration x.model x.world u x.earth)⟩

def ray (b : Physical) (truth : Bool) :=
  observed (x.light b) (x.bending b) x.solarRay x.beta (ecliptic truth)

def range (b : Physical) (t : ℝ) := length ((x.light b).line (Law.tdb.atDay t))

def position (b : Physical) (truth speed : Bool) (t : ℝ) :=
  read (x.ray b truth t) (x.range b t) speed

/-- Conditions concern physical inputs only. There is no assumption
    about differentiability of any reported angle or speed. -/
structure Visible (b : Physical) (t : ℝ) : Prop where
  solution : Resolved.Solves x.model x.world (Law.tdb.atDay t)
  history : (x.segment b).ready x.earthState (Law.tdb.atDay t)
  range : 0 < x.range b t
  receiver : length (x.beta (Law.tdb.atDay t)).p < 1
  conjunction : clear (x.bending b) ((x.light b).line (Law.tdb.atDay t))
    (x.solarRay (Law.tdb.atDay t)).p

variable {x} {b : Physical} {t : ℝ}

theorem connect (h : x.Visible b t) :
    Regular (x.light b) (x.bending b) x.solarRay x.beta (Law.tdb.atDay t) := by
  have act := (x.segment b).actual h.history
  have d := h.solution
  have p := d.position x.earth
  refine ⟨h.range,act.2.2.2,act.2.2.1,p,p.diff (d.position x.model.sun),
    Lunar.constant (d.velocity x.earth) _,h.receiver,h.conjunction⟩

theorem physical (h : x.Visible b t) (truth : Bool) :
    tracks (x.ray b truth) t ∧ 0 < length (x.ray b truth t).p :=
  chain (connect h) (ecliptic truth)

theorem speed (h : x.Visible b t) (truth : Bool)
    (regular : 0 < plan (x.ray b truth t).p (x.ray b truth t).p) :
    HasDerivAt (fun u => degrees (lift (x.ray b truth t).p (x.ray b truth u).p))
      (x.position b truth true t).speed t :=
  Direction.speed (physical h truth).1 regular _

theorem distance (h : x.Visible b t) :
    let l := x.light b
    let u := Law.tdb.atDay t
    let v := scaled (Law.tdb.slope t) (l.velocity u)
    HasDerivAt (x.range b) (dot (l.line u) v/x.range b t) t := by
  intro l u v
  have d := connect h
  have a : tracks (geometric l) u := l.line_rate u d.range d.speed d.emit d.receive
  exact length_rate (fun t => l.line (Law.tdb.atDay t)) _ _ (reparameterize (c := Law.tdb) a) d.range

/-- Keep the measured range while pointing along the apparent ray. -/
def vector (x : Sky ι) (b : Physical) (truth : Bool) (t : ℝ) :=
  scaled (x.range b t) (unit (x.ray b truth t).p)

theorem spherical (h : x.Visible b t) (truth : Bool) :
    let p := (x.ray b truth t).p
    sphere (x.range b t) (longitude p) (latitude p) = x.vector b truth t ∧
    length (x.vector b truth t) = x.range b t := by
  intro p
  have pos : 0 < length p := (physical h truth).2
  have eq : sphere (x.range b t) (longitude p) (latitude p) = x.vector b truth t := by
    have split (a r l b : ℝ) : scaled a (sphere r l b) = sphere (a*r) l b := by
      funext i; fin_cases i <;> simp [sphere,scaled,mul_assoc]
    have scaled_eq := split (x.range b t/length p) (length p) (longitude p) (latitude p)
    rw [recover,div_mul_cancel₀ _ pos.ne'] at scaled_eq
    rw [← scaled_eq]
    change scaled _ p = scaled _ (unit p)
    funext j; simp only [unit,scaled]; ring
  exact ⟨eq,eq ▸ length_sphere _ _ _ h.range.le⟩

variable (x)
def lunarAcceleration (u : ℝ) :=
  Resolved.acceleration x.model x.world u (x.id .moon) -
    Resolved.acceleration x.model x.world u x.earth

def angularMomentum (u : ℝ) := Lunar.plane (x.moon u) (x.lunarAcceleration u)
def apsis (u : ℝ) := Lunar.apsis x.μ (x.moon u) (x.lunarAcceleration u)
def rotate (r : ℝ → State) (truth : Bool) (t : ℝ) :=
  (ecliptic truth).apply t (retime r Law.tdb t)
def ascending (truth : Bool) (t : ℝ) := Lunar.north (rotate x.angularMomentum truth t)
def apogee (truth : Bool) := rotate x.apsis truth

theorem orbit (h : Resolved.Solves x.model x.world (Law.tdb.atDay t)) (truth : Bool) :
    tracks (x.ascending truth) t ∧ tracks (x.apogee truth) t := by
  have rel := Resolved.relative x.model x.world h (x.id .moon) x.earth
  have p : tracks x.moon (Law.tdb.atDay t) := rel.1
  have v : Tangent (fun u => (x.moon u).v) (x.lunarAcceleration (Law.tdb.atDay t))
      (Law.tdb.atDay t) := rel.2
  have e := Lunar.elements (a := x.lunarAcceleration) x.μ p v
    (h.separate _ _ (x.external .moon))
  have rot (r : ℝ → State) (d : tracks r (Law.tdb.atDay t)) :
      tracks (rotate r truth) t := (ecliptic truth).rate (reparameterize (c := Law.tdb) d)
  exact ⟨(Lunar.nodes (rot x.angularMomentum e.1)).1,rot x.apsis e.2⟩

end Sky
end Principles
