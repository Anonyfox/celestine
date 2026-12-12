import Principles.Reconstruction

/-! Scale the same rotation into AU and AU/day. Use the *same*
    residual for the position offset and the rotating ordinate. -/
noncomputable section
namespace Principles.Orbit

variable (μ : ℝ) (s : State) (f : Vec) (i : Fin 3)
def dA := μ/σ μ s^2 * (dz μ s f i + 2*k μ s f*Z μ s i)
def dB := μ/σ μ s^2 * (dw μ s f i + 2*k μ s f*W μ s i)
def dC := σ μ s * (dz μ s f i - k μ s f*Z μ s i)
def dD := σ μ s * (dw μ s f i - k μ s f*W μ s i)

namespace Motion
variable {μ t : ℝ} {s : ℝ → State} {f : Vec} (h : Motion μ s f t)
include h

theorem axis_rate : HasDerivAt (fun u => μ/σ μ (s u)^2)
    (2*k μ (s t) f*(μ/σ μ (s t)^2)) t := by
  have hp := positive h.bound
  convert (hasDerivAt_const t μ).div (h.scale_rate.pow 2) (pow_ne_zero 2 hp.ne') using 1
  norm_num
  field_simp

theorem length_rates :
    HasDerivAt (fun u => A μ (s u) i) (-omega μ (s t)*B μ (s t) i+dA μ (s t) f i) t ∧
    HasDerivAt (fun u => B μ (s u) i) (omega μ (s t)*A μ (s t) i+dB μ (s t) f i) t ∧
    HasDerivAt (fun u => (s u).p i) (omega μ (s t)*A μ (s t) i) t := by
  have hs := positive h.bound
  have hr := h.bound.separated
  have hm := h.bound.mass
  refine ⟨?_,?_,?_⟩
  · convert h.axis_rate.mul (h.frame_rates i).1 using 1
    unfold B dA; ring
  · convert h.axis_rate.mul (h.frame_rates i).2 using 1
    unfold A dB; ring
  · convert h.position i using 1
    unfold omega A Z; field_simp

theorem velocity_rates :
    HasDerivAt (fun u => C μ (s u) i) (-omega μ (s t)*D μ (s t) i+dC μ (s t) f i) t ∧
    HasDerivAt (fun u => D μ (s u) i) (omega μ (s t)*C μ (s t) i+dD μ (s t) f i) t := by
  constructor
  · convert h.scale_rate.mul (h.frame_rates i).1 using 1
    unfold D dC; ring
  · convert h.scale_rate.mul (h.frame_rates i).2 using 1
    unfold C dD; ring

theorem clock_rate : HasDerivAt (fun u => mean μ (s u))
    (-3*k μ (s t) f*mean μ (s t)) t ∧
    omega μ (s t) = omega μ (s t)*X μ (s t)+mean μ (s t) := by
  refine ⟨h.mean_rate,?_⟩
  have := h.bound.separated
  unfold X omega mean R
  field_simp
  ring

end Motion
end Principles.Orbit


