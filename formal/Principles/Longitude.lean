import Principles.Contracts
import Principles.SolidHarmonics

/-! Relate the local angle chart used for differentiation to the
    displayed longitude, including across 0°. Establish spherical
    coordinates for every valid gravity frame, even on its axis. -/
noncomputable section
namespace Principles
open Real DateFrame

namespace Direction

theorem principal (a : ℝ) :
    angle (sin a) (cos a) = toIocMod (mul_pos two_pos pi_pos) (-π) a := by
  have eq : circle (cos a) (sin a) = Complex.exp (a*Complex.I) := by
    rw [Complex.exp_mul_I,← Complex.ofReal_cos,← Complex.ofReal_sin]
    apply Complex.ext <;> simp [circle,-Complex.ofReal_cos,-Complex.ofReal_sin]
  rw [angle,eq,Complex.arg_exp_mul_I]

theorem reduce (a b : ℝ) :
    wrap (b+angle (sin a) (cos a)) = wrap (b+a) := by
  rw [principal,← self_sub_toIocDiv_zsmul,← add_sub_assoc,wrap,toIcoMod_sub_zsmul]
  rfl

theorem principal_wrap (a : ℝ) : wrap (angle (sin a) (cos a)) = wrap a := by
  simpa using reduce a 0

theorem front_angle {a : ℝ} (pos : 0 < cos a) :
    arctan (sin a/cos a) = angle (sin a) (cos a) := by
  let z := circle (cos a) (sin a)
  have both := abs_lt.mp (Complex.abs_arg_lt_pi_div_two_iff.mpr (Or.inl
    (show 0 < z.re from pos)))
  have eq : tan z.arg = sin a/cos a := by
    have ne : z ≠ 0 := by
      intro h; have p : 0 < z.re := pos; simp [h] at p
    rw [tan_eq_sin_div_cos,Complex.sin_arg,Complex.cos_arg ne,
      div_div_div_cancel_right₀ (norm_ne_zero_iff.mpr ne)]
    rfl
  rw [← eq,arctan_tan both.1 both.2]
  rfl

theorem local_display (p q : Vec) (front : 0 < plan p q) :
    wrap (lift p q) = longitude q := by
  obtain ⟨prod,_,ang⟩ := lift_ray p q front
  have pos : 0 < cos (longitude q-longitude p) := by
    apply pos_of_mul_pos_right (prod.symm ▸ front : 0 < horizontal p*horizontal q*_)
    exact mul_nonneg (norm_nonneg _) (norm_nonneg _)
  rw [lift,ang,front_angle pos,reduce,add_sub_cancel,longitude,wrap,
    (toIcoMod_eq_self _).mpr]
  simpa using cut (angle (q 1) (q 0))

theorem neighbourhood {p : ℝ → State} {t : ℝ} (track : Optics.tracks p t)
    (ok : 0 < plan (p t).p (p t).p) :
    ∀ᶠ u in nhds t, wrap (lift (p t).p (p u).p) = longitude (p u).p := by
  have c : ContinuousAt (fun u => plan (p t).p (p u).p) t :=
    (continuousAt_const.mul (track 0).continuousAt).add
      (continuousAt_const.mul (track 1).continuousAt)
  exact (c.eventually (Ioi_mem_nhds ok)).mono fun u hu => local_display _ _ hu

end Direction

open Direction
theorem Point.readout (p : Point) (truth : Bool) (t : ℝ) :
    longitude (p.ray truth t).p =
      wrap (p.angle.atDay t+(longitudeShift truth).atDay t) := by
  let a := (p.angle+longitudeShift truth).atDay t
  change longitude (z a ![1,0,0]) = wrap a
  simp [longitude,z,principal_wrap]

theorem antipode (p : Point) (truth : Bool) (t : ℝ) (north : p = .north ∨ p = .trueNorth) :
    let q := if p = .north then Point.south else Point.trueSouth
    longitude (q.ray truth t).p = wrap (longitude (p.ray truth t).p+π) := by
  intro q
  have eq (x : ℝ) : wrap (wrap x+π) = wrap (x+π) := by
    unfold wrap
    rw [← self_sub_toIcoDiv_zsmul _ 0 x,sub_add_eq_add_sub,toIcoMod_sub_zsmul]
  rw [q.readout,p.readout,(opposite t truth p north).1,add_right_comm,eq]

namespace Attitude.Frame
def coordinates (a : Frame) (p : Vec) : Vec := fun i => dot (a.e i) p

theorem isometry (a : Frame) (p : Vec) : length (a.coordinates p) = length p := by
  let u := a.e 0
  let v := a.e 1
  have e : dot u v = 0 := by simp [u,v,a.orthogonal]
  have f : length u^2 = 1 := by rw [length_sq]; simp [u,a.orthogonal]
  have g : length v^2 = 1 := by rw [length_sq]; simp [v,a.orthogonal]
  have h := lagrange u (cross v p)
  have k := lagrange v p
  have z : cross u (cross v p) = scaled (dot u p) v := by
    rw [triple,e,show scaled 0 p = 0 by funext j; simp [scaled],sub_zero]
  have sq : length (scaled (dot u p) v)^2 = dot u p^2 := by
    rw [← mul_one (dot u p^2),← g,length_sq,length_sq]
    simp only [dot,scaled,Finset.mul_sum]
    apply Finset.sum_congr rfl
    intro i _; ring
  rw [← turn_dot,z,sq,f,one_mul] at h
  rw [g,one_mul] at k
  rw [← sq_eq_sq₀ (nonnegative _) (nonnegative _),length_sq]
  rw [dot,Fin.sum_univ_three]
  change dot u p*dot u p+dot v p*dot v p+dot (a.e 2) p*dot (a.e 2) p = _
  rw [← a.hand]
  change dot u p*dot u p+dot v p*dot v p+dot (cross u v) p*dot (cross u v) p = _
  linarith

theorem spherical (a : Frame) (p : Vec) (far : 0 < length p) :
    Figure.Field.Coordinates a.axes p (latitude (a.coordinates p)) (longitude (a.coordinates p)) := by
  have e := recover (a.coordinates p)
  rw [a.isometry] at e
  exact ⟨far,(congrFun e 0).symm,(congrFun e 1).symm,(congrFun e 2).symm⟩

end Attitude.Frame
end Principles
