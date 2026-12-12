import Principles.Rotor

/-! Two ordinary Horner chains in the same variable −h².
    Each coefficient is the reciprocal of a factorial. The two
    chains are independent and require no powers of h at runtime. -/
noncomputable section
namespace Principles.Rotor
open Complex Finset

def chains (x : ℝ) : ℕ → ℕ → ℝ × ℝ
  | 0, _ => (0,0)
  | 1, k => ((k.factorial:ℝ)⁻¹,0)
  | n+2, k =>
    let q := chains x n (k+2)
    ((k.factorial:ℝ)⁻¹+x*q.1, ((k+1).factorial:ℝ)⁻¹+x*q.2)

def horner (h : ℝ) (n k : ℕ) :=
  let v := chains (-h^2) n k
  (v.1:ℂ)+h*v.2*I

private def sumFrom (h : ℝ) (n k : ℕ) :=
  ∑ j ∈ range n, (h*I)^j / ((k+j).factorial : ℂ)

private theorem next (h : ℝ) (n k : ℕ) :
    sumFrom h (n+1) k = (k.factorial:ℂ)⁻¹+h*I*sumFrom h n (k+1) := by
  unfold sumFrom
  rw [sum_range_succ',Finset.mul_sum,add_comm]
  simp only [pow_zero,Nat.add_zero,one_div]
  congr 1
  apply sum_congr rfl
  intro i _
  rw [show k+(i+1)=k+1+i by omega,pow_succ]
  ring

private theorem shifted (h : ℝ) (n k : ℕ) : horner h n k = sumFrom h n k := by
  match n with
  | 0 => simp [horner,chains,sumFrom]
  | 1 => simp [horner,chains,sumFrom]
  | n+2 =>
    rw [next,next,← shifted h n (k+2)]
    simp only [horner,chains]
    push_cast
    have e : (h*I)^2 = -((h:ℂ)^2) := by rw [mul_pow,I_sq]; ring
    linear_combination -(((chains (-h^2) n (k+2)).1:ℂ)+h*(chains (-h^2) n (k+2)).2*I)*e
termination_by n

theorem real_polynomials (h : ℝ) (n : ℕ) : horner h n 0 = localTurn n h := by
  rw [shifted]
  simp [sumFrom,localTurn]

end Principles.Rotor
