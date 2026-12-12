import Principles.Site

/-! API geometry shared by charts and events. Distances AU, internal
    angles radians. Physical radii and refraction are model inputs. -/
noncomputable section
namespace Principles

inductive Physical where
  | sun | moon | mercury | venus | mars | jupiter | saturn | uranus | neptune | pluto
  | chiron | ceres | pallas | juno | vesta
  deriving DecidableEq, Repr

namespace Physical
def km : Physical → ℝ
  | sun => 695700 | moon => 1737.4 | mercury => 2439.4 | venus => 6051.8
  | mars => 3389.5 | jupiter => 69911 | saturn => 58232 | uranus => 25362
  | neptune => 24622 | pluto => 1188.3 | chiron => 83 | ceres => 469.7
  | pallas => 256.5 | juno => 123.298 | vesta => 261.385

def radius (b : Physical) := b.km*1000/Site.au
theorem positive (b : Physical) : 0 < b.radius := by cases b <;> norm_num [radius,km,Site.au]
end Physical

namespace Phenomena
open Real Direction

def disk (b : Physical) (r : ℝ) := arcsin (b.radius/r)

theorem limb (b : Physical) {r : ℝ} (outside : b.radius ≤ r) :
    0 ≤ disk b r ∧ disk b r ≤ π/2 ∧ r*sin (disk b r) = b.radius ∧
    (r*cos (disk b r))^2 + b.radius^2 = r^2 := by
  have pos := b.positive.trans_le outside
  have lim : 0 ≤ b.radius/r := div_nonneg b.positive.le pos.le
  have tangent : r*sin (disk b r) = b.radius := by
    rw [disk,sin_arcsin (by linarith) ((div_le_iff₀ pos).mpr (by linarith)),
      mul_div_cancel₀ _ pos.ne']
  refine ⟨arcsin_nonneg.mpr lim,arcsin_le_pi_div_two _,tangent,?_⟩
  have eq := congrArg (fun x : ℝ => x^2) tangent
  linear_combination r^2*sin_sq_add_cos_sq (disk b r) - eq

inductive Horizon : Physical → Type where
  | fixed {b} (x : ℝ) (inRange : |x| ≤ 90) : Horizon b
  | sunrise : Horizon .sun
  | moonrise : Horizon .moon
  | civil : Horizon .sun
  | nautical : Horizon .sun
  | astronomical : Horizon .sun

def threshold {b : Physical} (r : ℝ) : Horizon b → ℝ
  | .fixed x _ => x
  | .sunrise => -34/60-degrees (disk .sun r)
  | .moonrise => -34/60-degrees (disk .moon r)
  | .civil => -6
  | .nautical => -12
  | .astronomical => -18

def residual {b : Physical} (h : Horizon b) (p : Site.Horizontal) :=
  p.altitude-threshold p.distance h

theorem upper_limb (p : Site.Horizontal) :
    (residual .sunrise p = 0 ↔ p.altitude+degrees (disk .sun p.distance)+34/60 = 0) ∧
    (residual .moonrise p = 0 ↔ p.altitude+degrees (disk .moon p.distance)+34/60 = 0) := by
  simp only [residual,threshold]
  constructor <;> constructor <;> intro <;> linarith

structure Phase where
  elongation : ℝ
  phaseAngle : ℝ
  illumination : ℝ
  waxing : Bool

def phase (m s : Vec) : Phase :=
  let e := wrap (longitude m-longitude s)
  let a := Direction.separation (-m) (s-m)
  ⟨degrees e,degrees a,(1+cos a)/2,decide (e < π)⟩

/-- An independent triangle check. Phase at the Moon, elongation
    around the ecliptic as seen from Earth. Waxing is half-open. -/
theorem triangle (m s : Vec) :
    length m*length (s-m)*cos (Direction.separation (-m) (s-m)) = length m^2-dot m s ∧
    length m*length (s-m)*sin (Direction.separation (-m) (s-m)) = length (cross m s) := by
  have eq : cross (-m) (s-m) = -cross m s := by
    funext k; fin_cases k <;> simp [cross,area] <;> ring
  have d := (Direction.pair (-m) (s-m)).2.2
  rw [length_neg,eq,length_neg] at d
  rw [d.1,d.2,length_sq]
  simp [dot,Fin.sum_univ_three]; ring

theorem bounds (m s : Vec) :
    let a := phase m s
    0 ≤ a.elongation ∧ a.elongation < 360 ∧ 0 ≤ a.phaseAngle ∧ a.phaseAngle ≤ 180 ∧
    0 ≤ a.illumination ∧ a.illumination ≤ 1 ∧
    (a.waxing = true ↔ a.elongation < 180) := by
  obtain ⟨p,q,_⟩ := Direction.pair (-m) (s-m)
  have e := display (longitude m-longitude s)
  have lim := abs_le.mp (abs_cos_le_one (Direction.separation (-m) (s-m)))
  refine ⟨e.1,e.2,?_,?_,?_,?_,?_⟩
  · exact div_nonneg (mul_nonneg p (by norm_num)) pi_pos.le
  · simp only [phase,degrees,div_le_iff₀ pi_pos]; linarith
  · simp only [phase]; linarith
  · simp only [phase]; linarith
  · simp only [phase,degrees,decide_eq_true_eq,div_lt_iff₀ pi_pos]
    constructor <;> intro <;> linarith

structure Pair where
  separation : ℝ
  firstDistance : ℝ
  secondDistance : ℝ

def geometry (p q : Vec) := Pair.mk (degrees (Direction.separation p q)) (length p) (length q)
theorem pair_bounds (p q : Vec) :
    0 ≤ (geometry p q).separation ∧ (geometry p q).separation ≤ 180 := by
  obtain ⟨l,u,_⟩ := Direction.pair p q
  exact ⟨div_nonneg (mul_nonneg l (by norm_num)) pi_pos.le,
    (div_le_iff₀ pi_pos).mpr (by linarith)⟩

theorem pair_frame (p q : Vec) (r : DateFrame.Rotation) (t : ℝ) :
    geometry (r.turn t p) (r.turn t q) = geometry p q := by
  rw [geometry,geometry,Direction.invariant,r.range,r.range]

end Phenomena
end Principles
