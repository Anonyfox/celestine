import Celestine.LunarLaws
import Celestine.SmallOrbits
import Celestine.Joins

/-! Composition from decoded coefficient sets to all public places.
    The path is the local extension chosen at the query TT epoch. -/
noncomputable section
namespace Celestine.Analytic
open Curve
variable {t : ℝ}

inductive Body where
  | sun | moon | mercury | venus | mars | jupiter | saturn | uranus | neptune | pluto
  | chiron | ceres | pallas | juno | vesta
  | north | south | trueNorth | trueSouth | lilith | trueLilith

structure PackedOrbit where
  high : Orbit
  full : Orbit

def PackedOrbit.select (p : PackedOrbit) (jd : ℝ) :=
  if |tau.eval jd| ≤ 0.201 then p.high else p.full

structure Tables where
  earth : Spherical
  solarL : Orders
  solarB : Orders
  moon : Lunar
  mercury : Spherical
  venus : PackedOrbit
  mars : PackedOrbit
  jupiter : Orbit
  jupiterOuter : Spherical
  saturn : Orbit
  saturnOuter : PackedOrbit
  uranus : Spherical
  neptune : Orbit
  neptuneOuter : Spherical
  earthState : PackedOrbit
  solarDisplacement : Orbit
  pluto : Pluto
  chiron : Minor
  ceres : Minor
  pallas : Minor
  juno : Minor
  vesta : Minor

def meanPlace (a : Tables) (t : ℝ) (body : Body) : Place t :=
  let now := time t
  let earth := a.earth.atDay now
  let observer := (a.earthState.select t).law t
  let sun := some (a.solarDisplacement.law t)
  let direct := fun (o : PackedOrbit) s => barycentric observer (o.select t) s false now
  let giant := fun o q => transition (align q) (barycentric observer o sun true now)
  match body with
  | .sun => solar ((Spherical.mk a.solarL a.solarB a.earth.r).atDay now)
  | .moon => a.moon.place true
  | .mercury => traditional a.mercury earth false (-0.08066031/3600)
  | .venus => direct a.venus none
  | .mars => direct a.mars none
  | .jupiter => giant a.jupiter (traditional a.jupiterOuter earth true 0)
  | .saturn => giant a.saturn (direct a.saturnOuter sun)
  | .uranus => traditional a.uranus earth false 0
  | .neptune => transition (traditional a.neptuneOuter earth false 0)
      (barycentric observer a.neptune none false now)
  | .pluto => plutoPlace a.pluto earth
  | .chiron => minorPlace a.chiron earth
  | .ceres => minorPlace a.ceres earth
  | .pallas => minorPlace a.pallas earth
  | .juno => minorPlace a.juno earth
  | .vesta => minorPlace a.vesta earth
  | .north => lunarPoint meanNode false
  | .south => lunarPoint meanNode true
  | .trueNorth => lunarPoint (pointSeries false) false
  | .trueSouth => lunarPoint (pointSeries false) true
  | .lilith => lunarPoint meanApogee false
  | .trueLilith => lunarPoint (pointSeries true) false

def getPosition (a : Tables) (t : ℝ) (b : Body) (truth speeds : Bool) :=
  publish speeds (frame truth (meanPlace a t b))

theorem catalogue_rate (a : Tables) (b : Body) (truth : Bool)
    (h : (meanPlace a t b).regular) :
    let p := frame truth (meanPlace a t b)
    let r := getPosition a t b truth true
    0 ≤ r.longitude ∧ r.longitude < 360 ∧
    r.longitude = p.longitude.liftAt t ∧
    HasDerivAt p.longitude.liftAt r.longitudeSpeed t ∧
    HasDerivAt p.latitude.path p.latitude.rate t ∧
    HasDerivAt p.distance.path p.distance.rate t ∧
    (r.retrograde = true ↔ r.longitudeSpeed < 0) := by
  apply published
  cases truth
  · exact h
  · exact ⟨⟨h.1,by repeat' constructor⟩,h.2⟩

theorem point_rate (a : Tables) (b : Body) (truth : Bool)
    (isPoint : b ∈ [Body.north,.south,.trueNorth,.trueSouth,.lilith,.trueLilith,.moon]) :
    HasDerivAt (frame truth (meanPlace a t b)).longitude.liftAt
      (getPosition a t b truth true).longitudeSpeed t := by
  have reg : (meanPlace a t b).regular := by
    simp only [List.mem_cons,List.not_mem_nil,or_false] at isPoint
    rcases isPoint with rfl|rfl|rfl|rfl|rfl|rfl|rfl
    all_goals repeat' constructor
  exact (catalogue_rate a b truth reg).2.2.2.1

theorem switch_invariant (a : Tables) (b : Body) (truth : Bool) :
    let p := getPosition a t b truth false
    let q := getPosition a t b truth true
    p.longitude = q.longitude ∧ p.latitude = q.latitude ∧ p.distance = q.distance ∧
    p.longitudeSpeed = 0 ∧ p.retrograde = false := same_position _

end Celestine.Analytic
