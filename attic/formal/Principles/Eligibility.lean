import Principles.Gravity
import Principles.FastClock

/-! A rational test for the applicability of the fast clock, before
    solving any orbit. All inequalities can be checked on the actual
    dyadic initial state with no square root or trigonometric oracle. -/
noncomputable section
namespace Principles.State

def momentum (s : State) := dot s.p s.p*dot s.v s.v-dot s.p s.v^2

theorem eccentricity_sq (s : State) (μ : ℝ) (mass : 0 < μ)
    (r : 0 < length s.p) (energy : 0 < 2/length s.p-dot s.v s.v/μ) :
    s.eccentricity μ^2 = 1-(2/length s.p-dot s.v s.v/μ)*s.momentum/μ := by
  have ha : 0 < s.axis μ := inv_pos.mpr energy
  have hm : s.motion μ^2 = μ/s.axis μ^3 :=
    Real.sq_sqrt (div_pos mass (pow_pos ha _)).le
  have hx : 1/s.axis μ = 2/length s.p-dot s.v s.v/μ := by simp [axis]
  have hv : dot s.v s.v = μ*(2/length s.p-1/s.axis μ) := by
    rw [hx]
    field_simp
    ring
  unfold eccentricity x y
  rw [Real.sq_sqrt (by positivity),div_pow (dot s.p s.v),mul_pow,hm,
      ← hx,momentum,← length_sq,hv]
  field_simp
  ring

theorem eligible (s : State) (μ E : ℝ) (hm : 0 < μ) (e0 : 0 ≤ E) (e1 : E < 1)
    (pos : 0 < dot s.p s.p) (angular : 0 < s.momentum)
    (test : ((1-E^2)*μ^2+dot s.v s.v*s.momentum)^2*dot s.p s.p ≤ (2*μ*s.momentum)^2) :
    s.Bound μ ∧ s.eccentricity μ ≤ E := by
  have r : 0 < length s.p := Real.sqrt_pos.mpr pos
  have e : 0 < 1-E^2 := by nlinarith
  have linear : ((1-E^2)*μ^2+dot s.v s.v*s.momentum)*length s.p ≤ 2*μ*s.momentum := by
    rw [← length_sq s.p,← mul_pow] at test
    nlinarith [show 0 ≤ 2*μ*s.momentum by positivity]
  have energy : 0 < 2/length s.p-dot s.v s.v/μ := by
    rw [sub_pos]
    field_simp
    apply lt_of_mul_lt_mul_left _ angular.le
    linarith [show 0 < (1-E^2)*μ^2*length s.p by positivity]
  have le : s.eccentricity μ ≤ E := by
    have hh : s.eccentricity μ^2 ≤ E^2 := by
      rw [eccentricity_sq s μ hm r energy]
      field_simp
      linarith
    nlinarith
  exact ⟨⟨hm,r,energy,le.trans_lt e1⟩,le⟩

end Principles.State

namespace Principles

structure Seed where
  p : Fin 3 → ℚ
  v : Fin 3 → ℚ
  gm : ℚ

def Seed.state (s : Seed) : State :=
  ⟨fun i => (s.p i:ℝ),fun i => (s.v i:ℝ)⟩

def scalar (a b : Fin 3 → ℚ) := ∑ i, a i*b i

theorem scalar_correct (a b : Fin 3 → ℚ) :
    (scalar a b:ℝ) = dot (fun i => a i) (fun i => b i) := by
  unfold scalar dot
  push_cast
  rfl

def check (s : Seed) (E : ℚ) :=
  let r := scalar s.p s.p
  let v := scalar s.v s.v
  let h := r*v-scalar s.p s.v^2
  decide (0 < s.gm ∧ 0 ≤ E ∧ E < 1 ∧ 0 < r ∧ 0 < h ∧
    ((1-E^2)*s.gm^2+v*h)^2*r ≤ (2*s.gm*h)^2)

theorem check_sound (s : Seed) (E : ℚ) (ok : check s E) :
    s.state.Bound s.gm ∧ s.state.eccentricity s.gm ≤ E := by
  simp only [check,decide_eq_true_eq] at ok
  obtain ⟨a,b,c,d,e,f⟩ := ok
  apply State.eligible
  · exact_mod_cast a
  · exact_mod_cast b
  · exact_mod_cast c
  · simpa only [Seed.state,scalar_correct,Rat.cast_zero] using (Rat.cast_lt (K := ℝ)).mpr d
  · have eq := (Rat.cast_lt (K := ℝ)).mpr e
    push_cast at eq
    simpa only [Seed.state,State.momentum,scalar_correct] using eq
  · have eq := (Rat.cast_le (K := ℝ)).mpr f
    push_cast at eq
    simpa only [Seed.state,State.momentum,scalar_correct] using eq

end Principles
