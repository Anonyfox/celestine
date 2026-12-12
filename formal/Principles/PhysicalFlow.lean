import Principles.Coupled

/-! Initial data are a single simultaneous state per physical centre.
    The local solution is physical. A right-handed frame stays one,
    and all pairwise exterior inequalities persist on some open interval. -/
noncomputable section
namespace Principles.Resolved.Flow
open Attitude Filter Topology Set

def Oriented {ι : Type} (x : Config ι) := ∀ i,
  (∀ j k, dot (x i (.axis j)) (x i (.axis k)) = if j = k then 1 else 0) ∧
  cross (x i (.axis 0)) (x i (.axis 1)) = x i (.axis 2)

def Exterior {ι : Type} (m : Model ι) (x : Config ι) :=
  ∀ i j, i ≠ j → (m.shape i).R < length (delta x j i)

private theorem constant {t : ℝ} {f : ℝ → ℝ} (h : ∀ᶠ u in 𝓝 t, HasDerivAt f 0 u) :
    ∀ᶠ u in 𝓝 t, f u = f t := by
  obtain ⟨r,hr,d⟩ := Metric.eventually_nhds_iff_ball.mp h
  have conn : IsPreconnected (Metric.ball t r) := by rw [Real.ball_eq_Ioo]; exact isPreconnected_Ioo
  exact eventually_of_mem (Metric.ball_mem_nhds t hr) fun u hu =>
    Metric.isOpen_ball.is_const_of_deriv_eq_zero conn
      (fun z hz => (d z hz).differentiableAt.differentiableWithinAt)
      (fun z hz => (d z hz).deriv) hu (Metric.mem_ball_self hr)

private theorem handed {p q r : ℝ → Vec} {u : ℝ} {w : Vec}
    (a : Tangent p (cross w (p u)) u) (b : Tangent q (cross w (q u)) u)
    (c : Tangent r (cross w (r u)) u) :
    let d := fun v => cross (p v) (q v)-r v
    HasDerivAt (fun v => dot (d v) (d v)) 0 u := by
  intro d
  have j : Tangent d (cross w (d u)) u := by
    have eq : cross w (d u) =
        cross (cross w (p u)) (q u)+cross (p u) (cross w (q u))-cross w (r u) := by
      funext i; fin_cases i <;> simp [d,cross,area,Matrix.vecHead,Matrix.vecTail] <;> ring
    rw [eq]; exact (a.exterior b).diff c
  exact rigid j j

private theorem null (p q : Vec) (z : dot (p-q) (p-q) = 0) : p = q := by
  have d : ∀ i, (p-q) i*(p-q) i = 0 :=
    fun i => (Finset.sum_eq_zero_iff_of_nonneg (fun _ _ => mul_self_nonneg _)).mp z i (Finset.mem_univ _)
  funext i
  exact sub_eq_zero.mp (mul_self_eq_zero.mp (d i))

variable {ι : Type} [Fintype ι] [DecidableEq ι] {m : Model ι} {x : Config ι}
    {a : ℝ → Config ι} {t : ℝ}

theorem preserve (path : Solution m a t) (initial : Oriented (a t)) :
    ∀ᶠ u in 𝓝 t, Oriented (a u) := by
  have d : ∀ᶠ u in 𝓝 t, ∀ i j, Tangent (fun v => a v i (.axis j))
      (cross (rotation m (a u) i) (a u i (.axis j))) u := by
    filter_upwards [path] with u hu i j
    exact hasDerivAt_pi.mp (hasDerivAt_pi.mp (hasDerivAt_pi.mp hu i) (.axis j))
  unfold Oriented
  apply eventually_all.mpr
  intro i
  apply Eventually.and
  · apply eventually_all.mpr; intro j
    apply eventually_all.mpr; intro k
    rw [← (initial i).1 j k]
    exact constant (d.mono fun u h => rigid (h i j) (h i k))
  · have eq := constant (d.mono fun u h => handed (h i 0) (h i 1) (h i 2))
    filter_upwards [eq] with u h
    apply null
    simpa [(initial i).2,dot] using h

theorem clear (path : Solution m a t) (initial : Exterior m (a t)) :
    ∀ᶠ u in 𝓝 t, Exterior m (a u) := by
  unfold Exterior
  apply eventually_all.mpr; intro i
  apply eventually_all.mpr; intro j
  by_cases e : i = j
  · exact Eventually.of_forall fun _ h => (h e).elim
  have r := initial i j e
  have c := (Variation.radial (displacement j i) ((m.shape i).validRadius.trans r)).continuousAt
  have p := c.comp path.self_of_nhds.continuousAt
  exact (p.eventually (Ioi_mem_nhds r)).mono fun u hu _ => hu

private def world (a : ℝ → Config ι) (seed : Oriented x) : World ι := by
  classical
  exact ⟨fun u i => ⟨a u i .position,a u i .velocity⟩,fun u i =>
    ⟨if h : Oriented (a u) then ⟨fun j => a u i (.axis j),(h i).1,(h i).2⟩
      else ⟨fun j => x i (.axis j),(seed i).1,(seed i).2⟩,a u i .mantle,a u i .core⟩⟩

omit [Fintype ι] [DecidableEq ι] in
private theorem repack (a : ℝ → Config ι) (seed : Oriented x) (ok : Oriented (a t)) :
    pack (world a seed) t = a t := by
  funext i c
  cases c <;> simp [pack,world,ok]

theorem realizable (t : ℝ) (seed : Oriented x) (far : Exterior m x) :
    ∃ w : World ι, pack w t = x ∧ ∀ᶠ u in 𝓝 t, Solves m w u := by
  have sep : Separated x := fun i j ne =>
    (m.shape j).validRadius.trans (far j i ne.symm)
  obtain ⟨a,init,path⟩ := exists_local m sep t
  have same : pack (world a seed) =ᶠ[𝓝 t] a :=
    (preserve path (init.symm ▸ seed)).mono fun _ h => repack a seed h
  refine ⟨world a seed,same.self_of_nhds.trans init,?_⟩
  filter_upwards [path,clear path (init.symm ▸ far),eventually_eventually_nhds.mpr same]
    with u d hu near
  apply unpack
  · rw [near.self_of_nhds]
    exact d.congr_of_eventuallyEq near
  · rw [near.self_of_nhds]; exact hu

theorem determined {v w : World ι}
    (a : ∀ᶠ u in 𝓝 t, Solves m v u) (b : ∀ᶠ u in 𝓝 t, Solves m w u)
    (eq : pack v t = pack w t) : pack v =ᶠ[𝓝 t] pack w :=
  unique (m := m) a.self_of_nhds.separate (a.mono fun _ h => components h)
    (b.mono fun _ h => components h) eq

end Principles.Resolved.Flow
