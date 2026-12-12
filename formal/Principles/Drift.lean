import Principles.Kepler

/-! Exact two-body evolution in any inertial Cartesian basis. No
    division by eccentricity, inclination or projected distance. -/
noncomputable section
namespace Principles.Ellipse
open Real
variable (o : Ellipse)

/-- Multipliers of initial position and velocity divided by mean motion. -/
def f (u : ℝ) := 1-(1-cos u)/o.x
def g (u : ℝ) := o.x*sin u+o.y*(1-cos u)
def df (u : ℝ) := -sin u/o.x
def dg (u : ℝ) := o.x*cos u+o.y*sin u

theorem bounded_g (m : ℝ) :
    m-(o.phase m-sin (o.phase m)) = o.g (o.phase m) := by
  have h := o.solution m
  unfold clock at h
  unfold g
  linarith

theorem half_angle (u : ℝ) : 1-cos u = 2*sin (u/2)^2 := by
  have h := cos_two_mul (u/2)
  rw [show 2*(u/2) = u by ring] at h
  linarith [sin_sq_add_cos_sq (u/2)]

theorem determinant (u : ℝ) : o.f u*o.dg u - o.df u*o.g u = o.radius u := by
  have hx := o.initial
  unfold f g df dg radius
  field_simp
  linear_combination o.x * sin_sq_add_cos_sq u

/-- State at phase u. Inputs p and v are one component of the original
    position and velocity, n the positive mean motion in radians/day. -/
def coordinate (p v n u : ℝ) := o.f u*p+o.g u*(v/n)
def tangent (p v n u : ℝ) := o.df u*p+o.dg u*(v/n)
def speed (p v n u : ℝ) := n*o.tangent p v n u/o.radius u

theorem identity (p v n : ℝ) (hn : 0 < n) :
    o.coordinate p v n 0 = p ∧ o.speed p v n 0 = v := by
  have hx := o.initial
  simp [coordinate,f,g,speed,tangent,df,dg,radius]
  field_simp

theorem coordinate_rate (p v n u : ℝ) :
    HasDerivAt (o.coordinate p v n) (o.tangent p v n u) u := by
  let d := hasDerivAt_id' u
  have df : HasDerivAt o.f (o.df u) u := by
    unfold f Principles.Ellipse.df
    convert (((d.cos.const_sub 1).div_const o.x).const_sub 1) using 1
    ring
  have dg : HasDerivAt o.g (o.dg u) u := by
    unfold g Principles.Ellipse.dg
    convert (d.sin.const_mul o.x).add ((d.cos.const_sub 1).const_mul o.y) using 1
    ring
  exact (df.mul_const p).add (dg.mul_const (v/n))

theorem speed_rate (p v n u : ℝ) : HasDerivAt (o.speed p v n)
    (-n*o.coordinate p v n u/(o.radius u)^2) u := by
  let d := hasDerivAt_id' u
  have h : HasDerivAt (o.tangent p v n)
      ((-cos u/o.x)*p+(-o.x*sin u+o.y*cos u)*(v/n)) u := by
    unfold tangent df dg
    convert ((d.sin.neg.div_const o.x).mul_const p).add
      (((d.cos.const_mul o.x).add (d.sin.const_mul o.y)).mul_const (v/n)) using 1
    ring
  have hx := o.initial
  have factor : (-cos u/o.x*p+(-o.x*sin u+o.y*cos u)*(v/n))*o.radius u-
      o.tangent p v n u*o.radial u = -o.coordinate p v n u := by
    unfold tangent df dg coordinate f g radius radial
    field_simp
    linear_combination (p*(1-o.x)-o.x*o.y*(v/n)) * sin_sq_add_cos_sq u
  unfold speed
  convert (h.const_mul n).div (o.radius_rate u) (o.positive u).ne' using 1
  congr 1
  linear_combination -n*factor

/-- Integrating one coordinate requires just the common clock. Both
    derivatives include the nonuniform rate of that clock. -/
theorem evolution (p v n d : ℝ) :
    let u := fun s => o.phase (n*s)
    HasDerivAt (fun s => o.coordinate p v n (u s)) (o.speed p v n (u d)) d ∧
    HasDerivAt (fun s => o.speed p v n (u s)) (-n^2*o.coordinate p v n (u d)/(o.radius (u d))^3) d := by
  intro u
  have du : HasDerivAt u ((o.radius (u d))⁻¹*n) d := by
    simpa [u,Function.comp_def] using (o.phase_rate (n*d)).comp d ((hasDerivAt_id' d).const_mul n)
  constructor
  · convert (o.coordinate_rate p v n _).comp d du using 1
    unfold speed
    ring
  · convert (o.speed_rate p v n _).comp d du using 1
    ring

end Principles.Ellipse
