import Principles.PublicSky

/-! The boundary of the real-valued API. External angles in degrees,
    ranges in AU, TT and UT1 offsets in days from J2000. -/
noncomputable section
namespace Principles
open Direction DateFrame Real

local instance : BEq Body := ⟨fun a b => decide (a = b)⟩
local instance : LawfulBEq Body where
  eq_of_beq := by intro a b; exact of_decide_eq_true
  rfl := by intro a; exact decide_eq_true rfl

namespace Body
def tag : Body → String
  | .inl .sun => "Sun"
  | .inl .moon => "Moon"
  | .inl .mercury => "Mercury"
  | .inl .venus => "Venus"
  | .inl .mars => "Mars"
  | .inl .jupiter => "Jupiter"
  | .inl .saturn => "Saturn"
  | .inl .uranus => "Uranus"
  | .inl .neptune => "Neptune"
  | .inl .pluto => "Pluto"
  | .inl .chiron => "Chiron"
  | .inl .ceres => "Ceres"
  | .inl .pallas => "Pallas"
  | .inl .juno => "Juno"
  | .inl .vesta => "Vesta"
  | .inr .north => "NorthNode"
  | .inr .south => "SouthNode"
  | .inr .trueNorth => "TrueNorthNode"
  | .inr .trueSouth => "TrueSouthNode"
  | .inr .lilith => "Lilith"
  | .inr .trueLilith => "TrueLilith"

def defaults : List Body :=
  [.inl .sun,.inl .moon,.inl .mercury,.inl .venus,.inl .mars,.inl .jupiter,.inl .saturn,
   .inl .uranus,.inl .neptune,.inl .pluto,.inr .north,.inr .south,.inr .lilith,
   .inl .chiron,.inl .ceres,.inl .pallas,.inl .juno,.inl .vesta]

def all := defaults ++ [.inr .trueNorth,.inr .trueSouth,.inr .trueLilith]

theorem complete : (∀ b : Body, b ∈ all) ∧ (all.map tag).Nodup ∧ defaults.length = 18 := by
  refine ⟨?_,by decide +kernel⟩
  rintro (a|a) <;> cases a <;> decide +kernel

theorem distinct : Function.Injective tag := by
  intro a b eq
  exact List.inj_on_of_nodup_map complete.2.1 (complete.1 a) (complete.1 b) eq
end Body

namespace Direction

def radians (x : ℝ) := x*π/180

theorem convert (x : ℝ) : radians (degrees x) = x := by
  unfold degrees radians
  field_simp

theorem latitude_range (p : Vec) : |degrees (latitude p)| ≤ 90 := by
  have h : |latitude p| ≤ π/2 := Complex.abs_arg_le_pi_div_two_iff.mpr (norm_nonneg _)
  rw [degrees,abs_div,abs_mul,abs_of_pos pi_pos,abs_of_pos (by norm_num : (0:ℝ) < 180),
    div_le_iff₀ pi_pos]
  linarith

def Place.vector (p : Place) := sphere p.distance (radians p.lon) (radians p.lat)
def Place.equatorial (p : Place) (ε : ℝ) := x (radians ε) p.vector

theorem equatorial_range (p : Place) (ε : ℝ) (ok : 0 ≤ p.distance) :
    length (p.equatorial ε) = p.distance := by
  have e (q : Vec) : length (x (radians ε) q) = length q := by simp only [length,x_dot]
  exact (e _).trans (length_sphere _ _ _ ok)

def phaseOf (m s : Place) := Phenomena.phase m.vector s.vector

theorem angular_inputs (t : ℝ) (truth : Bool) :
    HasDerivAt (fun d => degrees ((epsilon truth).atDay d))
      (degrees ((epsilon truth).slope t)) t ∧
    HasDerivAt (fun d => degrees (nutation.atDay d)) (degrees (nutation.slope t)) t :=
  ⟨((((epsilon truth).proof t).mul_const _).div_const _),
   (((nutation.proof t).mul_const _).div_const _)⟩

end Direction

namespace Sky
variable {ι : Type} [Fintype ι] [DecidableEq ι] (s : Sky ι)

/-- Epoch sharing is partial application of the same mathematical map.
    Duplicate keys in the map/object view cannot change their value. -/
def epoch (t : ℝ) (truth := false) (speed := true) := fun b => s.result b truth speed t

def keyed (bs : List Body) (truth speed : Bool) (t : ℝ) (b : Body) :=
  if b ∈ bs then some (s.epoch t truth speed b) else none

theorem by_key (bs : List Body) (truth speed : Bool) (t : ℝ) (b : Body) :
    (s.keyed bs truth speed t b = some (s.result b truth speed t) ↔ b ∈ bs) ∧
    (s.keyed bs truth speed t b = none ↔ b ∉ bs) := by
  by_cases h : b ∈ bs <;> simp [keyed,h,epoch]

theorem domain (b : Body) (truth speed : Bool) (t : ℝ) :
    (s.checked b truth speed t = some (s.result b truth speed t) ↔ s.regular b truth t) ∧
    (s.checked b truth speed t = none ↔ ¬s.regular b truth t) := by
  by_cases h : s.regular b truth t <;> simp [checked,h]

theorem from_position {t : ℝ} {b : Physical} (h : s.Visible b t) (truth speed : Bool) :
    (s.result (.inl b) truth speed t).vector = s.vector b truth t := by
  simp only [result,direction,distanceOf,Direction.read,Place.vector,Direction.convert]
  exact (s.spherical h truth).1

theorem from_phase {t : ℝ} (m : s.Visible .moon t) (a : s.Visible .sun t) (v : Bool) :
    phaseOf (s.result (.inl .moon) false v t) (s.result (.inl .sun) false v t) = s.phase t := by
  rw [phaseOf,s.from_position m,s.from_position a,phase]

def input (o : Site.Observer) (time : Instant) (p : Place) :=
  Site.observe o (Site.theta time.ut time.tt o)
    (p.equatorial (degrees ((epsilon true).atDay time.tt)))

theorem from_site (time : Instant) {b : Physical} (h : s.Visible b time.tt) (o : Site.Observer)
    (v : Bool) : input o time (s.result (.inl b) true v time.tt) = s.observe b time o := by
  rw [input,Place.equatorial,Direction.convert,s.from_position h,observe]

theorem altitude_range (b : Physical) (time : Instant) (o : Site.Observer) :
    |(s.observe b time o).altitude| ≤ 90 := latitude_range _

def admissible (b : Physical) (time : Instant) (o : Option Site.Observer) : Prop :=
  s.Visible b time.tt ∧ ∀ site, o = some site →
    Site.valid site (Site.theta time.ut time.tt site)
      (x ((epsilon true).atDay time.tt) (s.vector b true time.tt))

def measured (b : Physical) (time : Instant) (o : Option Site.Observer) :=
  match o with
  | none => s.range b time.tt
  | some site => (s.observe b time site).distance

theorem measure {b : Physical} {time : Instant} {o : Option Site.Observer}
    (h : s.admissible b time o) : length (s.line b time o) = s.measured b time o := by
  cases o with
  | none => exact (s.spherical h.1 false).2
  | some o => exact (Site.geometry _ _ _ (h.2 o rfl)).1

theorem distances {b c : Physical} {time : Instant} {o : Option Site.Observer}
    (a : s.admissible b time o) (d : s.admissible c time o) :
    (s.pair b c time o).firstDistance = s.measured b time o ∧
    (s.pair b c time o).secondDistance = s.measured c time o :=
  ⟨s.measure a,s.measure d⟩

end Sky
end Principles
