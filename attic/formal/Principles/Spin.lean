import Principles.PostNewtonian
import Principles.Accuracy
import Principles.Quadrupole

/-! Solar pole and frame dragging. Park et al. (2021), equations 37–39,
    γ=1. k = GMₛ Cₛ Rₛ² ωₛ / c² in AU³/day. The spin pole is fixed
    in the inertial ecliptic frame. -/
noncomputable section
namespace Principles.Spin
open Real

def pole (α δ ε : ℝ) : Vec :=
  ![cos δ*cos α,cos δ*sin α*cos ε+sin δ*sin ε,sin δ*cos ε-cos δ*sin α*sin ε]

theorem unit (α δ ε : ℝ) : length (pole α δ ε) = 1 := by
  have sq : length (pole α δ ε)^2 = 1 := by
    rw [length_sq]
    simp [pole,dot,Fin.sum_univ_succ]
    linear_combination ((cos δ*sin α)^2+sin δ^2)*sin_sq_add_cos_sq ε +
      cos δ^2*sin_sq_add_cos_sq α + sin_sq_add_cos_sq δ
  nlinarith [show 0 ≤ length (pole α δ ε) from Real.sqrt_nonneg _]

def precession (k : ℝ) (z p : Vec) : Vec :=
  fun i => k/length p^3*(-z i+3*dot z p*p i/length p^2)

def acceleration (k : ℝ) (z p v : Vec) : Vec := fun i => 2*cross (precession k z p) v i

theorem transverse (k : ℝ) (z p v : Vec) : dot (acceleration k z p v) v = 0 := by
  simp [dot,acceleration,cross,area,Fin.sum_univ_succ]
  ring

/-- t is the inverse seventh power already used for the figure.
    q is squared radius, h the height above the equatorial plane. -/
def compact (k q t h z p : ℝ) := k*q*t*(3*h*p-q*z)

theorem reuse (k : ℝ) (z p : Vec) (i : Fin 3) (pos : 0 < length p) :
    precession k z p i =
      compact k (dot p p) (dot p p*((length p^3)⁻¹)^3) (dot z p) (z i) (p i) := by
  unfold compact precession
  rw [← length_sq p]
  field_simp
  ring

open PN Taylor
variable {S : Set ℝ}
def omega (k z : ℝ) (q t h p : Jet S) : Jet S :=
  ((q.times t).byReal k).times (((h.times p).byReal 3).plus (q.byReal (-z)))

theorem all_orders (k z : ℝ) (q t h p out : Jet S) (domain : IsOpen S)
    (law : ∀ s ∈ S, out.value s = compact k (q.value s) (t.value s) (h.value s) z (p.value s))
    (n : ℕ) {s : ℝ} (hs : s ∈ S) : out.val n s = (omega k z q t h p).val n s := by
  refine Taylor.unique domain out.property (omega ..).property ?_ n hs
  intro u hu
  change out.value u = Jet.value _ u
  rw [law u hu]
  simp only [omega,compact,Jet.plus_zero,Jet.scale_zero,Jet.times_zero]
  ring

def component (a b u v : Jet S) : Jet S := ((a.times v).plus ((b.times u).byReal (-1))).byReal 2

theorem component_zero (a b u v : Jet S) (s : ℝ) :
    (component a b u v).value s = 2*(a.value s*v.value s-b.value s*u.value s) := by
  simp only [component,Jet.plus_zero,Jet.scale_zero,Jet.times_zero]
  ring

end Principles.Spin
