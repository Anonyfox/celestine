import Principles.Taylor
import Mathlib.Analysis.Calculus.Deriv.MeanValue

/-! Local truncation for either time direction. The only required bound
    is on the first omitted normalized derivative over the whole step.
    A small value at the expansion centre alone is insufficient. -/
noncomputable section
namespace Principles.Taylor
open Set Finset

def predict (f : Series) (n : ℕ) (target centre : ℝ) :=
  ∑ j ∈ range (n+1), (target-centre)^j*f j centre

variable {S : Set ℝ} {f : Series}

theorem diagonal (f : Series) (n : ℕ) (t : ℝ) : predict f n t t = f 0 t := by
  induction n with
  | zero => simp [predict]
  | succ n ih =>
    unfold predict at ih ⊢
    rw [sum_range_succ,ih]
    simp

theorem telescope (hf : Valid S f) (n : ℕ) (y : ℝ) {x : ℝ} (hx : x ∈ S) :
    HasDerivAt (predict f n y) (((n+1:ℕ):ℝ)*(y-x)^n*f (n+1) x) x := by
  induction n with
  | zero =>
    rw [show predict f 0 y = f 0 by funext t; simp [predict]]
    simpa using hf 0 x hx
  | succ n ih =>
    have step : predict f (n+1) y = fun s => predict f n y s+(y-s)^(n+1)*f (n+1) s := by
      funext s
      unfold predict
      rw [sum_range_succ]
    rw [step]
    convert ih.add ((((hasDerivAt_id' x).const_sub y).pow (n+1)).mul (hf (n+1) x hx)) using 1
    simp only [Pi.pow_apply,Nat.add_sub_cancel,Nat.cast_add,Nat.cast_one]
    ring

theorem witness {F G d e : ℝ → ℝ} {x y : ℝ} (h : x ≠ y)
    (df : ∀ t ∈ uIcc x y, HasDerivAt F (d t) t)
    (dg : ∀ t ∈ uIcc x y, HasDerivAt G (e t) t) :
    ∃ t ∈ uIcc x y, t ≠ y ∧ (G y-G x)*d t = (F y-F x)*e t := by
  rcases h.lt_or_gt with lt|lt
  · rw [uIcc_of_le lt.le] at *
    obtain ⟨t,ht,eq⟩ := exists_ratio_hasDerivAt_eq_ratio_slope F d lt
      (fun s hs => (df s hs).continuousAt.continuousWithinAt)
      (fun s hs => df s (Ioo_subset_Icc_self hs)) G e
      (fun s hs => (dg s hs).continuousAt.continuousWithinAt)
      (fun s hs => dg s (Ioo_subset_Icc_self hs))
    exact ⟨t,Ioo_subset_Icc_self ht,ht.2.ne,eq⟩
  · rw [uIcc_of_ge lt.le] at *
    obtain ⟨t,ht,eq⟩ := exists_ratio_hasDerivAt_eq_ratio_slope F d lt
      (fun s hs => (df s hs).continuousAt.continuousWithinAt)
      (fun s hs => df s (Ioo_subset_Icc_self hs)) G e
      (fun s hs => (dg s hs).continuousAt.continuousWithinAt)
      (fun s hs => dg s (Ioo_subset_Icc_self hs))
    exact ⟨t,Ioo_subset_Icc_self ht,ht.1.ne',by linarith⟩

theorem remainder (hf : Valid S f) (n : ℕ) (x y : ℝ) (inside : uIcc x y ⊆ S) :
    ∃ t ∈ uIcc x y, f 0 y-predict f n y x = (y-x)^(n+1)*f (n+1) t := by
  by_cases same : x = y
  · subst y
    exact ⟨x,left_mem_uIcc,by simp [diagonal]⟩
  let G := fun s => (y-s)^(n+1)
  let c := fun s => ((n+1:ℕ):ℝ)*(y-s)^n
  have dg (s : ℝ) (_ : s ∈ uIcc x y) : HasDerivAt G (-c s) s := by
    simpa [G,c] using ((hasDerivAt_id' s).const_sub y).pow (n+1)
  obtain ⟨t,ht,hne,h⟩ := witness (F := predict f n y) (d := fun s => c s*f (n+1) s)
    (e := fun s => -c s) same (fun s hs => telescope hf n y (inside hs)) dg
  have nz : c t ≠ 0 := mul_ne_zero (by positivity) (pow_ne_zero _ (sub_ne_zero.mpr hne.symm))
  simp only [G,sub_self,zero_pow (Nat.succ_ne_zero n),diagonal] at h
  exact ⟨t,ht,mul_right_cancel₀ nz (by linarith)⟩

theorem error (hf : Valid S f) (n : ℕ) (x y M : ℝ) (inside : uIcc x y ⊆ S)
    (bound : ∀ t ∈ uIcc x y, |f (n+1) t| ≤ M) :
    |f 0 y-predict f n y x| ≤ |y-x|^(n+1)*M := by
  obtain ⟨t,ht,h⟩ := remainder hf n x y inside
  rw [h,abs_mul,abs_pow]
  exact mul_le_mul_of_nonneg_left (bound t ht) (by positivity)

/-- Use the same coefficients for speed and position. At order n in
    velocity the required last position coefficient is n+1. -/
theorem derivative (f : Series) (n : ℕ) (x y : ℝ) :
    HasDerivAt (fun t => predict f (n+1) t x) (predict (D f) n y x) y := by
  have eq : (fun t => predict f (n+1) t x) =
      fun t => (∑ j ∈ range (n+1), (t-x)^(j+1)*f (j+1) x)+f 0 x := by
    funext t
    unfold predict
    rw [sum_range_succ']
    simp
  rw [eq]
  apply HasDerivAt.add_const
  apply HasDerivAt.fun_sum
  intro j _
  convert (((hasDerivAt_id' y).sub_const x).pow (j+1)).mul_const (f (j+1) x) using 1
  simp only [D,Nat.add_sub_cancel]
  ring

end Principles.Taylor
