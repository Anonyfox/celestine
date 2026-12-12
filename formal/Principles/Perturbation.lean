import Principles.Osculation

/-! Exact variation of the osculating elements. The disturbing acceleration
    f includes every effect beyond the relative central field. No smallness
    assumption. Energy transfer enters only through k. -/
noncomputable section
namespace Principles.Orbit

def k (μ : ℝ) (s : State) (f : Vec) := dot s.v f / σ μ s^2
def dx (μ : ℝ) (s : State) (f : Vec) := 2*k μ s f*R μ s
def dy (μ : ℝ) (s : State) (f : Vec) := σ μ s*dot s.p f/μ-k μ s f*Y μ s
def dz (μ : ℝ) (s : State) (f : Vec) (i : Fin 3) :=
  σ μ s*length s.p*f i/μ-k μ s f*Z μ s i
def dw (μ : ℝ) (s : State) (f : Vec) (i : Fin 3) :=
  -(dot s.p f*s.v i+dot s.p s.v*f i)/μ

structure Motion (μ : ℝ) (s : ℝ → State) (f : Vec) (t : ℝ) : Prop where
  bound : (s t).Bound μ
  position : ∀ i, HasDerivAt (fun u => (s u).p i) ((s t).v i) t
  velocity : ∀ i, HasDerivAt (fun u => (s u).v i) (field μ (s t).p i+f i) t

namespace Motion
variable {μ t : ℝ} {s : ℝ → State} {f : Vec} (h : Motion μ s f t)
include h

theorem radius : HasDerivAt (fun u => length (s u).p)
    (dot (s t).p (s t).v/length (s t).p) t :=
  length_rate (fun u => (s u).p) _ _ h.position h.bound.separated

theorem momentum : HasDerivAt (fun u => dot (s u).p (s u).v)
    (dot (s t).v (s t).v-μ/length (s t).p+dot (s t).p f) t := by
  let p := (s t).p
  have pos : 0 < length p := h.bound.separated
  have eq : dot p (field μ p + f) = -μ/length p + dot p f := by
    have d : dot p (field μ p + f) = dot (field μ p) p + dot p f := by
      rw [dot_flip (field μ p)]
      simp [dot,mul_add,Finset.sum_add_distrib]
    rw [d,Solar.work,← length_sq p]
    field_simp
  have v : ∀ i, HasDerivAt (fun u => (s u).v i) ((field μ p+f) i) t := h.velocity
  convert scalar_rate (p := fun u => (s u).p) (q := fun u => (s u).v) h.position v using 1
  unfold p at eq
  rw [eq]; ring

theorem scale_rate : HasDerivAt (fun u => σ μ (s u)) (-k μ (s t) f*σ μ (s t)) t := by
  let p := (s t).p
  let v := (s t).v
  let a := field μ p+f
  have der : ∀ i, HasDerivAt (fun u => (s u).v i) (a i) t := h.velocity
  have cv := scalar_rate (p := fun u => (s u).v) (q := fun u => (s u).v) der der
  have pot := Solar.potential (p := fun u => (s u).p) μ h.position h.bound.separated
  have e : HasDerivAt (fun u => 2*μ/length (s u).p-dot (s u).v (s u).v) (-2*dot v f) t := by
    simp only [mul_div_assoc]
    convert (pot.const_mul 2).sub cv using 1
    have split : dot a v = dot (field μ p) v + dot v f := by
      rw [dot_flip v f]
      simp [a,dot,add_mul,Finset.sum_add_distrib]
    change _ = 2*dot (field μ p) v-(dot a v+dot v a)
    rw [dot_flip v a,split]; ring
  have hs := positive h.bound
  have pos : 0 < 2*μ/length (s t).p-dot (s t).v (s t).v := by
    rw [← energy h.bound]; positivity
  convert e.sqrt pos.ne' using 1
  change _ = -2*dot (s t).v f/(2*σ μ (s t))
  unfold k
  field_simp

theorem mean_rate : HasDerivAt (fun u => mean μ (s u)) (-3*k μ (s t) f*mean μ (s t)) t := by
  convert (h.scale_rate.pow 3).div_const μ using 1
  unfold mean
  norm_num
  ring

theorem radial_energy : σ μ (s t)^2*length (s t).p =
    2*μ-dot (s t).v (s t).v*length (s t).p := by
  rw [energy h.bound,sub_mul,div_mul_cancel₀ _ h.bound.separated.ne']

theorem shape_rates :
    HasDerivAt (fun u => X μ (s u)) (-omega μ (s t)*Y μ (s t)+dx μ (s t) f) t ∧
    HasDerivAt (fun u => Y μ (s u)) (omega μ (s t)*X μ (s t)+dy μ (s t) f) t := by
  have hr := h.bound.separated
  have hm := h.bound.mass
  constructor
  · convert ((h.radius.mul (h.scale_rate.pow 2)).div_const μ).const_sub 1 using 1
    unfold dx R Y omega
    norm_num [Pi.pow_apply]
    ring
  · convert (h.scale_rate.mul h.momentum).div_const μ using 1
    unfold dy omega X R Y
    field_simp
    linear_combination -σ μ (s t)*h.radial_energy

theorem frame_rates (i : Fin 3) :
    HasDerivAt (fun u => Z μ (s u) i) (-omega μ (s t)*W μ (s t) i+dz μ (s t) f i) t ∧
    HasDerivAt (fun u => W μ (s u) i) (omega μ (s t)*Z μ (s t) i+dw μ (s t) f i) t := by
  have hr := h.bound.separated
  have hm := h.bound.mass
  constructor
  · convert ((h.scale_rate.mul h.radius).mul (h.velocity i)).div_const μ using 1
    simp only [dz,W,omega,Z,Pi.mul_apply,field]
    field_simp
    ring
  · convert ((h.position i).div h.radius hr.ne').sub
      ((h.momentum.mul (h.velocity i)).div_const μ) using 1
    simp only [dw,omega,Z,field]
    field_simp
    linear_combination length (s t).p^2 * (s t).v i * h.radial_energy

end Motion

theorem from_system {ι : Type} [Fintype ι] [DecidableEq ι] {μ : ι → ℝ}
    {s : ℝ → ι → State} {t : ℝ} (sys : dynamics μ s t) (i j : ι) (dif : i ≠ j)
    (bound : (State.mk ((s t i).p-(s t j).p) ((s t i).v-(s t j).v)).Bound (μ j+μ i)) :
    Motion (μ j+μ i) (fun u => ⟨(s u i).p-(s u j).p,(s u i).v-(s u j).v⟩)
      (tides μ (fun b => (s t b).p) i j) t := by
  refine ⟨bound,fun k => ((sys.2 i k).1.sub (sys.2 j k).1),?_⟩
  intro k
  have d := (sys.2 i k).2.sub (sys.2 j k).2
  rw [relative μ _ i j dif] at d
  exact d

end Principles.Orbit

