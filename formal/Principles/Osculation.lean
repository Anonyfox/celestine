import Principles.Relativity
import Principles.Interactions

/-! Osculating Cartesian elements for a positive central mass μ.
    p and v are relative inertial AU and AU/TDB day. σ=√(μ/a)
    is a speed. All other elements below are dimensionless.
    No division by eccentricity, inclination, or radial velocity. -/
noncomputable section
namespace Principles.Orbit
open Real

variable (μ : ℝ) (s : State)
def σ := √(2*μ/length s.p-dot s.v s.v)
def mean := σ μ s^3/μ
def omega := σ μ s/length s.p
def R := length s.p * σ μ s^2 / μ
def X := 1 - R μ s
def Y := σ μ s * dot s.p s.v / μ
def W (i : Fin 3) := s.p i/length s.p - dot s.p s.v*s.v i/μ
def Z (i : Fin 3) := σ μ s * length s.p * s.v i/μ

variable {μ s}
theorem energy (h : s.Bound μ) : σ μ s^2 = 2*μ/length s.p - dot s.v s.v := by
  exact Real.sq_sqrt (by
    have hh := mul_pos h.mass h.energy
    rw [mul_sub,mul_div_cancel₀ _ h.mass.ne',← mul_div_assoc,mul_comm μ] at hh
    exact hh.le)

theorem positive (h : s.Bound μ) : 0 < σ μ s := by
  have hm := h.mass
  have hh := mul_pos hm h.energy
  rw [mul_sub,mul_div_cancel₀ _ hm.ne'] at hh
  rw [← mul_div_assoc,mul_comm μ] at hh
  exact Real.sqrt_pos.mpr hh

theorem scale (h : s.Bound μ) : σ μ s = s.motion μ * s.axis μ := by
  have hm := h.mass
  have ha := h.major
  have hs : σ μ s ^ 2 = μ / s.axis μ := by
    rw [energy h,State.axis,div_inv_eq_mul,mul_sub,mul_div_cancel₀ _ hm.ne']
    ring
  have k : (s.motion μ*s.axis μ)^2 = μ/s.axis μ := by
    rw [eq_div_iff ha.ne']
    linear_combination h.third
  exact (sq_eq_sq₀ (positive h).le (mul_pos h.mean ha).le).mp (hs.trans k.symm)

theorem match_clock (h : s.Bound μ) :
    mean μ s = s.motion μ ∧ R μ s = h.shape.x ∧ Y μ s = h.shape.y := by
  have hm := h.mass
  have hn := h.mean
  have ha := h.major
  unfold mean R Y
  rw [scale h]
  change _ ∧ _ = length s.p/s.axis μ ∧ _ = dot s.p s.v/(s.motion μ*s.axis μ^2)
  have eq := h.third
  generalize s.motion μ = n at eq hn ⊢
  generalize s.axis μ = a at eq ha ⊢
  rw [← eq]
  refine ⟨?_,?_,?_⟩ <;> field_simp

theorem recover (h : s.Bound μ) (i : Fin 3) :
    s.p i = μ/σ μ s^2*(R μ s * W μ s i+Y μ s * Z μ s i) ∧
    s.v i = σ μ s*Z μ s i/R μ s := by
  have hp := h.separated
  have hs := positive h
  have hm := h.mass
  unfold R Y W Z
  constructor <;> field_simp
  ring

/-- Both oscillators live in unit disks. The exact identities include
    the circular limit and give componentwise envelopes for free. -/
theorem axes (h : s.Bound μ) :
    dot (Z μ s) (Z μ s) + X μ s^2 = 1 ∧ dot (W μ s) (W μ s) + Y μ s^2 = 1 ∧
    dot (W μ s) (Z μ s) = -X μ s*Y μ s := by
  have hp := h.separated
  have hm := h.mass
  have hv : dot s.v s.v = 2*μ/length s.p-σ μ s^2 := by linarith [energy h]
  let a := (length s.p)⁻¹
  let b := -dot s.p s.v/μ
  let c := σ μ s*length s.p/μ
  have w : W μ s = fun i => a*s.p i+b*s.v i := by
    funext i; unfold W a b; ring
  have z : Z μ s = fun i => c*s.v i := by
    funext i; unfold Z c; ring
  have zz : dot (Z μ s) (Z μ s) = c^2*dot s.v s.v := by
    rw [z,dot,dot,Finset.mul_sum]
    apply Finset.sum_congr rfl
    intro i _; ring
  have wz : dot (W μ s) (Z μ s) = a*c*dot s.p s.v+b*c*dot s.v s.v := by
    rw [w,z,dot,dot,dot,Finset.mul_sum,Finset.mul_sum,← Finset.sum_add_distrib]
    apply Finset.sum_congr rfl
    intro i _; ring
  rw [zz,wz,w,gram,← length_sq s.p,hv]
  unfold X R Y a b c
  constructor
  · field_simp; ring
  constructor <;> field_simp <;> ring

end Principles.Orbit

