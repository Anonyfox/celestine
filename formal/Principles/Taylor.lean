import Principles.Interactions
import Mathlib.Analysis.SpecialFunctions.Sqrt

/-! Local Taylor coefficients computed from the current state, never
    orbit-specific data. f n t represents f⁽ⁿ⁾(t)/n! on an open interval.
    Orders may be generated successively at one expansion centre. -/
noncomputable section
namespace Principles.Taylor
open Finset Filter Topology

abbrev Series := ℕ → ℝ → ℝ

def Valid (S : Set ℝ) (f : Series) :=
  ∀ n t, t ∈ S → HasDerivAt (f n) ((n+1:ℕ)*f (n+1) t) t

def D (f : Series) : Series := fun n t => (n+1:ℕ)*f (n+1) t
def scale (a : ℝ) (f : Series) : Series := fun n t => a*f n t
def product (f g : Series) : Series := fun n t =>
  ∑ i ∈ range (n+1), f i t*g (n-i) t

variable {S : Set ℝ} {f g : Series}

theorem unique (domain : IsOpen S) (hf : Valid S f) (hg : Valid S g)
    (eq : ∀ t ∈ S, f 0 t = g 0 t) (n : ℕ) {t : ℝ} (ht : t ∈ S) : f n t = g n t := by
  induction n generalizing t with
  | zero => exact eq _ ht
  | succ n ih =>
    have h : f n =ᶠ[𝓝 t] g n := Filter.mem_of_superset (domain.mem_nhds ht) fun x hx => ih hx
    exact mul_left_cancel₀ (by positivity : ((n+1:ℕ):ℝ) ≠ 0)
      ((hf n t ht).unique ((hg n t ht).congr_of_eventuallyEq h))

theorem Valid.diff (hf : Valid S f) : Valid S (D f) := by
  intro n t ht
  unfold D
  convert (hf (n+1) t ht).const_mul ((n+1:ℕ):ℝ) using 1

theorem Valid.scaled (hf : Valid S f) (a : ℝ) : Valid S (scale a f) := by
  intro n t ht
  unfold scale
  convert (hf n t ht).const_mul a using 1
  ring

theorem Valid.summed {ι : Type} {s : Finset ι} {p : ι → Series}
    (h : ∀ i ∈ s, Valid S (p i)) : Valid S (fun n t => ∑ i ∈ s, p i n t) := by
  intro n t ht
  rw [mul_sum]
  exact HasDerivAt.fun_sum fun i hi => h i hi n t ht

theorem Valid.sub (hf : Valid S f) (hg : Valid S g) :
    Valid S (fun n t => f n t-g n t) := by
  intro n t ht
  rw [mul_sub]
  exact (hf n t ht).sub (hg n t ht)

/-- Index the Leibniz rule so the first term cannot reference a
    negative order. The zero factor supplies both missing endpoints. -/
theorem weighted (f g : Series) (n : ℕ) (t : ℝ) :
    product (D f) g n t =
      ∑ i ∈ range (n+1+1), (i:ℝ)*f i t*g (n+1-i) t := by
  rw [sum_range_succ']
  simp [product,D]

theorem Valid.prod (hf : Valid S f) (hg : Valid S g) : Valid S (product f g) := by
  intro n t ht
  have hh : HasDerivAt (product f g n) (product (D f) g n t + product f (D g) n t) t := by
    unfold product
    rw [← sum_add_distrib]
    apply HasDerivAt.fun_sum
    intro i _
    exact (hf i _ ht).mul (hg (n-i) _ ht)
  convert hh using 1
  rw [weighted]
  have right : product f (D g) n t =
      ∑ i ∈ range (n+1+1), f i t*((n+1-i:ℕ)*g (n+1-i) t) := by
    rw [sum_range_succ]
    simp only [Nat.sub_self,Nat.cast_zero,zero_mul,mul_zero,add_zero]
    apply sum_congr rfl
    intro i hi
    have := mem_range.mp hi
    rw [show n+1-i = n-i+1 by omega]
    rfl
  rw [right,← sum_add_distrib,product,mul_sum]
  apply sum_congr rfl
  intro i hi
  rw [Nat.cast_sub (by have := mem_range.mp hi; omega)]
  ring

/-- 2 q w′ = −3 q′ w for w = q^(-3/2), q the positive squared
    distance. Establish the differential identity by direct calculus. -/
theorem power_law (domain : IsOpen S) (hq : Valid S f) (hw : Valid S g)
    (pos : ∀ t ∈ S, 0 < f 0 t) (inverse : ∀ t ∈ S, g 0 t = (Real.sqrt (f 0 t)^3)⁻¹)
    (n : ℕ) {t : ℝ} (ht : t ∈ S) :
    2*product f (D g) n t = -3*product (D f) g n t := by
  refine unique domain ((hq.prod hw.diff).scaled 2) ((hq.diff.prod hw).scaled (-3)) ?_ n ht
  intro u hu
  have p := pos u hu
  have hs : 0 < Real.sqrt (f 0 u) := Real.sqrt_pos.mpr p
  have eq : g 0 =ᶠ[𝓝 u] ((fun x => Real.sqrt (f 0 x))^3)⁻¹ :=
    Filter.mem_of_superset (domain.mem_nhds hu) fun x h => inverse x h
  have v := (hw 0 u hu).unique
    (((((hq 0 u hu).sqrt p.ne').pow 3).inv (by simp; positivity)).congr_of_eventuallyEq eq)
  norm_num [Pi.pow_apply] at v
  norm_num [scale,product,D,inverse u hu,v]
  have hh := Real.sq_sqrt p.le
  field_simp
  linear_combination 1*f 1 u * hh

/-- One root for the whole pair at the centre. Order n+1 uses only
    w₀ through wₙ. No root evaluations in the recurrence. -/
def inverseStep (q w : Series) (n : ℕ) (t : ℝ) :=
  -(∑ i ∈ range (n+1), (2*((n+1:ℕ):ℝ)+(i+1:ℕ))*q (i+1) t*w (n-i) t) /
    (2*((n+1:ℕ):ℝ)*q 0 t)

theorem inverse_step (domain : IsOpen S) (hq : Valid S f) (hw : Valid S g)
    (pos : ∀ t ∈ S, 0 < f 0 t) (inverse : ∀ t ∈ S, g 0 t = (Real.sqrt (f 0 t)^3)⁻¹)
    (n : ℕ) {t : ℝ} (ht : t ∈ S) : g (n+1) t = inverseStep f g n t := by
  have h := power_law domain hq hw pos inverse n ht
  have split : product f (D g) n t =
      (∑ i ∈ range (n+1), f (i+1) t*((n-i:ℕ)*g (n-i) t))+
        f 0 t*((n+1:ℕ)*g (n+1) t) := by
    unfold product
    rw [sum_range_succ',sum_range_succ (fun i => f (i+1) t*((n-i:ℕ)*g (n-i) t))]
    simp only [Nat.sub_self,Nat.cast_zero,zero_mul,mul_zero,add_zero,Nat.sub_zero]
    congr 1
    apply sum_congr rfl
    intro i hi
    have := mem_range.mp hi
    unfold D
    rw [show n-(i+1)+1 = n-i by omega]
  rw [split,product] at h
  unfold inverseStep
  have p := pos t ht
  rw [eq_div_iff (by positivity)]
  have sum :
      (∑ i ∈ range (n+1), (2*((n+1:ℕ):ℝ)+(i+1:ℕ))*f (i+1) t*g (n-i) t) =
       2*(∑ i ∈ range (n+1), f (i+1) t*((n-i:ℕ)*g (n-i) t))+
       3*(∑ i ∈ range (n+1), D f i t*g (n-i) t) := by
    rw [mul_sum,mul_sum,← sum_add_distrib]
    apply sum_congr rfl
    intro i hi
    rw [Nat.cast_sub (by have := mem_range.mp hi; omega),D]
    push_cast
    ring
  rw [sum]
  linarith

end Principles.Taylor
