import Principles.PairGap
import Principles.TidalWork

/-! Simultaneous radial envelopes for bodies in one inertial frame.
    M denotes the central GM, m i the individual GM including zero.
    The position and velocity of each body are measured from the centre. -/
noncomputable section
namespace Principles.Revolution
open Orbit Set Finset

structure Band where
  w : Envelope
  inner : ℝ
  outer : ℝ
  pos : 0 < inner

def Band.speed (b : Band) := b.w.V*b.w.hi
def Band.extra (b : Band) (m : ℝ) := b.w.F+m/b.inner^2

structure Fits (c : Band) (μ H : ℝ) (s : State) : Prop where
  start : s.Bound μ
  room : c.w.Fits start H
  lower : c.inner*c.w.hi^2 < μ*(1-c.w.E)
  upper : μ*(1+c.w.E) < c.outer*c.w.lo^2

def Within (c : Band) (p : Vec) := c.inner < length p ∧ length p < c.outer

theorem Fits.radius {c : Band} {μ H : ℝ} {s : State} (h : Fits c μ H s)
    {q : State} (hq : q.Bound μ) (lo : c.w.lo ≤ σ μ q)
    (hi : σ μ q ≤ c.w.hi) (ecc : q.eccentricity μ < c.w.E) : Within c q.p := by
  have e : hq.shape.e < c.w.E := ecc
  have r := (match_clock hq).2.1
  have l := hq.shape.lower 0
  have u := hq.shape.upper 0
  simp [Ellipse.radius] at l u
  have hp := hq.mass
  rw [R,div_eq_iff hp.ne'] at r
  have p := hq.separated
  constructor
  · apply lt_of_mul_lt_mul_right _ (sq_nonneg c.w.hi)
    linarith [h.lower,mul_le_mul_of_nonneg_right (show 1-c.w.E ≤ hq.shape.x by linarith) hp.le,
      mul_le_mul_of_nonneg_left (pow_le_pow_left₀ (positive hq).le hi 2) p.le]
  · apply lt_of_mul_lt_mul_right _ (sq_nonneg c.w.lo)
    linarith [h.upper,mul_le_mul_of_nonneg_right (show hq.shape.x ≤ 1+c.w.E by linarith) hp.le,
      mul_le_mul_of_nonneg_left (pow_le_pow_left₀ c.w.lp.le lo 2) p.le]

theorem Fits.initial {c : Band} {μ H : ℝ} {s : State} (h : Fits c μ H s) :
    Within c s.p := by
  have v := mul_nonneg (mul_nonneg c.w.v0 c.w.f0) (abs_nonneg H)
  exact h.radius h.start (by linarith [h.room.lower]) (by linarith [h.room.upper])
    (by change h.start.shape.e < _; linarith [h.room.inside,mul_nonneg c.w.u0 (abs_nonneg H)])

theorem Fits.sub {c : Band} {μ H a b : ℝ} {s : State} (h : Fits c μ H s)
    (le : |b-a| ≤ H) : c.w.Fits h.start (b-a) := by
  have size := le.trans (le_abs_self H)
  have f := mul_le_mul_of_nonneg_left size (mul_nonneg c.w.v0 c.w.f0)
  have u := mul_le_mul_of_nonneg_left size c.w.u0
  constructor <;> linarith [h.room.lower,h.room.upper,h.room.inside]

/-- First exit among finitely many continuous constraints. -/
theorem simultaneous {ι : Type} [Finite ι] {a b : ℝ} (m : ι → ℝ → ℝ)
    (cont : ∀ i, ContinuousOn (m i) (uIcc a b)) (start : ∀ i, 0 < m i a)
    (step : ∀ t ∈ uIcc a b, (∀ u ∈ uIcc a t, ∀ i, 0 ≤ m i u) → ∀ i, 0 < m i t) :
    ∀ t ∈ uIcc a b, ∀ i, 0 < m i t := by
  intro t ht i
  classical
  by_contra! neg
  let bad := ⋃ j, uIcc a b ∩ (m j) ⁻¹' ({0} : Set ℝ)
  have cross {u : ℝ} (hu : u ∈ uIcc a b) (j : ι) (low : m j u ≤ 0) :
      ∃ v ∈ uIcc a u, v ∈ bad := by
    obtain ⟨v,hv,eq⟩ := intermediate_value_uIcc ((cont j).mono (uIcc_subset_uIcc_left hu))
      (mem_uIcc.mpr (.inr ⟨low,(start j).le⟩))
    exact ⟨v,hv,mem_iUnion.mpr ⟨j,uIcc_subset_uIcc_left hu hv,eq⟩⟩
  have cp : IsCompact bad := isCompact_uIcc.of_isClosed_subset
    (isClosed_iUnion_of_finite fun j =>
      (cont j).preimage_isClosed_of_isClosed isClosed_Icc isClosed_singleton)
    (iUnion_subset fun _ => inter_subset_left)
  obtain ⟨v,_,hv⟩ := cross ht i neg
  obtain ⟨y,hy,least⟩ := cp.exists_isMinOn ⟨v,hv⟩ (show ContinuousOn (fun u => |u-a|) bad by fun_prop)
  obtain ⟨j,hj,eq⟩ := mem_iUnion.mp hy
  have prior (u : ℝ) (hu : u ∈ uIcc a y) (l : ι) : 0 ≤ m l u := by
    by_contra! below
    have inside := uIcc_subset_uIcc_left hj hu
    obtain ⟨z,hz,ez⟩ := intermediate_value_uIcc ((cont l).mono
      (uIcc_subset_uIcc_left inside)) (mem_uIcc.mpr (.inr ⟨below.le,(start l).le⟩))
    have ne : z ≠ u := by rintro rfl; linarith
    have bz : z ∈ bad := mem_iUnion.mpr ⟨l,uIcc_subset_uIcc_left inside hz,ez⟩
    exact ((Control.earlier hz ne).trans_le (abs_sub_left_of_mem_uIcc hu)).not_ge (least bz)
  exact (step y hj prior j).ne' eq

end Principles.Revolution
