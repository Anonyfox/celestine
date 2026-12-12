import Principles.LightTime

/-! Solar test-particle term at first post-Newtonian order. Time in
    TDB days, positions relative to the Sun in AU. No fit parameters.
    The input model is a truncated Lagrangian in harmonic coordinates.
    This is not the full Einstein–Infeld–Hoffmann many-body system. -/
noncomputable section
namespace Principles

theorem scalar_rate {p q : ℝ → Vec} {v u : Vec} {t : ℝ}
    (hp : ∀ i, HasDerivAt (fun s => p s i) (v i) t)
    (hq : ∀ i, HasDerivAt (fun s => q s i) (u i) t) :
    HasDerivAt (fun s => dot (p s) (q s)) (dot v (q t)+dot (p t) u) t := by
  unfold dot
  rw [← Finset.sum_add_distrib]
  exact HasDerivAt.fun_sum fun i _ => (hp i).mul (hq i)

theorem dot_flip (p q : Vec) : dot p q = dot q p := by
  simp only [dot,mul_comm]

namespace Solar
/-- L = V/2 + U + L₁/c². U = μ/r, V = |v|². -/
def term (U V : ℝ) := V^2/8+3*U*V/2-U^2/2

/-- First variation of L₁ in an arbitrary direction. -/
theorem variation {U V : ℝ → ℝ} {a b t : ℝ}
    (u : HasDerivAt U a t) (v : HasDerivAt V b t) :
    HasDerivAt (fun s => term (U s) (V s))
      ((3*V t/2-U t)*a+(V t/2+3*U t)*b/2) t := by
  unfold term
  convert (((v.pow 2).div_const 8).add (((u.const_mul 3).mul v).div_const 2)).sub
    ((u.pow 2).div_const 2) using 1
  norm_num
  ring

theorem work (p v : Vec) (μ : ℝ) : dot (field μ p) v = -μ*dot p v/length p^3 := by
  unfold dot field
  simp only [div_eq_mul_inv,Finset.mul_sum,Finset.sum_mul]
  apply Finset.sum_congr rfl
  intro i _
  ring

theorem potential {p : ℝ → Vec} {v : Vec} {t : ℝ} (μ : ℝ)
    (hp : ∀ i, HasDerivAt (fun s => p s i) (v i) t) (pos : 0 < length (p t)) :
    HasDerivAt (fun s => μ/length (p s)) (dot (field μ (p t)) v) t := by
  rw [work]
  convert (hasDerivAt_const t μ).div (length_rate p v t hp pos) pos.ne' using 1
  field_simp
  ring

/-- Coefficients of arbitrary position and velocity variations are
    the two gradients in the Euler–Lagrange equation. -/
theorem gradients {p v : ℝ → Vec} {a b : Vec} {t : ℝ} (μ : ℝ)
    (hp : ∀ i, HasDerivAt (fun s => p s i) (a i) t)
    (hv : ∀ i, HasDerivAt (fun s => v s i) (b i) t)
    (pos : 0 < length (p t)) :
    HasDerivAt (fun s => term (μ/length (p s)) (dot (v s) (v s)))
      ((3*dot (v t) (v t)/2-μ/length (p t))*dot (field μ (p t)) a+
      (dot (v t) (v t)/2+3*(μ/length (p t)))*dot (v t) b) t := by
  convert variation (potential μ hp pos) (scalar_rate hv hv) using 1
  rw [dot_flip b]
  ring

def momentum (μ : ℝ) (p v : Vec) (k : Fin 3) :=
  (dot v v/2+3*(μ/length p))*v k

def correction (μ c : ℝ) (p v : Vec) (k : Fin 3) :=
  (μ/length p^3/c^2) * ((4*μ/length p-dot v v)*p k+4*dot p v*v k)

/-- Order reduction. Only the Newtonian acceleration contributes to
    d/dt (∂L₁/∂v) at this order. The coefficient of c⁻² in
    ∂L/∂p − d/dt (∂L/∂v) fixes the acceleration correction. -/
theorem euler {p v : ℝ → Vec} {t : ℝ} (μ c : ℝ)
    (hp : ∀ i, HasDerivAt (fun s => p s i) (v t i) t)
    (hv : ∀ i, HasDerivAt (fun s => v s i) (field μ (p t) i) t)
    (pos : 0 < length (p t)) (k : Fin 3) :
    ((3*dot (v t) (v t)/2-μ/length (p t))*field μ (p t) k-
        deriv (fun s => momentum μ (p s) (v s) k) t)/c^2 =
      correction μ c (p t) (v t) k := by
  have h := ((((scalar_rate hv hv).div_const 2).add
    ((potential μ hp pos).const_mul 3)).mul (hv k)).deriv
  unfold momentum
  simp only [Pi.add_apply] at h
  change deriv (fun s => (dot (v s) (v s)/2+3*(μ/length (p s)))*v s k) t = _ at h
  rw [h,dot_flip (v t) (field μ (p t)),work]
  unfold field correction
  ring

end Solar
end Principles
