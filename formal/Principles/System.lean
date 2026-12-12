import Principles.Taylor

/-! All orders of the Newtonian initial-value recurrence. The only free
    trajectory data at the centre are the first two position coefficients.
    Theorems refer to derivatives on an open collision-free time interval.
    A finite-step truncation bound is a separate numerical obligation. -/
noncomputable section
namespace Principles.Taylor
open Finset

variable {ι : Type} [Fintype ι] [DecidableEq ι]
abbrev Positions (ι : Type) := ι → Fin 3 → Series
abbrev Weights (ι : Type) := ι → ι → Series

def axis (p : Positions ι) (i j : ι) (k : Fin 3) : Series :=
  fun n t => p i k n t-p j k n t

def distance2 (p : Positions ι) (i j : ι) : Series :=
  fun n t => ∑ k, product (axis p i j k) (axis p i j k) n t

def acceleration (μ : ι → ℝ) (p : Positions ι) (w : Weights ι) (i : ι) (k : Fin 3) : Series :=
  fun n t => ∑ j ∈ univ.erase i, scale (-μ j) (product (axis p i j k) (w i j)) n t

def state (p : Positions ι) (t : ℝ) (i : ι) : State :=
  ⟨fun k => p i k 0 t,fun k => p i k 1 t⟩

/-- Smooth derivative families of a physical solution. The reciprocal
    law is specified only at order zero. Higher orders are forced. -/
structure Kinematics (S : Set ℝ) (p : Positions ι) (w : Weights ι) : Prop where
  domain : IsOpen S
  apart : ∀ t ∈ S, ∀ i j, i ≠ j → 0 < length ((state p t i).p-(state p t j).p)
  smooth : ∀ i k, Valid S (p i k)
  regular : ∀ i j, i ≠ j → Valid S (w i j)
  start : ∀ i j, i ≠ j → ∀ t ∈ S,
    w i j 0 t = (length ((state p t i).p-(state p t j).p)^3)⁻¹

variable {S : Set ℝ} {μ : ι → ℝ} {p : Positions ι} {w : Weights ι}
namespace Kinematics
variable (h : Kinematics S p w)
include h

omit [Fintype ι] [DecidableEq ι] in
theorem separation (i j : ι) : Valid S (distance2 p i j) :=
  Valid.summed (p := fun k => product (axis p i j k) (axis p i j k))
    fun k _ => ((h.smooth i k).sub (h.smooth j k)).prod ((h.smooth i k).sub (h.smooth j k))

omit [Fintype ι] [DecidableEq ι] in
theorem pair_order (i j : ι) (distinct : i ≠ j) (n : ℕ) {t : ℝ} (ht : t ∈ S) :
    w i j (n+1) t = inverseStep (distance2 p i j) (w i j) n t := by
  have eq (s : ℝ) : distance2 p i j 0 s =
      dot ((state p s i).p-(state p s j).p) ((state p s i).p-(state p s j).p) := by
    simp [distance2,dot,axis,product,state]
  refine inverse_step h.domain (h.separation i j) (h.regular i j distinct) ?_ ?_ n ht
  · intro s hs
    rw [eq,← length_sq]
    exact pow_pos (h.apart s hs i j distinct) _
  · intro s hs
    rw [eq,h.start i j distinct _ hs]
    rfl

theorem force_series (i : ι) (k : Fin 3) : Valid S (acceleration μ p w i k) := by
  apply Valid.summed (p := fun j => scale (-μ j) (product (axis p i j k) (w i j)))
  intro j hj
  exact (((h.smooth i k).sub (h.smooth j k)).prod
    (h.regular i j (mem_erase.mp hj).1.symm)).scaled _

theorem force_zero (i : ι) (k : Fin 3) {s : ℝ} (hs : s ∈ S) :
    force μ (fun b => (state p s b).p) i k = acceleration μ p w i k 0 s := by
  unfold force acceleration
  apply sum_congr rfl
  intro j hj
  rw [scale,product,sum_range_one,h.start i j (mem_erase.mp hj).1.symm _ hs]
  simp [axis,state,field,div_eq_mul_inv,mul_assoc]

/-- Every additional smooth acceleration enters the same recurrence.
    No Newtonian trajectory assumption is needed to share pair weights. -/
theorem corrected_order (i : ι) (k : Fin 3) (extra : Series) (valid : Valid S extra)
    (law : ∀ s ∈ S, HasDerivAt (p i k 1)
      (force μ (fun b => (state p s b).p) i k + extra 0 s) s)
    (n : ℕ) {t : ℝ} (ht : t ∈ S) :
    p i k (n+2) t = (acceleration μ p w i k n t + extra n t) / ((n+1:ℕ)*(n+2:ℕ):ℝ) := by
  let total : Series := fun j u => acceleration μ p w i k j u + extra j u
  have smooth : Valid S total := by
    intro j u hu
    unfold total
    rw [mul_add]
    exact (h.force_series i k j u hu).add (valid j u hu)
  have eq : ∀ s ∈ S, D (D (p i k)) 0 s = total 0 s := by
    intro s hs
    have d := (h.smooth i k 1 s hs).unique (law s hs)
    simp only [D,zero_add,Nat.cast_one,one_mul,total]
    rw [d,h.force_zero i k hs]
  have e := unique h.domain (h.smooth i k).diff.diff smooth eq n ht
  unfold total at e
  rw [← e,D,D]
  field_simp

end Kinematics

structure Solution (S : Set ℝ) (μ : ι → ℝ) (p : Positions ι) (w : Weights ι) : Prop
    extends Kinematics S p w where
  orbit : ∀ t ∈ S, dynamics μ (state p) t

namespace Solution
variable (h : Solution S μ p w)
include h

theorem position_order (i : ι) (k : Fin 3) (n : ℕ) {t : ℝ} (ht : t ∈ S) :
    p i k (n+2) t = acceleration μ p w i k n t / ((n+1:ℕ)*(n+2:ℕ):ℝ) := by
  have zero : Valid S (fun _ _ => 0) := by
    intro j u _
    simpa using hasDerivAt_const u (0:ℝ)
  have eq := h.corrected_order (μ := μ) i k _ zero (fun s hs => by
    rw [add_zero]
    exact ((h.orbit s hs).2 i k).2) n ht
  simpa only [add_zero] using eq

/-- A direct constructive uniqueness result at the expansion centre.
    Given the first N positions, the recurrence fixes the next position.
    Input velocities enter only at order one. -/
theorem next_unique {p' : Positions ι} {w' : Weights ι} (h' : Solution S μ p' w')
    {t : ℝ} (ht : t ∈ S) (n : ℕ)
    (same : ∀ i k m, m ≤ n → p i k m t = p' i k m t)
    (weights : ∀ i j, i ≠ j → ∀ m ≤ n, w i j m t = w' i j m t)
    (i : ι) (k : Fin 3) : p i k (n+2) t = p' i k (n+2) t := by
  rw [h.position_order _ _ _ ht,h'.position_order _ _ _ ht]
  congr 1
  apply sum_congr rfl
  intro j hj
  unfold scale product
  congr 1
  apply sum_congr rfl
  intro m hm
  have le : m ≤ n := Nat.le_of_lt_succ (mem_range.mp hm)
  rw [axis,axis,same i k m le,same j k m le,weights i j (mem_erase.mp hj).1.symm _ (Nat.sub_le ..)]

theorem weights_unique {p' : Positions ι} {w' : Weights ι} (h' : Solution S μ p' w')
    {t : ℝ} (ht : t ∈ S) (n : ℕ)
    (same : ∀ i k m, m ≤ n → p i k m t = p' i k m t)
    (i j : ι) (dif : i ≠ j) : w i j n t = w' i j n t := by
  induction n using Nat.strong_induction_on with
  | h n ih =>
    cases n with
    | zero =>
      have he (b : ι) : (state p t b).p = (state p' t b).p :=
        funext fun k => same b k 0 le_rfl
      rw [h.start i j dif _ ht,h'.start i j dif _ ht,he,he]
    | succ n =>
      have pos (m : ℕ) (le : m ≤ n+1) : distance2 p i j m t = distance2 p' i j m t := by
        apply sum_congr rfl
        intro k _
        apply sum_congr rfl
        intro z hz
        have small : z ≤ m := Nat.le_of_lt_succ (mem_range.mp hz)
        have eq (d : ℕ) (hd : d ≤ m) : axis p i j k d t = axis p' i j k d t := by
          unfold axis
          rw [same i k d (hd.trans le),same j k d (hd.trans le)]
        rw [eq z small,eq (m-z) (Nat.sub_le ..)]
      rw [h.pair_order _ _ dif _ ht,h'.pair_order _ _ dif _ ht]
      unfold inverseStep
      rw [pos 0 (by omega)]
      congr 2
      apply sum_congr rfl
      intro z hz
      have small := mem_range.mp hz
      rw [pos (z+1) (by omega),ih (n-z) (by omega)
        (fun i k m hm => same i k m (by omega))]

/-- At the common epoch, *all* Taylor coefficients are determined by
    the initial states and gravitational parameters. No condition on
    any higher derivative, series data or intermediate weights. -/
theorem one_state {p' : Positions ι} {w' : Weights ι} (h' : Solution S μ p' w')
    {t : ℝ} (ht : t ∈ S) (seed : state p t = state p' t)
    (n : ℕ) (i : ι) (k : Fin 3) : p i k n t = p' i k n t := by
  induction n using Nat.strong_induction_on generalizing i k with
  | h n ih =>
    match n with
    | 0 => exact congrArg (fun s : ι → State => (s i).p k) seed
    | 1 => exact congrArg (fun s : ι → State => (s i).v k) seed
    | n+2 =>
      refine h.next_unique h' ht n (fun b l m hm => ih m (by omega) b l) ?_ i k
      intro a b dif m hm
      exact h.weights_unique h' ht m (fun c l j hj => ih j (by omega) c l) a b dif

end Solution
end Principles.Taylor
