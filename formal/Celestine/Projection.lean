import Celestine.Joins

/-! Continuity repair at generation time, keeping the degree fixed.
  For each parity of Chebyshev modes solve for a prescribed value sum
  and a prescribed n²-weighted sum. The latter is a normalized slope.
  This minimizes the Euclidean norm of the coefficient adjustment.
  No claim of minimax physical error follows from that objective. -/
noncomputable section
namespace Celestine.Analytic
open Finset

/-- At x = ±1, split the four constraints into two independent pairs.
    Width is in days. l,r are endpoint corrections and u,v are per day. -/
theorem parity_constraints (l r u v w E O S T : ℝ) (hw : 0 < w) :
    (E-O = l ∧ E+O = r ∧ 2*(T-S)/w = u ∧ 2*(T+S)/w = v) ↔
    (E = (l+r)/2 ∧ O = (r-l)/2 ∧ S = (v-u)*w/4 ∧ T = (v+u)*w/4) := by
  rw [div_eq_iff hw.ne',div_eq_iff hw.ne']
  constructor <;> rintro ⟨h,i,j,k⟩ <;> refine ⟨?_,?_,?_,?_⟩ <;> linarith

def moment (s : Finset ℕ) := ∑ n ∈ s, (n:ℝ)^2
def fourth (s : Finset ℕ) := ∑ n ∈ s, (n:ℝ)^4
def determinant (s : Finset ℕ) := (s.card:ℝ)*fourth s-(moment s)^2
def offset (s : Finset ℕ) (p d : ℝ) :=
  (p*fourth s-d*moment s)/determinant s
def tilt (s : Finset ℕ) (p d : ℝ) :=
  (d*s.card-p*moment s)/determinant s
def repair (s : Finset ℕ) (p d : ℝ) (n : ℕ) :=
  offset s p d+tilt s p d*(n:ℝ)^2

theorem repair_constraints (s : Finset ℕ) (p d : ℝ) (ok : determinant s ≠ 0) :
    (∑ n ∈ s, repair s p d n) = p ∧ (∑ n ∈ s, (n:ℝ)^2*repair s p d n) = d := by
  have rule (n : ℕ) : (n:ℝ)^2*repair s p d n =
      offset s p d*(n:ℝ)^2 + tilt s p d*(n:ℝ)^4 := by unfold repair; ring
  constructor
  · simp only [repair,sum_add_distrib,sum_const,nsmul_eq_mul,← mul_sum]
    change (s.card:ℝ)*offset s p d+tilt s p d*moment s = _
    unfold offset tilt
    field_simp
    unfold determinant
    ring
  · simp only [rule,sum_add_distrib,← mul_sum]
    change offset s p d*moment s+tilt s p d*fourth s = _
    unfold offset tilt
    field_simp
    unfold determinant
    ring

/-- Exact Pythagorean identity. Every competitor meeting both constraints
    incurs the additional sum of squared deviations shown on the right. -/
theorem optimal_repair (s : Finset ℕ) (p d : ℝ) (ok : determinant s ≠ 0)
    (other : ℕ → ℝ) (val : ∑ n ∈ s, other n = p)
    (slope : ∑ n ∈ s, (n:ℝ)^2*other n = d) :
    ∑ n ∈ s, (other n)^2 =
      (∑ n ∈ s, (repair s p d n)^2) + ∑ n ∈ s, (other n-repair s p d n)^2 := by
  let z := fun n => other n-repair s p d n
  obtain ⟨hp,hd⟩ := repair_constraints s p d ok
  have h : ∑ n ∈ s, z n = 0 := by simp only [z,sum_sub_distrib,val,hp,sub_self]
  have k : ∑ n ∈ s, (n:ℝ)^2*z n = 0 := by
    simp only [z,mul_sub,sum_sub_distrib,slope,hd,sub_self]
  have orth : ∑ n ∈ s, repair s p d n*z n = 0 := by
    simp only [repair,add_mul,mul_assoc,sum_add_distrib,← mul_sum,h,k,mul_zero,add_zero]
  rw [← add_zero ((∑ n ∈ s, (repair s p d n)^2) + _),← mul_zero (2:ℝ),← orth,
    mul_sum,← sum_add_distrib,← sum_add_distrib]
  apply sum_congr rfl
  intro n _
  unfold z
  ring

end Celestine.Analytic
