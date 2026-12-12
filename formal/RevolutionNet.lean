import RevolutionNetData

/-! Recover upper and lower bounds on the real vector sum at the epoch. -/
noncomputable section
namespace Full.Net
open Principles Principles.Revolution Finset
set_option maxHeartbeats 1000000
set_option maxRecDepth 8192

def real (p : QVec) : Vec := fun k => p k

theorem single {m : ℚ} {p : QVec} (ok : encloses m p) :
    length (field m (real p)-real (proxy m p)) ≤ 100*(δ:ℝ) := by
  simp only [encloses,decide_eq_true_eq] at ok
  have data : (0:ℝ) ≤ m ∧ 0 < (scalar p p:ℝ) ∧ (scalar p p:ℝ) ≤ 100^2 ∧
      (0:ℝ) ≤ weight m p ∧ (weight m p:ℝ)^2*(scalar p p:ℝ)^3 ≤ (m:ℝ)^2 ∧
      (m:ℝ)^2 ≤ ((weight m p:ℝ)+(δ:ℝ))^2*(scalar p p:ℝ)^3 := by exact_mod_cast ok
  rw [scalar_correct,← length_sq] at data
  obtain ⟨mn,sq,le,c,lo,hi⟩ := data
  have ep : (0:ℝ) < δ := by norm_num [δ]
  let r := length (real p)
  let a : ℝ := weight m p
  have rp : 0 < r := lt_of_le_of_ne (Real.sqrt_nonneg _) (by intro h; change 0 < r^2 at sq; rw [← h] at sq; norm_num at sq)
  have size : r ≤ 100 := (sq_le_sq₀ rp.le (by norm_num)).mp le
  have cn : 0 ≤ a := c
  have low : a*r^3 ≤ (m:ℝ) := by
    rw [← sq_le_sq₀ (by positivity) mn,mul_pow,← pow_mul,show 3*2=2*3 by decide,pow_mul]
    exact lo
  have high : (m:ℝ) ≤ (a+(δ:ℝ))*r^3 := by
    rw [← sq_le_sq₀ mn (by positivity),mul_pow,← pow_mul,show 3*2=2*3 by decide,pow_mul]
    exact hi
  have err : |a-(m:ℝ)/r^3| ≤ (δ:ℝ) := by
    apply abs_le.mpr
    constructor <;> field_simp <;> linarith [mul_nonneg ep.le (pow_pos rp 3).le]
  have eq : field m (real p)-real (proxy m p) =
      fun k => (a-(m:ℝ)/r^3)*real p k := by
    funext k
    simp only [field,Pi.sub_apply,real,proxy,Rat.cast_mul,Rat.cast_neg,a,r]
    ring
  rw [eq,Control.scaled,mul_comm (100:ℝ)]
  exact mul_le_mul err size rp.le ep.le

theorem total (i : Full.Id) :
    |length (forcing masses initial i)-length (real (estimate i))| ≤ 50*100*(δ:ℝ) := by
  have commute : real (estimate i) = ∑ j ∈ univ.erase i,
      (real (proxy (mass j) (Day.pair i j))+real (proxy (mass j) (seeds j).p)) := by
    funext k
    simp only [real,estimate,sum_apply,Pi.add_apply,Rat.cast_sum,Rat.cast_add]
  apply (reverse_triangle ..).trans
  rw [commute,forcing,← sum_sub_distrib]
  apply (Control.length_sum ..).trans
  apply (sum_le_sum (g := fun _ => 2*(100*(δ:ℝ))) ?_).trans
  · rw [sum_const,card_erase_of_mem (mem_univ i),card_univ,nsmul_eq_mul]
    norm_num [Full.Id]; linarith
  intro j hj
  have ok := pair i j
  simp only [Bool.or_eq_true,decide_eq_true_eq] at ok
  have a := single (ok.resolve_left (mem_erase.mp hj).1.symm)
  have b := single (sun j)
  have eq : real (Day.pair i j) = (initial i).p-(initial j).p := by
    funext k; simp only [real,Day.pair,Pi.sub_apply,Rat.cast_sub]; rfl
  rw [eq] at a
  unfold tide
  rw [add_sub_add_comm,← sub_neg_eq_add]
  apply (triangle ..).trans
  rw [length_neg,two_mul]
  exact add_le_add a b

theorem max_force (i : Full.Id) : length (forcing masses initial i) ≤ (ceiling i:ℝ) := by
  have ok := upper i
  simp only [passes,decide_eq_true_eq] at ok
  have c := (Rat.cast_le (K := ℝ)).mpr ok.1
  have h := (Rat.cast_le (K := ℝ)).mpr ok.2
  push_cast at c h
  rw [scalar_correct,← length_sq] at h
  have le : length (real (estimate i)) ≤ (ceiling i:ℝ)-50*100*(δ:ℝ) :=
    (sq_le_sq₀ (Real.sqrt_nonneg _) (sub_nonneg.mpr c)).mp h
  linarith [(abs_le.mp (total i)).2]

theorem min_force : 25382/10^12 ≤ length (forcing masses initial 5) := by
  have h := (Rat.cast_le (K := ℝ)).mpr lower
  push_cast at h
  rw [scalar_correct,← length_sq] at h
  have le : 25382/10^12+50*100*(δ:ℝ) ≤ length (real (estimate 5)) :=
    (sq_le_sq₀ (by norm_num [δ]) (Real.sqrt_nonneg _)).mp h
  linarith [(abs_le.mp (total 5)).1]
end Full.Net
#print axioms Full.Net.max_force
#print axioms Full.Net.min_force
