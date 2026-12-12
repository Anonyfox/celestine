import Principles.Directions

/-! Earth-fixed site on a biaxial reference ellipsoid. AU, radians,
    positive east longitude and west hour angle. TT and UT1 are
    distinct offsets from JD 2451545. Elevation is in metres. -/
noncomputable section
namespace Principles.Site
open Real DateFrame Direction

structure Observer where
  lat : ℝ
  lon : ℝ
  height : ℝ
  latitude : |lat| ≤ π/2
  longitude : |lon| ≤ π
  above : -6378137 < height

def au : ℝ := 149597870700
def radius : ℝ := 6378137/au
def flattening : ℝ := 1/298.257223563
def polar := (1-flattening)^2
def denominator (φ : ℝ) := cos φ^2+polar*sin φ^2
def prime (φ : ℝ) := radius / √(denominator φ)
def surface (φ : ℝ) : Vec := ![prime φ*cos φ,0,polar*prime φ*sin φ]
def meridian (φ h : ℝ) : Vec := surface φ + scaled h ![cos φ,0,sin φ]

theorem positive (φ : ℝ) : 0 < denominator φ := by
  have p : 0 < polar := by norm_num [polar,flattening]
  have u : polar ≤ 1 := by norm_num [polar,flattening]
  unfold denominator
  linarith [mul_le_mul_of_nonneg_right u (sq_nonneg (cos φ)),
    congrArg (fun x => polar*x) (sin_sq_add_cos_sq φ)]

/-- The surface point lies on the ellipsoid. Its unnormalized
    gradient is parallel to the supplied geodetic normal. -/
theorem ellipsoid (φ : ℝ) :
    (surface φ 0)^2+(surface φ 2)^2/polar = radius^2 ∧
    surface φ 0*sin φ-surface φ 2/polar*cos φ = 0 := by
  have p : 0 < polar := by norm_num [polar,flattening]
  have d := positive φ
  have r := Real.sqrt_pos.mpr d
  constructor
  · have eq : (surface φ 0)^2+(surface φ 2)^2/polar = prime φ^2*denominator φ := by
      simp [surface,denominator]; field_simp
    rw [eq,prime,div_pow,sq_sqrt d.le,div_mul_cancel₀ _ d.ne']
  · simp [surface]; field_simp; ring

def era (ut : ℝ) := 2*π*(0.7790572732640+1.00273781191135448*ut)
def equinox := Law.seconds (Law.secular 0.014506 4612.156534 1.3915817
  (-0.00000044) (-0.000029956) (-0.0000000368))
def theta (ut tt : ℝ) (o : Observer) :=
  era ut + equinox.atDay tt + nutation.atDay tt*cos ((epsilon true).atDay tt) + o.lon

theorem rotation_rate (ut : ℝ) :
    HasDerivAt era (2*π*1.00273781191135448) ut := by
  convert ((((hasDerivAt_id' ut).const_mul 1.00273781191135448).const_add
    0.7790572732640).const_mul (2*π)) using 1
  ring

def origin (o : Observer) (θ : ℝ) := z θ (meridian o.lat (o.height/au))
def localRay (o : Observer) (θ : ℝ) (p : Vec) :=
  z (-θ) (p-origin o θ)

theorem undo (θ : ℝ) (p : Vec) : z (-θ) (z θ p) = p := by
  funext k
  fin_cases k <;> simp [z]
  · linear_combination p 0*sin_sq_add_cos_sq θ
  · linear_combination p 1*sin_sq_add_cos_sq θ

theorem parallax (p : Vec) (o : Observer) (θ : ℝ) :
    length (localRay o θ p) = length (p-origin o θ) ∧
    localRay o θ (origin o θ) = 0 := by
  constructor
  · simp only [localRay,length,z_dot]
  · funext i; fin_cases i <;> simp [localRay,z]

/-- Diurnal boost along east in the local equatorial system.
    Earth angular speed is in radians per SI second. -/
def beta (o : Observer) : Vec :=
  ![0,meridian o.lat (o.height/au) 0*(au*7.292115e-5/299792458),0]
def localApparent (o : Observer) (v : Vec) :=
  scaled (length v/length (Boost.ray v (beta o))) (Boost.ray v (beta o))

theorem restored (o : Observer) (v : Vec) (pos : 0 < length v) (slow : length (beta o) < 1) :
    length (localApparent o v) = length v := by
  have h := Boost.distance v (beta o) pos slow
  have p : 0 < length (Boost.ray v (beta o)) := h.1.symm ▸ h.2
  have e (a : ℝ) (x : Vec) : length (scaled a x) = |a| * length x := by
    have d : dot (scaled a x) (scaled a x) = a^2*dot x x := by
      simp [scaled,dot,Fin.sum_univ_three]; ring
    rw [length,d,Real.sqrt_mul (sq_nonneg _),Real.sqrt_sq_eq_abs]; rfl
  rw [localApparent,e,abs_of_pos (by positivity),div_mul_cancel₀ _ p.ne']

/-- Coordinates are north, east, up. At geographic poles the
    specified longitude still selects the reference meridian. -/
def horizon (φ : ℝ) (v : Vec) : Vec :=
  ![cos φ*v 2-sin φ*v 0,v 1,cos φ*v 0+sin φ*v 2]

theorem horizon_metric (φ : ℝ) (v w : Vec) :
    dot (horizon φ v) (horizon φ w) = dot v w := by
  simp [dot,horizon,Fin.sum_univ_succ]
  linear_combination (v 0*w 0+v 2*w 2)*sin_sq_add_cos_sq φ

def west (v : Vec) := angle (-v 1) (v 0)

structure Horizontal where
  vector : Vec
  distance : ℝ
  altitude : ℝ
  azimuth : ℝ
  hourAngle : ℝ

def observe (o : Observer) (θ : ℝ) (p : Vec) :=
  let v := localRay o θ p
  let a := localApparent o v
  let h := horizon o.lat a
  Horizontal.mk (z θ a) (length v) (degrees (latitude h)) (degrees (longitude h)) (degrees (west a))

theorem angles (o : Observer) (θ : ℝ) (p : Vec) :
    let a := localApparent o (localRay o θ p)
    let h := horizon o.lat a
    let out := observe o θ p
    0 ≤ out.azimuth ∧ out.azimuth < 360 ∧ -180 < out.hourAngle ∧ out.hourAngle ≤ 180 ∧
    sphere (length h) (longitude h) (latitude h) = h ∧ z (-θ) out.vector = a := by
  intro a h out
  have az := display (angle (h 1) (h 0))
  refine ⟨az.1,az.2,?_,?_,recover _,undo ..⟩
  · change -180 < degrees (west a)
    rw [degrees,lt_div_iff₀ pi_pos]; unfold west angle; linarith [Complex.neg_pi_lt_arg (circle (a 0) (-a 1))]
  · change degrees (west a) ≤ 180
    rw [degrees,div_le_iff₀ pi_pos]; unfold west angle; linarith [Complex.arg_le_pi (circle (a 0) (-a 1))]

def valid (o : Observer) (θ : ℝ) (p : Vec) :=
  let v := localRay o θ p
  let a := localApparent o v
  let h := horizon o.lat a
  length (beta o) < 1 ∧ 0 < length v ∧ 0 < plan a a ∧ 0 < plan h h

theorem geometry (o : Observer) (θ : ℝ) (p : Vec) (ok : valid o θ p) :
    length (observe o θ p).vector = (observe o θ p).distance ∧
    (observe o θ p).distance = length (p-origin o θ) := by
  obtain ⟨slow,pos,_⟩ := ok
  have e (a : Vec) : length (z θ a) = length a := by simp only [length,z_dot]
  exact ⟨(e _).trans (restored o _ pos slow),(parallax ..).1⟩

end Principles.Site
