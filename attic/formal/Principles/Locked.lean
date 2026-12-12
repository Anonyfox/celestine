import Principles.Quadrupole

/-! Second-degree potential of a synchronous body. Specialization to
    instantaneous alignment of its long axis with the line of centres.
    This omits libration and tilt. It is an explicit physical approximation. -/
noncomputable section
namespace Principles.Figure

/-- x,y,z denote body-fixed axes. J and C are unnormalized J₂ and
    C₂₂ multiplied by the square of the reference radius. -/
theorem sectorial (C r hx hy : ℝ) :
    potential (-2*C) r hx + potential (2*C) r hy = 3*C*(hx^2-hy^2)/r^5 := by
  unfold potential
  ring

theorem locked (J C : ℝ) (p x y z : Vec)
    (long : ∀ i, dot x p*x i = p i)
    (transverse : dot y p = 0) (polar : dot z p = 0) (k : Fin 3) :
    field J z p k + field (-2*C) x p k + field (2*C) y p k =
      3/2/length p^7*(-(J+6*C)*dot p p)*p k := by
  have sq : dot x p^2 = dot p p := by
    rw [sq]
    conv_lhs => rhs; unfold dot
    rw [Finset.mul_sum]
    apply Finset.sum_congr rfl
    intro i _
    rw [← mul_assoc,long]
  simp only [field,sq,polar,transverse,zero_pow (by decide : 2 ≠ 0)]
  have eq : 2*dot x p*dot p p*x k = 2*dot p p*p k := by
    linear_combination 2*dot p p * long k
  rw [eq]
  ring

/-- One additional radial coefficient joins the same Earth quadrupole
    vector. Both use the same r⁻⁷ factor. -/
theorem combine (J K : ℝ) (p z : Vec) (k : Fin 3) :
    field J z p k + 3/2/length p^7*(-K*dot p p)*p k =
      3/2/length p^7*((5*J*dot z p^2-(J+K)*dot p p)*p k-2*J*dot z p*dot p p*z k) := by
  unfold field
  ring

end Principles.Figure
