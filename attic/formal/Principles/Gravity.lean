import Principles.Drift

/-! Initial value problem in Cartesian space. Fixed inertial axes,
    AU, TDB days and gravitational parameters in AU³/day². An epoch
    offset must be expressed in that same time coordinate. -/
noncomputable section
namespace Principles

abbrev Vec := Fin 3 → ℝ
def dot (p q : Vec) : ℝ := ∑ i, p i*q i
def length (p : Vec) := Real.sqrt (dot p p)
def field (μ : ℝ) (p : Vec) : Vec := fun i => -μ*p i/length p^3

theorem length_sq (p : Vec) : length p ^ 2 = dot p p :=
  Real.sq_sqrt (Finset.sum_nonneg fun _ _ => mul_self_nonneg _)

theorem gram (p v : Vec) (f g : ℝ) :
    dot (fun i => f*p i+g*v i) (fun i => f*p i+g*v i) =
      f^2*dot p p+2*f*g*dot p v+g^2*dot v v := by
  simp only [dot,Finset.mul_sum,← Finset.sum_add_distrib]
  apply Finset.sum_congr rfl
  intro i _
  ring

structure State where
  p : Vec
  v : Vec

/- Two bodies with relative initial state s, gravitational parameter
    μ = GM₁ + GM₂. The four inequalities define the bound noncollision domain.
    A circular orbit is included. -/
namespace State
variable (s : State)
def axis (μ : ℝ) := (2/length s.p-dot s.v s.v/μ)⁻¹
def motion (μ : ℝ) := Real.sqrt (μ/s.axis μ^3)
def x (μ : ℝ) := length s.p/s.axis μ
def y (μ : ℝ) := dot s.p s.v/(s.motion μ*s.axis μ^2)
def eccentricity (μ : ℝ) := Real.sqrt ((1-s.x μ)^2+s.y μ^2)

structure Bound (μ : ℝ) : Prop where
  mass : 0 < μ
  separated : 0 < length s.p
  energy : 0 < 2/length s.p-dot s.v s.v/μ
  angular : s.eccentricity μ < 1

variable {s : State} {μ : ℝ}
namespace Bound
variable (h : s.Bound μ)

def shape : Ellipse :=
  ⟨s.x μ,s.y μ,s.eccentricity μ,Real.sqrt_nonneg _,h.angular,
    (Real.sq_sqrt (by positivity)).symm⟩

include h in
theorem major : 0 < s.axis μ := inv_pos.mpr h.energy

include h in
theorem mean : 0 < s.motion μ :=
  Real.sqrt_pos.mpr (div_pos h.mass (pow_pos h.major _))

include h in
theorem third : s.motion μ^2*s.axis μ^3 = μ := by
  unfold motion
  rw [Real.sq_sqrt (div_pos h.mass (pow_pos h.major _)).le,
      div_mul_cancel₀ _ (pow_pos h.major _).ne']

/-- Dimensionless kinetic energy from the axis definition. -/
theorem kinetic :
    dot s.v s.v = (s.motion μ*s.axis μ)^2*(2/h.shape.x-1) := by
  have hn := h.mean
  have ha := h.major
  have hr := h.separated
  have hm := h.mass
  have hv : dot s.v s.v = μ*(2/length s.p-1/s.axis μ) := by
    unfold axis
    rw [one_div,inv_inv]
    field_simp
    ring
  change _ = _*(2/(length s.p/s.axis μ)-1)
  rw [hv]
  nth_rw 1 [← h.third]
  field_simp

def atDay (d : ℝ) : State :=
  let u := h.shape.phase (s.motion μ*d)
  ⟨fun i => h.shape.coordinate (s.p i) (s.v i) (s.motion μ) u,
   fun i => h.shape.speed (s.p i) (s.v i) (s.motion μ) u⟩

theorem initial : h.atDay 0 = s := by
  simp only [atDay,mul_zero,Ellipse.epoch]
  have hi := fun i => h.shape.identity (s.p i) (s.v i) _ h.mean
  exact congrArg₂ State.mk (funext fun i => (hi i).1) (funext fun i => (hi i).2)

private theorem norm (o : Ellipse) (u : ℝ) :
    o.f u^2*o.x^2+2*o.f u*o.g u*o.y+o.g u^2*(2/o.x-1) = o.radius u^2 := by
  have := o.initial
  unfold Ellipse.f Ellipse.g Ellipse.radius
  field_simp
  linear_combination (2*o.x^2-o.x^3-o.x*o.y^2) * Real.sin_sq_add_cos_sq u

theorem distance (d : ℝ) :
    length (h.atDay d).p = s.axis μ * h.shape.radius (h.shape.phase (s.motion μ*d)) := by
  let o := h.shape
  let u := o.phase (s.motion μ*d)
  have hn := h.mean
  have ha := h.major
  have hp : dot s.p s.p = (s.axis μ*o.x)^2 := by
    change dot s.p s.p = (s.axis μ*(length s.p / s.axis μ))^2
    rw [mul_div_cancel₀ _ ha.ne',length_sq]
  have hv : dot s.p s.v = s.motion μ*s.axis μ^2*o.y := by
    change _ = _*(dot s.p s.v/(s.motion μ*s.axis μ^2))
    rw [mul_div_cancel₀ _ (by positivity)]
  have he : (h.atDay d).p = fun i => o.f u*s.p i+(o.g u/s.motion μ)*s.v i := by
    funext i
    change o.f u*s.p i+o.g u*(s.v i/s.motion μ) = _
    ring
  rw [he,length,gram,hp,hv,h.kinetic]
  change Real.sqrt _ = s.axis μ*o.radius u
  rw [← Real.sqrt_sq (mul_pos ha (o.positive u)).le]
  congr 1
  rw [mul_pow (s.axis μ) (o.radius u),← norm]
  change _ + _ + _*((s.motion μ*s.axis μ)^2*(2/o.x-1)) = _
  have hx := o.initial
  field_simp

/-- Both differential equations follow from the seed. No assumed
    orbit, tabulated angle, finite difference or fitted trajectory. -/
theorem dynamics (d : ℝ) (i : Fin 3) :
    0 < length (h.atDay d).p ∧
    HasDerivAt (fun t => (h.atDay t).p i) ((h.atDay d).v i) d ∧
    HasDerivAt (fun t => (h.atDay t).v i) (field μ (h.atDay d).p i) d := by
  obtain ⟨p,v⟩ := h.shape.evolution (s.p i) (s.v i) (s.motion μ) d
  refine ⟨by rw [distance]; exact mul_pos h.major (h.shape.positive _),p,?_⟩
  let u := h.shape.phase (s.motion μ*d)
  have eq : field μ (h.atDay d).p i = -s.motion μ^2*(h.atDay d).p i/h.shape.radius u^3 := by
    unfold field
    rw [distance,mul_pow,← div_div]
    have hn := h.third
    have ha := h.major
    have hr := h.shape.positive u
    change -μ*(h.atDay d).p i / s.axis μ ^ 3 / h.shape.radius u ^ 3 = _
    field_simp
    linear_combination (h.atDay d).p i * hn
  rw [eq]
  exact v

end Bound
end State
end Principles
