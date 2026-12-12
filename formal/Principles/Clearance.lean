import Principles.Tide
import Principles.CertifiedDrift

/-! Initial-data-only test for perturbing forces in a Newtonian
    system. Choose any travel radii B and certify them simultaneously.
    The input μ includes massless test particles. -/
noncomputable section
namespace Principles.Tide
open Control Finset Set
variable {ι : Type} [Fintype ι] [DecidableEq ι]

def lower (p : ι → State) (B : ι → ℝ) (i j : ι) :=
  length ((p i).p-(p j).p)-(B i+B j)
def upper (p : ι → State) (B : ι → ℝ) (i j : ι) :=
  length ((p i).p-(p j).p)+(B i+B j)
def pull (μ : ι → ℝ) (p : ι → State) (B : ι → ℝ) (i : ι) :=
  ∑ j ∈ univ.erase i, |μ j| / lower p B i j^2
def perturbing (μ : ι → ℝ) (p : ι → State) (B : ι → ℝ) (i o : ι) :=
  ∑ j ∈ (univ.erase i).erase o, limit (μ j) (lower p B i j) (lower p B o j) (upper p B i o)

structure Clear (μ : ι → ℝ) (p : ι → State) (B : ι → ℝ) (t : ℝ) : Prop where
  gap : ∀ i j, j ≠ i → 0 < lower p B i j
  travel : ∀ i, |t| * length (p i).v+|t|^2/2*pull μ p B i < B i

omit [Fintype ι] [DecidableEq ι] in
theorem extent {p q : ι → State} {B : ι → ℝ}
    (inside : ∀ i, length ((q i).p-(p i).p) < B i) (i j : ι) :
    lower p B i j ≤ length ((q i).p-(q j).p) ∧ length ((q i).p-(q j).p) ≤ upper p B i j := by
  have le := reverse_triangle ((q i).p-(q j).p) ((p i).p-(p j).p)
  rw [show (q i).p-(q j).p-((p i).p-(p j).p) =
    (q i).p-(p i).p-((q j).p-(p j).p) by abel] at le
  have b := abs_le.mp (le.trans ((triangle ..).trans (add_le_add (inside i).le (inside j).le)))
  unfold lower upper
  constructor <;> linarith [b.1,b.2]

variable {μ B : ι → ℝ} {a b : ℝ} {s : ℝ → ι → State}
  (clear : Clear μ (s a) B (b-a)) (sys : ∀ t ∈ uIcc a b, dynamics μ s t)
include sys clear

theorem travel (t : ℝ) (ht : t ∈ uIcc a b) (i : ι) :
    length ((s t i).p-(s a i).p) < B i := by
  let V := fun j => length (s a j).v+|b-a| * pull μ (s a) B j+1
  have ok := joint (x := a) (y := b) (r := fun j u => (s u j).p-(s a j).p)
      (v := fun j u => (s u j).v) (a := fun j u => force μ (fun k => (s u k).p) j)
      (fun j u hu k => ((sys u hu).2 j k).1.sub_const ((s a j).p k))
      (fun j u hu k => ((sys u hu).2 j k).2)
      B V (pull μ (s a) B) (fun j => sum_nonneg fun _ _ => by positivity)
      (fun u _ inside j => by
        dsimp only
        rw [vector_force]
        apply (length_sum ..).trans
        apply sum_le_sum
        intro k hk
        exact magnitude (μ k) _ _ (clear.gap j k (mem_erase.mp hk).1)
          (extent (p := s a) (q := s u) (B := B) (fun l => (inside l).1) j k).1)
      (fun j => by unfold V; linarith)
      (fun j => by
        have zero : length ((s a j).p-(s a j).p) = 0 := by simp [length,dot]
        simpa only [zero,zero_add] using clear.travel j)
  exact (ok t ht i).1

theorem force_limit (i o : ι) (t : ℝ) (ht : t ∈ uIcc a b) :
    length (tides μ (fun j => (s t j).p) i o) ≤ perturbing μ (s a) B i o := by
  let p := fun j => (s t j).p
  have inside := travel clear sys t ht
  have sep := extent (p := s a) (q := s t) inside
  have eq : tides μ p i o = ∑ j ∈ (univ.erase i).erase o,
      (field (μ j) (p i-p j)-field (μ j) (p o-p j)) := by
    funext k
    rw [sum_apply]; rfl
  change length (tides μ p i o) ≤ _
  rw [eq]
  apply (length_sum ..).trans
  apply sum_le_sum
  intro j hj
  obtain ⟨notOrigin,other⟩ := mem_erase.mp hj
  apply bound (μ j) _ _ (clear.gap i j (mem_erase.mp other).1)
    (clear.gap o j notOrigin) (sep i j).1 (sep o j).1
  rw [sub_sub_sub_cancel_right]
  exact (sep i o).2

end Principles.Tide

