import Principles.Contracts

/-! Units at the API boundary, Earth rotation with two separate clocks,
    optional flags and equivalent representations used by event queries. -/
noncomputable section
namespace Principles
open Real Direction DateFrame

namespace Site
def auKM := au/1000
def radiusKM := radius*auKM

theorem units : auKM = 149597870.7 ∧ radiusKM = 6378.137 := by
  norm_num [auKM,radiusKM,radius,au]

theorem angle_unit (a : ℝ) (limit : ℝ) :
    |radians a| ≤ radians limit ↔ |a| ≤ limit := by
  rw [radians,radians,abs_div,abs_mul,abs_of_pos pi_pos,abs_of_pos (by norm_num : (0:ℝ) < 180),
    div_le_div_iff_of_pos_right (by norm_num),mul_le_mul_iff_left₀ pi_pos]

def degreesSite (lat lon elevation : ℝ) (a : |lat| ≤ 90) (b : |lon| ≤ 180)
    (c : -6378137 < elevation) : Observer :=
  ⟨radians lat,radians lon,elevation,
    by simpa [radians,show (90:ℝ)*π/180 = π/2 by ring] using (angle_unit _ _).mpr a,
    by simpa [radians,show (180:ℝ)*π/180 = π by ring] using (angle_unit _ _).mpr b,c⟩

def sidereal := equinox+nutation*Law.cosine (epsilon true)

theorem angle_rate {ut : ℝ → ℝ} {du t : ℝ} (clock : HasDerivAt ut du t) (o : Observer) :
    HasDerivAt (fun v => theta (ut v) v o)
      (2*π*1.00273781191135448*du+sidereal.slope t) t := by
  have h := ((((rotation_rate (ut t)).comp t clock).add (sidereal.proof t)).add_const o.lon)
  convert h using 1
  funext u
  change _ = era (ut u)+(equinox.atDay u+nutation.atDay u*cos ((epsilon true).atDay u))+o.lon
  unfold theta; ring

def localDirection (o : Observer) (θ : ℝ) (p : Vec) :=
  (Boost.ray (localRay o θ p) (beta o),length (localRay o θ p))

theorem shared (o : Observer) (θ : ℝ) (p : Vec) (ok : valid o θ p) :
    let a := (localDirection o θ p).1
    let r := observe o θ p
    (localDirection o θ p).2 = r.distance ∧
    longitude (z (-θ) r.vector) = longitude a ∧ latitude (z (-θ) r.vector) = latitude a := by
  intro a r
  have d := Boost.distance (localRay o θ p) (beta o) ok.2.1 ok.1
  have pos : 0 < length a := d.1.symm ▸ d.2
  have eq : z (-θ) r.vector = localApparent o (localRay o θ p) := undo ..
  rw [eq]
  exact ⟨rfl,Direction.ray _ a (div_pos ok.2.1 pos)⟩

def custom (f : ℝ → ℝ) (o : Observer) (θ : ℝ) (p : Vec) :=
  let r := observe o θ p
  r.altitude-f r.distance

theorem custom_zero (f : ℝ → ℝ) (o : Observer) (θ : ℝ) (p : Vec) :
    custom f o θ p = 0 ↔ (observe o θ p).altitude = f (observe o θ p).distance := sub_eq_zero

end Site

namespace Phenomena

def angularRadius (km r : ℝ) := arcsin (km/Site.auKM/r)
theorem tangency {km r : ℝ} (pos : 0 < km) (far : km/Site.auKM ≤ r) :
    r*sin (angularRadius km r)*Site.auKM = km ∧
    0 ≤ angularRadius km r ∧ angularRadius km r ≤ π/2 := by
  have a : 0 < Site.auKM := by rw [Site.units.1]; norm_num
  have d := div_pos pos a
  have p := d.trans_le far
  have nn := (div_pos d p).le
  refine ⟨?_,arcsin_nonneg.mpr nn,arcsin_le_pi_div_two _⟩
  rw [angularRadius,sin_arcsin (by linarith) ((div_le_iff₀ p).mpr (by linarith)),
    mul_div_cancel₀ _ p.ne',div_mul_cancel₀ _ a.ne']

theorem disk_units (b : Physical) (r : ℝ) : disk b r = angularRadius b.km r := by
  rw [disk,angularRadius,Physical.radius,Site.auKM,div_div_eq_mul_div]

/-- Recover the triangle readout directly from ecliptic inputs. -/
theorem cosine_rule (r a b R c d : ℝ) :
    dot (sphere r a b) (sphere R c d) = r*R*(sin b*sin d+cos b*cos d*cos (a-c)) := by
  simp [dot,sphere,Fin.sum_univ_succ,cos_sub]; ring

theorem phase_formula (m s : Vec) (near : 0 < length m) (far : 0 < length s) :
    let c := dot m s/(length m*length s)
    (phase m s).phaseAngle = degrees (angle (length s*√(1-c^2)) (length m-length s*c)) := by
  intro c
  have num : length (cross m s) = length m*(length s*√(1-c^2)) := by
    have e : (length m*length s)^2*(1-c^2) = length (cross m s)^2 := by
      unfold c
      rw [mul_sub,mul_one,div_pow,mul_div_cancel₀ _ (pow_pos (mul_pos near far) 2).ne',mul_pow]
      linarith [lagrange m s]
    have nn := nonneg_of_mul_nonneg_right (e.symm ▸ sq_nonneg (length (cross m s)) :
      0 ≤ (length m*length s)^2*(1-c^2)) (pow_pos (mul_pos near far) 2)
    rw [← sq_eq_sq₀ (Direction.nonnegative _) (by positivity),← mul_assoc,mul_pow,
      sq_sqrt nn,e]
  have den : dot (-m) (s-m) = length m*(length m-length s*c) := by
    have div : length m*length s*c = dot m s := mul_div_cancel₀ _ (mul_pos near far).ne'
    rw [mul_sub,← mul_assoc,div,← sq,length_sq]
    simp [dot,Fin.sum_univ_three]; ring
  have crossEq : cross (-m) (s-m) = -cross m s := by
    funext j; fin_cases j <;> simp [cross,area] <;> ring
  change degrees (Direction.separation (-m) (s-m)) = _
  rw [Direction.separation,crossEq,length_neg,num,den]
  have mag (x y : ℝ) : angle (length m*y) (length m*x) = angle y x := by
    have eq : circle (length m*x) (length m*y) = (length m:ℂ)*circle x y := by
      apply Complex.ext <;> simp [circle]
    rw [angle,eq,Complex.arg_real_mul _ near]; rfl
  rw [mag]
end Phenomena

namespace Sky
variable {ι : Type} [Fintype ι] [DecidableEq ι] (s : Sky ι)

/-- Legacy request flags for delay and aberration are accepted by the
    JS interface. Both effects are part of every physical observation. -/
structure Options where
  truth : Bool := false
  speed : Bool := true
  delay : Option Bool := none
  aberration : Option Bool := none

def atTT (t : ℝ) (o : Options := {}) := s.epoch t o.truth o.speed

theorem options (b : Body) (t : ℝ) (o : Options) (d a : Option Bool) :
    s.atTT t { o with delay := d,aberration := a } b = s.atTT t o b ∧
    s.atTT t {} b = s.result b false true t := ⟨rfl,rfl⟩

def switches (_ : Body) : Option (ℝ × ℝ) := none

theorem local_angle (b : Body) (t : ℝ) (truth : Bool) (h : s.regular b truth t) :
    let p := s.direction b truth
    switches b = none ∧
    ContinuousAt (fun v => degrees (lift (p t).p (p v).p)) t :=
  ⟨rfl,(s.catalogue b truth t h).1.continuousAt⟩
end Sky
end Principles
