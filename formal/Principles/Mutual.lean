import Principles.Virial
import Principles.NewtonDrift

/-! All perturbers move. Pull out the relative acceleration of each
    body from the existing barycentric Newtonian equations. -/
noncomputable section
namespace Principles.Revolution
open Orbit Set Finset

variable {ι : Type} [Fintype ι] [DecidableEq ι]

def forcing (m : ι → ℝ) (s : ι → State) (i : ι) :=
  ∑ j ∈ univ.erase i, tide (m j) (s i).p (s j).p

structure System (M : ℝ) (m : ι → ℝ) (s : ℝ → ι → State) (a b : ℝ) : Prop where
  solar : 0 < M
  masses : ∀ i, 0 ≤ m i
  sep : ∀ t ∈ uIcc a b, ∀ i, 0 < length (s t i).p
  distinct : ∀ t ∈ uIcc a b, ∀ i j, j ≠ i → 0 < length ((s t i).p-(s t j).p)
  dp : ∀ t ∈ uIcc a b, ∀ i k, HasDerivAt (fun u => (s u i).p k) ((s t i).v k) t
  dv : ∀ t ∈ uIcc a b, ∀ i k, HasDerivAt (fun u => (s u i).v k)
    (field (M+m i) (s t i).p k+forcing m (s t) i k) t

/-- Barycentric system with the Sun indexed by none. -/
theorem relative_system {μ : Option ι → ℝ} {q : ℝ → Option ι → State} {a b : ℝ}
    (sys : ∀ t ∈ uIcc a b, dynamics μ q t) (solar : 0 < μ none)
    (mass : ∀ i, 0 ≤ μ (some i)) :
    System (μ none) (fun i => μ (some i))
      (fun t i => Tide.relativeState (q t) (some i) none) a b := by
  refine ⟨solar,mass,fun t ht i => (sys t ht).1 (some i) none (by simp),?_,?_,?_⟩
  · intro t ht i j dif
    simp only [Tide.relativeState,sub_sub_sub_cancel_right]
    exact (sys t ht).1 _ _ (by simpa using Ne.symm dif)
  · intro t ht i k
    exact (((sys t ht).2 (some i) k).1.sub ((sys t ht).2 none k).1)
  · intro t ht i k
    have d := (((sys t ht).2 (some i) k).2.sub ((sys t ht).2 none k).2)
    rw [relative μ _ (some i) none (by simp)] at d
    convert d using 2
    have elems : ((univ : Finset (Option ι)).erase (some i)).erase none =
        (univ.erase i).image some := by
      ext x; cases x <;> simp
    rw [forcing,sum_apply,tides,elems,sum_image (fun _ _ _ _ e => Option.some.inj e)]
    apply sum_congr rfl
    intro j _
    simp only [Tide.relativeState,tide,sub_sub_sub_cancel_right,Pi.add_apply]
    rw [← neg_sub (q t none).p (q t (some j)).p,reverse_field]
    simp [sub_eq_add_neg]

def cost (m d L R : ℝ) := Tide.limit m d L R

def beyond (μ ν d t : ℝ) (x y : Band) (l : ℝ) (p q : State) :=
  d*(x.outer+y.outer) < quadraticRadius p (bottom μ x) t-quadraticRadius q (top ν y l) t

structure Crossing (M mi mj H d : ℝ) (ci cj : Band) (p q : State) where
  l : ℝ
  r : ℝ
  left : Floor (M+mi) H ci p l
  right : Floor (M+mj) H cj q r
  start : d < length (p.p-q.p)
  route : ∀ t, |t| ≤ H →
    (∃ h z, |t| ≤ h ∧ -|z| * |t| ≤ dot (p.p-q.p) (p.v-q.v)*t ∧
      Gap h (M/(min l r)^3) (ci.extra mi+cj.extra mj) d (p.p-q.p) z) ∨
    beyond (M+mi) (M+mj) d t ci cj r p q ∨ beyond (M+mj) (M+mi) d t cj ci l q p

structure Separation (M mi mj H d : ℝ) (ci cj : Band) (p q : State) : Prop where
  positive : 0 < d
  apart : ci.inner-cj.outer ≥ d ∨ cj.inner-ci.outer ≥ d ∨
    Nonempty (Crossing M mi mj H d ci cj p q)

structure Test (M : ℝ) (m : ι → ℝ) (p : ι → State) (H : ℝ)
    (c : ι → Band) (d : ι → ι → ℝ) : Prop where
  fit : ∀ i, Fits (c i) (M+m i) H (p i)
  pairs : ∀ i j, j ≠ i → Separation M (m i) (m j) H (d i j) (c i) (c j) (p i) (p j)
  total : ∀ i, (∑ j ∈ univ.erase i, cost (m j) (d i j) (c j).inner (c i).outer) ≤ (c i).w.F

def reserve (c : ι → Band) (d : ι → ι → ℝ) (p : ι → State) (ij : ι × ι) :=
  let i := ij.1
  let j := ij.2
  min (min (length (p i).p-(c i).inner) ((c i).outer-length (p i).p))
    (if j = i then 1 else length ((p i).p-(p j).p)-d i j)

omit [Fintype ι] in
theorem reserve_pos {c : ι → Band} {d : ι → ι → ℝ} {p : ι → State}
    (rings : ∀ i, Within (c i) (p i).p) (gap : ∀ i j, j ≠ i →
      (c i).inner-(c j).outer ≥ d i j ∨ (c j).inner-(c i).outer ≥ d i j ∨
        d i j < length ((p i).p-(p j).p)) : ∀ ij, 0 < reserve c d p ij := by
  rintro ⟨i,j⟩
  refine lt_min (lt_min (sub_pos.mpr (rings i).1) (sub_pos.mpr (rings i).2)) ?_
  dsimp only
  split
  · exact one_pos
  next ne =>
    apply sub_pos.mpr
    have e := abs_le.mp (reverse_triangle (p i).p (p j).p)
    rcases gap i j ne with u|u|u
    · linarith [e.2,(rings i).1,(rings j).2]
    · linarith [e.1,(rings j).1,(rings i).2]
    · exact u

variable {M a b H : ℝ} {m : ι → ℝ} {s : ℝ → ι → State} {c : ι → Band} {d : ι → ι → ℝ}
    (sys : System M m s a b) (test : Test M m (s a) H c d)
include sys test

omit sys in
theorem starting : ∀ ij, 0 < reserve c d (s a) ij := by
  apply reserve_pos (fun i => (test.fit i).initial)
  intro i j dif
  rcases (test.pairs i j dif).apart with l|r|g
  · exact .inl l
  · exact .inr (.inl r)
  exact .inr (.inr (Classical.choice g).start)

omit sys in
theorem force_bound {t : ℝ} (inbox : ∀ ij, 0 ≤ reserve c d (s t) ij) (i : ι) :
    length (forcing m (s t) i) ≤ (c i).w.F := by
  apply (Control.length_sum ..).trans
  apply le_trans _ (test.total i)
  apply sum_le_sum
  intro j hj
  have dif := (mem_erase.mp hj).1
  have bounds := le_min_iff.mp (inbox (i,j))
  have close := bounds.2
  simp only [if_neg dif] at close
  have o := (le_min_iff.mp bounds.1).2
  have r := (le_min_iff.mp (le_min_iff.mp (inbox (j,j))).1).1
  have eq : tide (m j) (s t i).p (s t j).p =
      field (m j) ((s t i).p-(s t j).p)-field (m j) (-(s t j).p) := by
    rw [tide,reverse_field,sub_neg_eq_add]
  rw [eq]
  apply Tide.bound _ _ _ (test.pairs i j dif).positive (c j).pos (sub_nonneg.mp close)
  · rw [length_neg]; exact sub_nonneg.mp r
  · rw [sub_neg_eq_add,sub_add_cancel]; exact sub_nonneg.mp o

end Principles.Revolution



