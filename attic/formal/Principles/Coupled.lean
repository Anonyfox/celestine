import Principles.Variation
import Mathlib.Analysis.ODE.Gronwall

/-! Regularity, local existence, uniqueness and sensitivity for the
    complete finite coupled system. Time here is barycentric days. -/
noncomputable section
namespace Principles.Resolved.Flow
open Finset Variation Filter Topology
variable {ι : Type} [Fintype ι] {x : Config ι}

def Separated (x : Config ι) := ∀ i j, i ≠ j → 0 < length (delta x i j)

theorem projection (i : ι) (c : Channel) :
    ContDiffAt ℝ 1 (fun q : Config ι => q i c) x :=
  contDiffAt_pi.mp (contDiffAt_pi.mp contDiffAt_id i) c

theorem displacement (i j : ι) : ContDiffAt ℝ 1 (fun q => delta q i j) x :=
  (projection i .position).sub (projection j .position)

variable [DecidableEq ι] (m : Model ι)

theorem potential (h : Separated x) (i : ι) : ContDiffAt ℝ 1 (fun q => energy m q i) x := by
  apply ContDiffAt.sum
  intro j hj
  have far := h i j (ne_of_mem_erase hj).symm
  exact contDiffAt_const.div (radial (displacement i j) far) far.ne'

theorem monopole (h : Separated x) (i : ι) : ContDiffAt ℝ 1 (fun q => newton m q i) x := by
  apply contDiffAt_pi.mpr
  intro k
  apply ContDiffAt.sum
  intro j hj
  have d := displacement (x := x) i j
  exact invPow 3 (contDiffAt_const.mul (contDiffAt_pi.mp d k)) d (h i j (ne_of_mem_erase hj).symm)

theorem pn_field (h : Separated x) (i : ι) :
    ContDiffAt ℝ 1 (fun q => relativistic m q i) x := by
  apply ContDiffAt.sum
  intro j hj
  exact scale contDiffAt_const (pn (potential m h i) (potential m h j)
    (displacement i j) (h i j (ne_of_mem_erase hj).symm)
    (projection i .velocity) (projection j .velocity) (monopole m h j))

omit [DecidableEq ι] in
theorem body_spin (i : ι) : ContDiffAt ℝ 1 (fun q => rotation m q i) x := by
  apply ContDiffAt.sum
  intro j _
  exact scale ((scalar (projection i .mantle) (projection i (.axis j))).div_const _)
    (projection i (.axis j))

omit [DecidableEq ι] in
theorem interior (i : ι) : ContDiffAt ℝ 1 (fun q => exchange m q i) x :=
  scale contDiffAt_const ((scale contDiffAt_const (projection i .core)).sub (body_spin m i))

theorem extended (h : Separated x) (i j : ι) (ne : i ≠ j) :
    ContDiffAt ℝ 1 (fun q => gravity m q i (delta q j i)) x := by
  unfold gravity
  by_cases z : m.mass i = 0
  · simp only [z,if_true]; exact contDiffAt_const
  simp only [if_neg z]
  have ok : Regular x (fun q => delta q j i) (fun q => axes q i) :=
    ⟨displacement j i,h j i ne.symm,projection i (.axis 0),projection i (.axis 1),projection i (.axis 2)⟩
  apply (moments ok (m.shape i).R (m.shape i).moments).grad.add
  apply ContDiffAt.sum
  intro k hk
  exact bulge_regular _ _ (body_spin m i) (displacement k i)
    ((projection k .velocity).sub (projection i .velocity)) (displacement j i)
    (h k i (ne_of_mem_erase hk)) (h j i ne.symm)

theorem linear_motion (h : Separated x) (i : ι) :
    ContDiffAt ℝ 1 (fun q => acceleration m q i) x := by
  apply ContDiffAt.add
  · apply ((monopole m h i).add (pn_field m h i)).add
    apply ContDiffAt.sum
    intro j hj
    have ne := ne_of_mem_erase hj
    exact scale contDiffAt_const ((extended m h j i ne).sub (extended m h i j ne.symm))
  · unfold dragging
    by_cases z : i = m.sun
    · simp only [if_pos z]; exact contDiffAt_const
    simp only [if_neg z]
    exact spin _ _ (displacement i m.sun) ((projection i .velocity).sub (projection m.sun .velocity))
      (h _ _ z)

theorem torque (h : Separated x) (i : ι) :
    ContDiffAt ℝ 1 (fun q => turning m q i) x := by
  apply ContDiffAt.sum
  intro j hj
  exact scale contDiffAt_const
    (exterior (displacement j i) (extended m h i j (ne_of_mem_erase hj).symm))

theorem regular (h : Separated x) : ContDiffAt ℝ 1 (rhs m) x := by
  apply contDiffAt_pi.mpr
  intro i
  apply contDiffAt_pi.mpr
  intro c
  cases c with
  | position => exact projection i .velocity
  | velocity => exact linear_motion m h i
  | axis j => exact exterior (body_spin m i) (projection i (.axis j))
  | mantle => exact (torque m h i).add (interior m i)
  | core => exact (interior m i).neg

variable {m} {t : ℝ} {w : World ι}

theorem components (h : Solves m w t) : HasDerivAt (pack w) (rhs m (pack w t)) t := by
  apply hasDerivAt_pi.mpr
  intro i
  apply hasDerivAt_pi.mpr
  intro c
  apply hasDerivAt_pi.mpr
  cases c with
  | position => exact h.position i
  | velocity => exact h.velocity i
  | axis j => exact (h.rotation i).axes j
  | mantle => exact (h.rotation i).mantle
  | core => exact (h.rotation i).fluid

theorem unpack (d : HasDerivAt (pack w) (rhs m (pack w t)) t)
    (far : ∀ i j, i ≠ j → (m.shape i).R < length (delta (pack w t) j i)) :
    Solves m w t := by
  have c (i : ι) (a : Channel) := hasDerivAt_pi.mp (hasDerivAt_pi.mp (hasDerivAt_pi.mp d i) a)
  exact ⟨fun i j ne => (m.shape j).validRadius.trans (far j i ne.symm),far,
    fun i => c i .position,fun i => c i .velocity,
    fun i => ⟨fun k => c i (.axis k),c i .mantle,c i .core⟩⟩

def Solution (m : Model ι) (a : ℝ → Config ι) (t : ℝ) :=
  ∀ᶠ u in 𝓝 t, HasDerivAt a (rhs m (a u)) u

theorem exists_local (m : Model ι) (h : Separated x) (t : ℝ) :
    ∃ a : ℝ → Config ι, a t = x ∧ Solution m a t := by
  obtain ⟨a,init,ε,pos,d⟩ :=
    (regular m h).exists_forall_mem_closedBall_exists_eq_forall_mem_Ioo_hasDerivAt₀ t
  exact ⟨a,init,Filter.eventually_of_mem (Ioo_mem_nhds (by linarith : t-ε < t)
    (by linarith : t < t+ε)) d⟩

theorem unique {a b : ℝ → Config ι} (h : Separated (a t))
    (p : Solution m a t) (q : Solution m b t) (start : a t = b t) :
    a =ᶠ[𝓝 t] b := by
  obtain ⟨K,s,openAt,L⟩ := (regular m h).exists_lipschitzOnWith
  exact ODE_solution_unique_of_eventually (v := fun _ => rhs m) (s := fun _ => s)
    (Eventually.of_forall fun _ => L)
    (p.and (p.self_of_nhds.continuousAt.eventually_mem openAt))
    (q.and (q.self_of_nhds.continuousAt.eventually_mem (start ▸ openAt))) start

/-- An explicit criterion for a candidate convex step region in all
    position, velocity, orientation and momentum coordinates together. -/
theorem variation {s : Set (Config ι)} (region : Convex ℝ s) {K : ℝ}
    (clear : ∀ y ∈ s, Separated y) (bound : ∀ y ∈ s, ‖fderiv ℝ (rhs m) y‖ ≤ K)
    {y : Config ι} (a : x ∈ s) (b : y ∈ s) :
    ‖rhs m y-rhs m x‖ ≤ K*‖y-x‖ :=
  region.norm_image_sub_le_of_norm_fderiv_le
    (fun z hz => (regular m (clear z hz)).differentiableAt le_rfl) bound a b

end Principles.Resolved.Flow
