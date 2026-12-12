import Principles.Readout

/-! Four scalars shared by every component. Identities hold for the
    polynomial output itself, including a non-unit rotation. -/
noncomputable section
namespace Principles.Orbit

structure Coefficients where
  f : ℝ
  g : ℝ
  df : ℝ
  dg : ℝ

def coefficients (o : Ellipse) (n : ℝ) (z : ℂ) : Coefficients :=
  let c := 1-z.re
  let r := rangeAt o z
  ⟨1-c/o.x, (o.x*z.im+o.y*c)/n, -(n/o.x)*z.im/r, 1-c/r⟩

def Coefficients.apply (l : Coefficients) (s : State) : State :=
  ⟨fun i => l.f*s.p i+l.g*s.v i,fun i => l.df*s.p i+l.dg*s.v i⟩

def Coefficients.det (l : Coefficients) := l.f*l.dg-l.g*l.df

theorem range_identity (o : Ellipse) (z : ℂ) :
    rangeAt o z = o.x*z.re+o.y*z.im+(1-z.re) := by
  simp only [rangeAt,Rotor.disk,Complex.mul_re]; ring

variable {μ : ℝ} {s : State} (h : s.Bound μ)

theorem arm_coefficients (i : Fin 3) :
    A μ s i = h.shape.x*s.v i/mean μ s ∧
    B μ s i = s.p i/h.shape.x-h.shape.y*s.v i/mean μ s := by
  have p := (recover h i).1
  have v := (recover h i).2
  obtain ⟨n,x,y⟩ := match_clock h
  have hn := h.mean
  have hx := h.shape.initial
  rw [units h,x,y] at p
  rw [scale h,x] at v
  unfold A B
  rw [units h,p,v,n]
  constructor <;> field_simp
  ring

/-- Only four multiplies and two adds per coordinate once the
    scalar coefficients are known. -/
theorem shared_readout (z : ℂ) (pos : 0 < rangeAt h.shape z) :
    (coefficients h.shape (mean μ s) z).apply s = readout μ s z (rangeAt h.shape z) := by
  have nn : 0 < mean μ s := (match_clock h).1.symm ▸ h.mean
  have hx := h.shape.initial
  refine congrArg₂ State.mk (funext fun i => ?_) (funext fun i => ?_)
  · have j : J μ s i = B μ s i-s.p i := by linarith [(at_start i h).1]
    simp only [coefficients,arm,Complex.mul_im,j,(arm_coefficients h i).1,
      (arm_coefficients h i).2]
    field_simp
    ring
  · simp only [coefficients,arm,Complex.mul_re,(arm_coefficients h i).1,
      (arm_coefficients h i).2]
    field_simp
    rw [range_identity]; ring

theorem drift_shared (ecc : h.shape.e ≤ 1/2) (t : ℝ) :
    let n := mean μ s
    (coefficients h.shape n (rotor h.shape (n*t))).apply s = drift h t :=
  shared_readout h _ (drift_range h ecc t).2

theorem determinant (o : Ellipse) (z : ℂ) {n : ℝ} (hn : 0 < n) (pos : 0 < rangeAt o z) :
    (coefficients o n z).det = 1+(‖z‖^2-1)/rangeAt o z := by
  have hx := o.initial
  simp only [Coefficients.det,coefficients,← Complex.normSq_eq_norm_sq,Complex.normSq_apply]
  field_simp
  rw [range_identity]; ring

def angular (s : State) (i j : Fin 3) := s.p i*s.v j - s.p j*s.v i

theorem angular_change (c : Coefficients) (s : State) (i j : Fin 3) :
    angular (c.apply s) i j = c.det*angular s i j := by
  unfold angular Coefficients.apply Coefficients.det
  dsimp only; ring

end Principles.Orbit

