import Principles.Endpoint
import Principles.Schedules

/-! A single complex multiplication per Cartesian axis yields both
    coordinates. Complex notation stands for a pair of reals. The
    final angle is never needed. -/
noncomputable section
namespace Principles.Orbit
open Rotor

variable {μ t : ℝ} {s : State} (h : s.Bound μ)

def arm (μ : ℝ) (s : State) (i : Fin 3) : ℂ := ⟨A μ s i,B μ s i⟩
def rangeAt (o : Ellipse) (z : ℂ) := 1-(disk o*z).re
def readout (μ : ℝ) (s : State) (z : ℂ) (r : ℝ) : State :=
  let q := fun i => arm μ s i*z
  ⟨fun i => (q i).im-J μ s i,fun i => mean μ s*(q i).re/r⟩

include h in
theorem arm_size (i : Fin 3) : ‖arm μ s i‖ ≤ s.axis μ := by
  rw [← sq_le_sq₀ (norm_nonneg _) h.major.le,← Complex.normSq_eq_norm_sq,
    Complex.normSq_apply]
  simpa only [arm,sq] using (units_bound h i).1

theorem images (i : Fin 3) (t : ℝ) :
    let z := turn (h.shape.phase (mean μ s*t))
    (h.atDay t).p i = (arm μ s i*z).im-J μ s i ∧
    distance h t*(h.atDay t).v i = mean μ s*(arm μ s i*z).re := by
  obtain ⟨p,v⟩ := prediction i h t
  dsimp only
  rw [p,v,distance,mul_div_cancel₀ _ (h.shape.positive _).ne']
  simp only [position,momentum,Transport.right,Transport.left,arm,turn,Complex.mul_re,Complex.mul_im,
    Complex.exp_ofReal_mul_I_re,Complex.exp_ofReal_mul_I_im]
  refine ⟨trivial,?_⟩
  have pos := positive h
  have mass := h.mass
  unfold C D A B mean
  field_simp

theorem readout_error {δ : ℝ} {z : ℂ}
    (pair : ‖z-turn (h.shape.phase (mean μ s*t))‖ ≤ δ)
    (ok : 0 < rangeAt h.shape z) (i : Fin 3) :
    let r := rangeAt h.shape z
    let p := readout μ s z r
    |p.p i-(h.atDay t).p i| ≤ s.axis μ*δ ∧
    |r*p.v i-distance h t*(h.atDay t).v i| ≤ σ μ s*δ := by
  let w := turn (h.shape.phase (mean μ s*t))
  have norm : ‖arm μ s i*z-arm μ s i*w‖ ≤ s.axis μ*δ := by
    rw [← mul_sub,norm_mul]
    exact mul_le_mul (arm_size h i) pair (norm_nonneg _) h.major.le
  obtain ⟨p,v⟩ := images h i t
  dsimp only [readout]
  rw [p,v,sub_sub_sub_cancel_right,mul_div_cancel₀ _ ok.ne',← mul_sub,abs_mul,
    (match_clock h).1,abs_of_pos h.mean,scale h,mul_assoc]
  unfold w at norm
  rw [(match_clock h).1] at norm
  exact ⟨(Complex.abs_im_le_norm _).trans norm,
    mul_le_mul_of_nonneg_left ((Complex.abs_re_le_norm _).trans norm) h.mean.le⟩

def rotor (o : Ellipse) (m : ℝ) := (o.wheel m).z
def driftRadius (t : ℝ) := rangeAt h.shape (rotor h.shape (mean μ s*t))
def drift (t : ℝ) := readout μ s (rotor h.shape (mean μ s*t)) (driftRadius h t)
def tolerance : ℝ := 216/10^19

theorem drift_range (ecc : h.shape.e ≤ 1/2) (t : ℝ) :
    |driftRadius h t-distance h t| ≤ h.shape.e*tolerance ∧ 0 < driftRadius h t := by
  have close : |driftRadius h t-distance h t| ≤ h.shape.e*tolerance :=
    (components h.shape (h.shape.wheel_error _ ecc).2).1
  have bound : 1-h.shape.e ≤ distance h t := h.shape.lower _
  refine ⟨close,?_⟩
  unfold tolerance at close
  linarith [(abs_le.mp close).1]

theorem drift_error (ecc : h.shape.e ≤ 1/2) (t : ℝ) (i : Fin 3) :
    |(drift h t).p i-(h.atDay t).p i| ≤ s.axis μ*tolerance ∧
    |driftRadius h t*(drift h t).v i-distance h t*(h.atDay t).v i| ≤ σ μ s*tolerance :=
  readout_error h (h.shape.wheel_error _ ecc).2 (drift_range h ecc t).2 i

end Principles.Orbit

