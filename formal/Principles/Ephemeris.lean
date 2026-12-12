import Principles.Determinacy
import Principles.EnclosedFlow
import Principles.Interface
import Principles.PublicRate
import Principles.RateError

/-! The mathematical contract for a continuous physical ephemeris.
    The two solutions may use different local histories or brackets.
    The assumptions refer to the model, epoch and domain of observation.
    No assumption about agreement of the output angles or rates. -/
noncomputable section
namespace Principles.Sky
open Direction Optics Set
variable {ι : Type} [Fintype ι] [DecidableEq ι] {x y : Sky ι}

/-- The extra domain condition for a retarded measurement. -/
def receives (x : Sky ι) (s : Set ℝ) (id : Body) (truth : Bool) (t : ℝ) :=
  x.regular id truth t ∧ ∀ b, id = .inl b →
    Law.tdb.atDay t-(x.light b).delay (Law.tdb.atDay t) ∈ s

theorem certified {s : Set ℝ} (same : Common x y s) (id : Body) (truth : Bool) (t : ℝ)
    (now : Law.tdb.atDay t ∈ s) (left : x.receives s id truth t) (right : y.receives s id truth t) :
    let p := x.direction id truth
    let angleAt := fun u => lift (p t).p (p u).p
    let r := x.result id truth true
    (∀ v, x.result id truth v t = y.result id truth v t) ∧
    (∀ᶠ u in nhds t, degrees (wrap (angleAt u)) = (r u).lon) ∧
    HasDerivAt (fun u => degrees (angleAt u)) (r t).speed t ∧
    ContinuousAt (fun u => (r u).speed) t ∧
    ((r t).retrograde = true ↔ area (p t).p (p t).v < 0) ∧
    0 ≤ (r t).lon ∧ (r t).lon < 360 ∧ |(r t).lat| ≤ 90 := by
  intro p angleAt r
  have h := x.catalogue id truth t left.1
  refine ⟨?_,displayed left.1 true,h.1,continuous_speed left.1 ?_ true,
    h.2.1,h.2.2.1,h.2.2.2,latitude_range _⟩
  · intro v
    apply same.result_eq id truth v t now
    rintro b rfl
    exact ⟨left.1.1,right.1.1,left.2 b rfl,right.2 b rfl⟩
  · intro b eq
    exact same.left _ (left.2 b eq)

/-- The separate geometric Moon query. Ascending node needs an
    inclined orbital plane, apogee needs an eccentric bound orbit,
    and both projected directions must exist. -/
structure Orbital (x : Sky ι) (t : ℝ) : Prop where
  solution : Resolved.Solves x.model x.world (Law.tdb.atDay t)
  mass : 0 < x.μ
  ellipse : length (Lunar.eccentricity x.μ (x.moon (Law.tdb.atDay t))) < 1
  inclined : 0 < plan (x.ascending false t).p (x.ascending false t).p
  eccentric : 0 < plan (x.apogee false t).p (x.apogee false t).p

theorem osculating {t : ℝ} (ok : x.Orbital t) :
    let n := x.ascending false
    let a := x.apogee false
    let r := x.lunarOrbit
    0 < (cross (DateFrame.mean.turn t (Lunar.momentum (x.moon (Law.tdb.atDay t)))) (n t).p) 2 ∧
    (∀ᶠ u in nhds t, degrees (wrap (lift (n t).p (n u).p)) = (r u).1 ∧
      degrees (wrap (lift (a t).p (a u).p)) = (r u).2) ∧
    HasDerivAt (fun u => lift (n t).p (n u).p) (longitudeRate (n t).p (n t).v) t ∧
    HasDerivAt (fun u => lift (a t).p (a u).p) (longitudeRate (a t).p (a t).v) t := by
  intro n a r
  obtain ⟨p,q⟩ := x.orbit ok.solution false
  refine ⟨?_,?_,(angular _ _ _ ok.inclined p).const_add _,
    (angular _ _ _ ok.eccentric q).const_add _⟩
  · have eq (z : Vec) : (DateFrame.ecliptic false).turn t z = DateFrame.mean.turn t z := by
      change DateFrame.z 0 (DateFrame.mean.turn t z) = _
      funext i; fin_cases i <;> simp [DateFrame.z]
    have h := (Lunar.ascending (rotate x.angularMomentum false t).p).mpr ok.inclined
    change 0 < (cross ((DateFrame.ecliptic false).turn t _) (n t).p) 2 at h
    rw [eq] at h
    exact h
  · exact ((neighbourhood p ok.inclined).and (neighbourhood q ok.eccentric)).mono
      fun _ e => ⟨congrArg degrees e.1,congrArg degrees e.2⟩

end Principles.Sky
