import Principles.Perturbation
import Principles.Transport

/-! Reconstruction with a common sine/cosine pair for every axis.
    The offset J is a times the eccentricity vector in AU. C and D
    carry the velocity units. Neither orientation angles nor a
    periapse direction are needed, even at zero eccentricity. -/
noncomputable section
namespace Principles.Orbit
open Transport Real

variable (μ : ℝ) (s : State) (i : Fin 3)
def A := μ/σ μ s^2 * Z μ s i
def B := μ/σ μ s^2 * W μ s i
def C := σ μ s * Z μ s i
def D := σ μ s * W μ s i
def J := X μ s * B μ s i - Y μ s * A μ s i

def position (u : ℝ) := right (A μ s i) (B μ s i) u-J μ s i
def momentum (u : ℝ) := left (C μ s i) (D μ s i) u

variable {μ s}
theorem at_start (h : s.Bound μ) :
    s.p i = B μ s i-J μ s i ∧ R μ s*s.v i = C μ s i := by
  obtain ⟨p,v⟩ := recover h i
  have hr : 0 < R μ s := (match_clock h).2.1.symm ▸ h.shape.initial
  refine ⟨?_,?_⟩
  · unfold J X A B; linarith
  · unfold C; linarith [(eq_div_iff hr.ne').mp v]

theorem shape_norm (h : s.Bound μ) : X μ s^2+Y μ s^2 = h.shape.e^2 := by
  rw [X,(match_clock h).2.1,(match_clock h).2.2,h.shape.energy]

theorem component (p : Vec) : p i^2 ≤ dot p p := by
  rw [sq]
  exact Finset.single_le_sum (f := fun j => p j*p j) (fun _ _ => mul_self_nonneg _)
    (Finset.mem_univ _)

/-- The columns (Z,X), (W,Y) are orthonormal in four dimensions.
    Every row of their three-dimensional projection is in the unit disk. -/
theorem lift (h : s.Bound μ) (a b : ℝ) :
    let q := fun j => a*Z μ s j+b*W μ s j
    dot q q+(a*X μ s+b*Y μ s)^2 = a^2+b^2 := by
  obtain ⟨z,w,c⟩ := axes h
  dsimp only
  rw [gram,dot_flip (Z μ s) (W μ s)]
  linear_combination a^2*z+b^2*w+2*a*b*c

theorem row (h : s.Bound μ) : Z μ s i^2 + W μ s i^2 ≤ 1 := by
  let z := Z μ s i
  let w := W μ s i
  have t := lift h z w
  have b := component i (fun j => z*Z μ s j+w*W μ s j)
  change (z*z+w*w)^2 ≤ _ at b
  have le : (z^2+w^2)^2 ≤ z^2+w^2 := by
    linarith [sq_nonneg (z*X μ s+w*Y μ s)]
  change z^2+w^2 ≤ 1
  nlinarith [sq_nonneg (z^2+w^2-1)]

theorem units (h : s.Bound μ) : μ/σ μ s^2 = s.axis μ := by
  have := h.mean
  have := h.major
  rw [scale h,div_eq_iff (by positivity)]
  linear_combination -h.third

theorem reconstruct (h : s.Bound μ) (u : ℝ) :
    position μ s i u = h.shape.coordinate (s.p i) (s.v i) (s.motion μ) u ∧
    momentum μ s i u / h.shape.radius u =
      h.shape.speed (s.p i) (s.v i) (s.motion μ) u := by
  have hp := (recover h i).1
  have hv := (recover h i).2
  obtain ⟨_,x,y⟩ := match_clock h
  unfold position J momentum A B C D X left right
  rw [units h,x,y,scale h]
  rw [units h,x,y] at hp
  rw [scale h,x] at hv
  have hx := h.shape.initial
  have hn := h.mean
  unfold Ellipse.coordinate Ellipse.speed Ellipse.tangent Ellipse.f Ellipse.g Ellipse.df Ellipse.dg
  rw [hp,hv]
  constructor
  · field_simp; ring
  · congr 1; field_simp; ring

theorem prediction (h : s.Bound μ) (t : ℝ) :
    let u := h.shape.phase (mean μ s*t)
    (h.atDay t).p i = position μ s i u ∧
    (h.atDay t).v i = momentum μ s i u / h.shape.radius u := by
  rw [(match_clock h).1]
  exact ⟨(reconstruct i h _).1.symm,(reconstruct i h _).2.symm⟩

end Principles.Orbit

