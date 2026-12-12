import Principles.Kepler

/-! A rotating basis removes an arbitrarily large common angular rate.
    The estimate is Euclidean, with no exponential stability factor.
    It holds for signed time on any closed segment. -/
noncomputable section
namespace Principles.Transport
open Real Set

def left (p q θ : ℝ) := p*cos θ-q*sin θ
def right (p q θ : ℝ) := p*sin θ+q*cos θ

theorem norm (a b θ : ℝ) :
    left a b θ^2 + right a b θ^2 = a^2+b^2 := by
  unfold left right
  linear_combination (a^2+b^2) * sin_sq_add_cos_sq θ

theorem dual {p q r s B : ℝ} (close : p^2+q^2 ≤ B^2)
    (test : r^2+s^2 = 1) (pos : 0 ≤ B) : |r*p+s*q| ≤ B := by
  rw [← sq_le_sq₀ (abs_nonneg _) pos,sq_abs]
  have h := mul_le_mul_of_nonneg_left close (show 0 ≤ r^2+s^2 by positivity)
  rw [test,one_mul] at h
  nlinarith [sq_nonneg (r*q-s*p),show (r*p+s*q)^2+(r*q-s*p)^2 = p^2+q^2 by
    linear_combination (p^2+q^2)*test]

theorem project {p q B : ℝ}
    (h : ∀ a b, a^2+b^2 = 1 → |a*p+b*q| ≤ B) : p^2+q^2 ≤ B^2 := by
  let d := √(p^2+q^2)
  have e : d^2 = p^2+q^2 := Real.sq_sqrt (by positivity)
  rcases (show 0 ≤ d from Real.sqrt_nonneg _).eq_or_lt with hz|hp
  · nlinarith [sq_nonneg B]
  have unit : (p/d)^2+(q/d)^2=1 := by field_simp; linarith
  have value : p/d*p+q/d*q=d := by field_simp; linarith
  have b := h _ _ unit
  rw [value,abs_of_pos hp] at b
  rw [← e]
  exact pow_le_pow_left₀ hp.le b 2

theorem estimate {F : ℝ → ℝ} {a b B : ℝ}
    (h : ∀ t ∈ uIcc a b, ∃ d, HasDerivAt F d t ∧ |d| ≤ B) :
    |F b-F a| ≤ B*|b-a| := by
  choose! d hd hb using h
  have e := (convex_Icc (min a b) (max a b)).norm_image_sub_le_of_norm_hasDerivWithin_le
    (f := F) (f' := d) (C := B) (fun u hu => (hd u hu).hasDerivWithinAt)
    (fun u hu => by rw [Real.norm_eq_abs]; exact hb u hu) left_mem_uIcc right_mem_uIcc
  simpa only [Real.norm_eq_abs] using e

/-- The angular rate θ′ can be arbitrarily large. Only the two
    components of the residual in the rotating frame enter the bound. -/
theorem rotate {p q θ : ℝ → ℝ} {a b B : ℝ} (pos : 0 ≤ B)
    (evolution : ∀ t ∈ uIcc a b, ∃ w f g,
      HasDerivAt θ w t ∧ HasDerivAt p (-w*q t+f) t ∧
      HasDerivAt q (w*p t+g) t ∧ f^2+g^2 ≤ B^2) :
    (p b-left (p a) (q a) (θ b-θ a))^2 + (q b-right (p a) (q a) (θ b-θ a))^2 ≤
      (B*|b-a|)^2 := by
  apply project
  intro x y unit
  let F := fun t => x*left (p t) (q t) (θ b-θ t) + y*right (p t) (q t) (θ b-θ t)
  have endval : F b = x*p b+y*q b := by simp [F,left,right]
  rw [show x*(p b-left (p a) (q a) (θ b-θ a))+y*(q b-right (p a) (q a) (θ b-θ a)) =
    F b-F a by rw [endval]; unfold F; ring]
  apply estimate
  intro t ht
  obtain ⟨w,f,g,dθ,dp,dq,close⟩ := evolution t ht
  have d := dθ.const_sub (θ b)
  refine ⟨x*left f g (θ b-θ t)+y*right f g (θ b-θ t),?_,
    dual (by rw [norm]; exact close) unit pos⟩
  have l := (dp.mul d.cos).sub (dq.mul d.sin)
  have r := (dp.mul d.sin).add (dq.mul d.cos)
  convert (l.const_mul x).add (r.const_mul y) using 1
  simp only [left,right]
  ring

end Principles.Transport


