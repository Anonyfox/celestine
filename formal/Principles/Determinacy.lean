import Principles.Contracts
import Principles.PhysicalFlow

/-! No freedom to choose an ephemeris independently at each date.
    A seed determines the entire observed result, even if the two
    histories use different light-time brackets and speed bounds. -/
noncomputable section
namespace Principles
open Filter Set Topology Resolved Optics

namespace Resolved.Flow
variable {ι : Type} [Fintype ι] [DecidableEq ι]

theorem interval {m : Model ι} {v w : World ι} {t : ℝ} {s : Set ℝ}
    (domain : IsOpen s) (conn : IsPreconnected s)
    (a : ∀ u ∈ s, Solves m v u) (b : ∀ u ∈ s, Solves m w u)
    (mem : t ∈ s) (init : pack v t = pack w t) : EqOn (pack v) (pack w) s := by
  let same := {u | u ∈ s ∧ pack v u = pack w u}
  let diff := {u | u ∈ s ∧ pack v u ≠ pack w u}
  have o : IsOpen same := by
    refine isOpen_iff_mem_nhds.mpr fun u hu => ?_
    have near := domain.eventually_mem hu.1
    have d := determined (m := m) (v := v) (w := w) (near.mono a) (near.mono b) hu.2
    exact near.and d
  have p : IsOpen diff := by
    refine isOpen_iff_mem_nhds.mpr fun u hu => ?_
    have f := (components (a u hu.1)).continuousAt
    have g := (components (b u hu.1)).continuousAt
    exact (domain.eventually_mem hu.1).and (((f.sub g).eventually_ne (sub_ne_zero.mpr hu.2)).mono
      fun _ e => sub_ne_zero.mp e)
  have every := conn.subset_left_of_subset_union o p
    (disjoint_left.mpr fun _ l r => r.2 l.2)
    (fun z hz => (em (pack v z = pack w z)).imp (fun e => ⟨hz,e⟩) (fun d => ⟨hz,d⟩))
    ⟨t,mem,mem,init⟩
  exact fun _ h => (every h).2
end Resolved.Flow

namespace Sky
variable {ι : Type} [Fintype ι] [DecidableEq ι] {x y : Sky ι} {s : Set ℝ}

/-- The domain includes both emission and reception. All bodies,
    including non-catalogue satellites, share one initial state. -/
structure Common (x y : Sky ι) (s : Set ℝ) : Prop where
  domain : IsOpen s
  connected : IsPreconnected s
  model : x.model = y.model
  bodies : x.id = y.id
  earth : x.earth = y.earth
  seed : ∃ t ∈ s, pack x.world t = pack y.world t
  left : ∀ t ∈ s, Solves x.model x.world t
  right : ∀ t ∈ s, Solves y.model y.world t

namespace Common
variable (h : Common x y s) {u t : ℝ} {b : Physical}
include h

theorem states (hu : u ∈ s) : pack x.world u = pack y.world u := by
  obtain ⟨a,ha,e⟩ := h.seed
  exact Flow.interval h.domain h.connected h.left (by rw [h.model]; exact h.right) ha e hu

theorem orbit (hu : u ∈ s) (i : ι) : x.world.orbit u i = y.world.orbit u i := by
  have eq := congrFun (h.states hu) i
  exact congrArg₂ State.mk (congrFun eq .position) (congrFun eq .velocity)

theorem observer (hu : u ∈ s) : x.earthState u = y.earthState u := by
  rw [earthState,earthState,h.earth,h.orbit hu]

theorem source (hu : u ∈ s) : x.solarRay u = y.solarRay u := by
  simp only [solarRay,h.model,h.observer hu,h.orbit hu]

theorem motion (hu : u ∈ s) : x.beta u = y.beta u := by
  simp only [beta,Resolved.acceleration,h.model,h.observer hu,h.earth,h.states hu]

theorem swap : Common y x s := by
  obtain ⟨t,mem,eq⟩ := h.seed
  exact ⟨h.domain,h.connected,h.model.symm,h.bodies.symm,h.earth.symm,⟨t,mem,eq.symm⟩,h.right,h.left⟩

private theorem earlier (hu : u ∈ s) (hy : u-(y.light b).delay u ∈ s)
    (l : (x.segment b).ready x.earthState u) (r : (y.segment b).ready y.earthState u)
    (first : (x.segment b).a ≤ (y.segment b).a) :
    (y.light b).delay u = (x.light b).delay u := by
  have em := (y.segment b).emission r
  have lag : 0 ≤ (y.light b).delay u := by
    rw [← (y.light b).solution u]
    exact div_nonneg (Real.sqrt_nonneg _) y.model.light.le
  apply (x.segment b).unique l
  · exact ⟨first.trans em.1.le,le_trans (sub_le_self _ lag) l.1.2.le⟩
  · have eq := ((y.segment b).actual r).2.1
    rw [((y.segment b).actual r).1] at eq
    rw [h.observer hu,h.model,h.bodies,h.orbit hy]
    exact eq

theorem geometric_state (hu : u ∈ s)
    (hx : u-(x.light b).delay u ∈ s) (hy : u-(y.light b).delay u ∈ s)
    (l : (x.segment b).ready x.earthState u) (r : (y.segment b).ready y.earthState u) :
    geometric (x.light b) u = geometric (y.light b) u := by
  have d : (x.light b).delay u = (y.light b).delay u := by
    rcases le_total (x.segment b).a (y.segment b).a with le|le
    · exact (h.earlier hu hy l r le).symm
    · exact h.swap.earlier hu hx r l le
  have emit : (x.light b).emission u = (y.light b).emission u := by
    rw [Light.emission,Light.emission,d]
    have it := Ioo_subset_Icc_self ((x.segment b).emission l)
    change u-(x.light b).delay u ∈ _ at it
    rw [d] at it
    have e := Ioo_subset_Icc_self ((y.segment b).emission r)
    change u-(y.light b).delay u ∈ _ at e
    change x.world.orbit ((x.segment b).clip _) (x.id b) =
      y.world.orbit ((y.segment b).clip _) (y.id b)
    rw [(x.segment b).unchanged it,(y.segment b).unchanged e,h.orbit hy,h.bodies]
  have line : (x.light b).line u = (y.light b).line u := by
    change ((x.light b).emission u).p-(x.earthState u).p =
      ((y.light b).emission u).p-(y.earthState u).p
    rw [emit,h.observer hu]
  have c : (x.light b).c = (y.light b).c := congrArg Model.c h.model
  have o : (x.light b).observer u = (y.light b).observer u := h.observer hu
  apply congrArg₂ State.mk line
  funext j
  simp only [Light.velocity,Light.lagRate,emit,line,c,o]

theorem result_eq (id : Body) (truth speed : Bool) (t : ℝ)
    (hu : Law.tdb.atDay t ∈ s)
    (past : ∀ b, id = .inl b →
      x.Visible b t ∧ y.Visible b t ∧
      Law.tdb.atDay t-(x.light b).delay (Law.tdb.atDay t) ∈ s ∧
      Law.tdb.atDay t-(y.light b).delay (Law.tdb.atDay t) ∈ s) :
    x.result id truth speed t = y.result id truth speed t := by
  cases id with
  | inr _ => rfl
  | inl i =>
    obtain ⟨l,r,a,b⟩ := past i rfl
    have g := h.geometric_state hu a b l.history r.history
    have line := congrArg State.p g
    change (x.light i).line _ = (y.light i).line _ at line
    simp only [result,direction,distanceOf,range,line,ray,observed,retime,g,h.motion hu,
      h.source hu,bending,h.model]

end Common
end Sky
end Principles
