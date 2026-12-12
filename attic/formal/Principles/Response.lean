import Principles.Forcing

/-! The two scaled frames share the same direct response to force.
    Work k supplies different diagonal terms. The 4/√3 estimate is
    an upper bound and does not assume that the rows are independent. -/
noncomputable section
namespace Principles.Orbit
open Transport Real

def gain := √((16:ℝ)/3)
theorem gain0 : 0 ≤ gain := sqrt_nonneg _

private theorem combine {x y z w k U : ℝ} (u : 0 ≤ U) (base : x^2+y^2 ≤ U^2)
    (diag : z^2+w^2 ≤ 4) :
    (x+k*z)^2+(y+k*w)^2 ≤ (U+2*|k|)^2 := by
  apply project
  intro a b ab
  have v := dual base ab u
  have d := dual (B := 2) (by linarith : z^2+w^2 ≤ (2:ℝ)^2) ab (by norm_num)
  rw [show a*(x+k*z)+b*(y+k*w) = (a*x+b*y)+k*(a*z+b*w) by ring]
  apply (abs_add_le ..).trans
  rw [abs_mul,mul_comm 2]
  exact add_le_add v (mul_le_mul_of_nonneg_left d (abs_nonneg _))

private theorem extent {r z y p q F : ℝ} (hz : z^2 ≤ 1-(1-r)^2)
    (hy : y^2 ≤ 1-(1-r)^2) (hp : p^2 ≤ F^2) (hq : q^2 ≤ F^2) :
    (r*p)^2 + (-(q*z+y*p))^2 ≤ (gain*F)^2 := by
  have bound : (q*z+y*p)^2 ≤ 4*F^2*(1-(1-r)^2) := by
    have a := mul_le_mul hq hz (sq_nonneg _) (sq_nonneg _)
    have b := mul_le_mul hp hy (sq_nonneg _) (sq_nonneg _)
    linarith [sq_nonneg (q*z-y*p)]
  rw [neg_sq,mul_pow,mul_pow,gain,sq_sqrt (by norm_num)]
  linarith [mul_le_mul_of_nonneg_left hp (sq_nonneg r),sq_nonneg ((3*r-4)*F)]

variable {μ : ℝ} {s : State} (h : s.Bound μ)
include h

theorem response (f : Vec) (i : Fin 3) :
    let T := gain*(length f/σ μ s)+2*|k μ s f|
    dA μ s f i^2+dB μ s f i^2 ≤ (s.axis μ*T)^2 ∧
    dC μ s f i^2+dD μ s f i^2 ≤ (σ μ s*T)^2 := by
  have hs := positive h
  have hr := h.separated
  have hm := h.mass
  let x := R μ s*(f i/σ μ s)
  let y := -(dot (radial s) f/σ μ s*Z μ s i+Y μ s*(f i/σ μ s))
  have hz : Z μ s i^2 ≤ 1-(1-R μ s)^2 := by
    change _ ≤ 1-X μ s^2
    linarith [component i (Z μ s),(axes h).1]
  have hy : Y μ s^2 ≤ 1-(1-R μ s)^2 := by
    change _ ≤ 1-X μ s^2
    nlinarith [shape_norm h,h.shape.bound,h.shape.nonneg]
  have hf : (f i/σ μ s)^2 ≤ (length f/σ μ s)^2 := by
    rw [div_pow,div_pow,length_sq]
    exact div_le_div_of_nonneg_right (component i f) (sq_nonneg _)
  have hp : (dot (radial s) f/σ μ s)^2 ≤ (length f/σ μ s)^2 := by
    rw [div_pow,div_pow]
    apply div_le_div_of_nonneg_right _ (sq_nonneg _)
    simpa using pow_le_pow_left₀ (abs_nonneg _) (radial_le h f) 2
  have base : x^2+y^2 ≤ (gain*(length f/σ μ s))^2 := extent hz hy hf hp
  have eq : dz μ s f i = x-k μ s f*Z μ s i ∧ dw μ s f i = y := by
    unfold dz dw x y
    rw [radial_dot h]
    unfold R Z Y
    constructor <;> field_simp
  have pos := mul_nonneg gain0 (div_nonneg (show 0 ≤ length f from sqrt_nonneg _) hs.le)
  dsimp only
  unfold dA dB dC dD
  rw [units h,eq.1,eq.2]
  constructor
  · have c := combine (k := k μ s f) (z := Z μ s i) (w := 2*W μ s i) pos base
      (by linarith [row i h,sq_nonneg (Z μ s i)])
    convert mul_le_mul_of_nonneg_left c (sq_nonneg (s.axis μ)) using 1 <;> ring
  · have c := combine (k := k μ s f) (z := -2*Z μ s i) (w := -W μ s i) pos base
      (by linarith [row i h,sq_nonneg (W μ s i)])
    convert mul_le_mul_of_nonneg_left c (sq_nonneg (σ μ s)) using 1 <;> ring

end Principles.Orbit

