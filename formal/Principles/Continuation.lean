import Principles.Envelope
import Principles.Eligibility

/-! Avoid assuming that the unknown orbit stays elliptic. The signed
    margin remains continuous at zero binding energy, even though
    osculating orbital elements there are undefined. -/
noncomputable section
namespace Principles.Orbit
open Set Real

def margin (μ E : ℝ) (s : State) :=
  E^2-1+(2/length s.p-dot s.v s.v/μ)*s.momentum/μ

theorem interior {s : State} {μ E : ℝ} (h : s.Bound μ) (e : h.shape.e < E) :
    0 < margin μ E s := by
  have eq := s.eccentricity_sq μ h.mass h.separated h.energy
  change h.shape.e^2 = _ at eq
  unfold margin
  nlinarith [h.shape.nonneg]

theorem admissible {s : State} {μ E : ℝ} (mass : 0 < μ) (sep : 0 < length s.p)
    (lo : 0 ≤ E) (hi : E < 1) (m : 0 ≤ margin μ E s) :
    s.Bound μ ∧ s.eccentricity μ ≤ E := by
  have mom : 0 ≤ s.momentum := by
    have le := pow_le_pow_left₀ (abs_nonneg _) (cauchy s.p s.v) 2
    rw [sq_abs,mul_pow,length_sq,length_sq] at le
    exact sub_nonneg.mpr le
  unfold margin at m
  have energy : 0 < 2/length s.p-dot s.v s.v/μ := by
    by_contra! neg
    have le := div_nonpos_of_nonpos_of_nonneg (mul_nonpos_of_nonpos_of_nonneg neg mom) mass.le
    nlinarith
  have le : s.eccentricity μ ≤ E := by
    nlinarith [s.eccentricity_sq μ mass sep energy]
  exact ⟨⟨mass,sep,energy,le.trans_lt hi⟩,le⟩

theorem margin_continuous {s : ℝ → State} {μ t E : ℝ}
    (p : ∀ i, ContinuousAt (fun u => (s u).p i) t)
    (v : ∀ i, ContinuousAt (fun u => (s u).v i) t)
    (sep : 0 < length (s t).p) : ContinuousAt (fun u => margin μ E (s u)) t := by
  have pp : ContinuousAt (fun u => dot (s u).p (s u).p) t :=
    by
      simp only [dot,Fin.sum_univ_three]
      exact (((p 0).mul (p 0)).add ((p 1).mul (p 1))).add ((p 2).mul (p 2))
  have vv : ContinuousAt (fun u => dot (s u).v (s u).v) t :=
    by
      simp only [dot,Fin.sum_univ_three]
      exact (((v 0).mul (v 0)).add ((v 1).mul (v 1))).add ((v 2).mul (v 2))
  have pv : ContinuousAt (fun u => dot (s u).p (s u).v) t :=
    by
      simp only [dot,Fin.sum_univ_three]
      exact (((p 0).mul (v 0)).add ((p 1).mul (v 1))).add ((p 2).mul (v 2))
  exact continuousAt_const.add ((((continuousAt_const.div pp.sqrt sep.ne').sub
    (vv.div_const μ)).mul ((pp.mul vv).sub (pv.pow 2))).div_const μ)

theorem continue_arc {s : ℝ → State} {μ a b : ℝ} {w : Envelope} {f : ℝ → Vec}
    (initial : (s a).Bound μ) (fit : w.Fits initial (b-a))
    (sep : ∀ t ∈ uIcc a b, 0 < length (s t).p)
    (cont : ContinuousOn (fun t => margin μ w.E (s t)) (uIcc a b))
    (motion : ∀ t ∈ uIcc a b, (s t).Bound μ → Motion μ s (f t) t)
    (force : ∀ t ∈ uIcc a b, length (f t) ≤ w.F) : Arc μ s f a b := by
  have inside : initial.shape.e < w.E := by
    linarith [fit.inside,mul_nonneg w.u0 (abs_nonneg (b-a))]
  have e0 := initial.shape.nonneg.trans inside.le
  have ok : ∀ t ∈ uIcc a b, 0 < margin μ w.E (s t) := by
    apply no_exit cont (interior initial inside)
    intro t ht prior
    have sub := uIcc_subset_uIcc left_mem_uIcc ht
    have safe := fun u hu => admissible initial.mass (sep u (sub hu)) e0 w.e1 (prior u hu)
    have arc : Arc μ s f a t := fun u hu => motion u (sub hu) (safe u hu).1
    have le := abs_sub_left_of_mem_uIcc ht
    have len := mul_le_mul_of_nonneg_left le w.u0
    have part : w.Fits arc.start (t-a) := by
      have speed := mul_le_mul_of_nonneg_left le (mul_nonneg w.v0 w.f0)
      constructor <;> linarith [fit.lower,fit.upper,fit.inside]
    have ecc := arc.eccentricity w.u0 fun u hu => by
      have lo := (arc.scales part (fun z hz => force z (sub hz)) hu fun v hv =>
        (safe v (uIcc_subset_uIcc left_mem_uIcc hu hv)).2).1
      exact div_le_div₀ w.f0 (force u (sub hu)) w.lp lo
    exact interior arc.finish (ecc.trans_lt part.inside)
  exact fun t ht => motion t ht (admissible initial.mass (sep t ht) e0 w.e1 (ok t ht).le).1

end Principles.Orbit

