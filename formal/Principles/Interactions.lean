import Principles.Gravity

/-! A finite Newtonian system. Each physical body has one Cartesian state
    at a common epoch. μ=0 denotes a test particle. The equations apply
    while all distinct bodies have positive separation. -/
noncomputable section
namespace Principles

theorem length_neg (p : Vec) : length (-p) = length p := by
  simp [length,dot]

theorem reverse_field (μ : ℝ) (p : Vec) : field μ (-p) = -field μ p := by
  funext i
  simp [field,length_neg]
  ring

/-- Force kernel for a single unordered pair. One root, one reciprocal,
    and one vector common to both bodies, including massless test bodies. -/
def pair (r : Vec) : Vec :=
  let c := (length r*dot r r)⁻¹
  fun i => c*r i

theorem shared_pair (p q : Vec) (μ ν : ℝ) (k : Fin 3) :
    let b := pair (q-p) k
    field ν (p-q) k = ν*b ∧ field μ (q-p) k = -μ*b ∧
    μ*field ν (p-q) k + ν*field μ (q-p) k = 0 := by
  have eq : p-q = -(q-p) := by abel
  rw [eq,reverse_field]
  simp only [pair,field,Pi.neg_apply,← length_sq,div_eq_mul_inv]
  rw [show length (q-p)*length (q-p)^2 = length (q-p)^3 by ring]
  constructor
  · ring
  constructor <;> ring

/-- Relative positions remove every uniform displacement of the origin. -/
theorem translated (μ : ℝ) (p q offset : Vec) :
    field μ ((p+offset)-(q+offset)) = field μ (p-q) := by rw [add_sub_add_right_eq_sub]

variable {ι : Type} [Fintype ι] [DecidableEq ι]

def force (μ : ι → ℝ) (p : ι → Vec) (i : ι) (k : Fin 3) :=
  ∑ j ∈ Finset.univ.erase i, field (μ j) (p i-p j) k

def dynamics (μ : ι → ℝ) (s : ℝ → ι → State) (t : ℝ) :=
  (∀ i j, i ≠ j → 0 < length ((s t i).p-(s t j).p)) ∧
  ∀ i k, HasDerivAt (fun d => (s d i).p k) ((s t i).v k) t ∧
    HasDerivAt (fun d => (s d i).v k) (force μ (fun j => (s t j).p) i k) t

/-- Direct acceleration relative to a central body. The second term is
    the acceleration of that origin under the same external field. -/
def tides (μ : ι → ℝ) (p : ι → Vec) (i sun : ι) (k : Fin 3) :=
  ∑ j ∈ (Finset.univ.erase i).erase sun,
    (field (μ j) (p i-p j) k-field (μ j) (p sun-p j) k)

theorem relative (μ : ι → ℝ) (p : ι → Vec) (i sun : ι) (distinct : i ≠ sun) (k : Fin 3) :
    force μ p i k-force μ p sun k =
      field (μ sun+μ i) (p i-p sun) k+tides μ p i sun k := by
  unfold force tides
  rw [← Finset.add_sum_erase _ _ (Finset.mem_erase.mpr ⟨distinct.symm,Finset.mem_univ sun⟩),
      ← Finset.add_sum_erase _ (fun j => field (μ j) (p sun-p j) k)
        (Finset.mem_erase.mpr ⟨distinct,Finset.mem_univ i⟩),
      Finset.sum_sub_distrib,Finset.erase_right_comm]
  rw [show p sun-p i = -(p i-p sun) by abel,reverse_field]
  simp only [Pi.neg_apply,field]
  ring

/-- Evolution of the displacement from an exact Kepler drift. This is
    an identity of ODEs, with no smallness assumption on the perturbation. -/
theorem perturbation {μ : ι → ℝ} {s : ℝ → ι → State} {t : ℝ}
    (sys : dynamics μ s t) (i sun : ι) (distinct : i ≠ sun)
    {seed : State} (h : seed.Bound (μ sun+μ i)) (k : Fin 3) :
    let p := fun j => (s t j).p
    let m := μ sun+μ i
    HasDerivAt (fun d => (s d i).v k-(s d sun).v k-(h.atDay d).v k)
      (field m (p i-p sun) k-field m (h.atDay t).p k+tides μ p i sun k) t := by
  intro p m
  have hv := ((sys.2 i k).2.sub (sys.2 sun k).2).sub (h.dynamics t k).2.2
  rw [relative μ _ i sun distinct,add_sub_right_comm] at hv
  exact hv

/-- Encke difference. q uses only the displacement and reference
    position. Avoid forming the difference of two nearly equal fields
    or two nearly equal squared distances. -/
def relativeSquare (p δ : Vec) := dot δ (fun i => 2*p i+δ i)/dot p p
def correction (q : ℝ) := q*(3+q*(3+q))/(1+(1+q)*Real.sqrt (1+q))

theorem square_ratio (p δ : Vec) (hp : 0 < length p) :
    1+relativeSquare p δ = (length (p+δ)/length p)^2 := by
  have d : 0 < dot p p := by rw [← length_sq]; positivity
  rw [div_pow,length_sq,length_sq,relativeSquare,← div_self d.ne',← add_div]
  congr 1
  simp only [dot,← Finset.sum_add_distrib,Pi.add_apply]
  apply Finset.sum_congr rfl
  intro i _
  ring

theorem corrected (r : ℝ) (hr : 0 ≤ r) : correction (r^2-1) = r^3-1 := by
  unfold correction
  rw [show 1+(r^2-1) = r^2 by ring,Real.sqrt_sq hr]
  field_simp
  ring

theorem encke (μ : ℝ) (p δ : Vec) (hp : 0 < length p) (hq : 0 < length (p+δ)) (i : Fin 3) :
    field μ (p+δ) i-field μ p i =
      μ/length (p+δ)^3*(correction (relativeSquare p δ)*p i-δ i) := by
  have eq : relativeSquare p δ = (length (p+δ)/length p)^2-1 := by
    linarith [square_ratio p δ hp]
  rw [eq,corrected _ (div_pos hq hp).le]
  simp only [field,Pi.add_apply]
  field_simp
  ring

end Principles
