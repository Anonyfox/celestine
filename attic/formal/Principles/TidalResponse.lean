import Principles.Optics

/-! Local, first-order time lag. The perturber has displacement r
    from the raised body and relative inertial velocity v. A past
    direction is carried forward by the body's spin. One state
    suffices. No delayed ephemeris, no assumed history. -/
noncomputable section
namespace Principles.Figure.Response
open Optics

def lagVelocity (w r v : Vec) := cross w r-v

/-- Differentiate r(t-τ) in a co-rotating basis at τ=0. -/
theorem carried {r e : ℝ → Vec} {v : Vec} {t : ℝ} (w : Vec)
    (dr : Tangent r v t) (de : Tangent e (cross w (e t)) t) :
    HasDerivAt (fun lag => dot (r (t-lag)) (e (t-lag)))
      (dot (lagVelocity w (r t) v) (e t)) 0 := by
  have d := scalar_rate dr de
  have d' : HasDerivAt (fun x => dot (r x) (e x))
      (dot v (e t)+dot (r t) (cross w (e t))) (t-0) := by simpa
  convert d'.comp 0 ((hasDerivAt_id' (0:ℝ)).const_sub t) using 1
  simp [lagVelocity,dot,cross,area,Fin.sum_univ_succ]; ring

/-- K = -k₂ (GM_raising/GM_source) R_source^5. Spatial
    differentiation holds the bulge fixed. -/
def static (K : ℝ) (r p : Vec) := Figure.field (K/length r^3) (unit r) p
def change (K : ℝ) (r v p : Vec) : Vec :=
  let u := unit r
  let du := unitRate r v
  let h := dot u p
  let dh := dot du p
  let k := K/length r^3
  let dk := -3*k*(dot r v/length r^2)
  let d := dot p p
  fun i => 3*dk/2/length p^7*((5*h^2-d)*p i-2*h*d*u i) +
    3*k/2/length p^7*(10*h*dh*p i-2*d*(dh*u i+h*du i))

theorem differentiate (K : ℝ) {r : ℝ → Vec} {v : Vec} {t : ℝ}
    (h : Tangent r v t) (pos : 0 < length (r t)) (p : Vec) :
    Tangent (fun u => static K (r u) p) (change K (r t) v p) t := by
  have u := unit_rate h pos
  have dh : HasDerivAt (fun s => dot (unit (r s)) p)
      (dot (unitRate (r t) v) p) t :=
    HasDerivAt.fun_sum fun j _ => (u j).mul_const _
  have dk : HasDerivAt (fun s => K/length (r s)^3)
      (-3*(K/length (r t)^3)*(dot (r t) v/length (r t)^2)) t := by
    convert (hasDerivAt_const t K).div ((length_rate r v t h pos).pow 3) (pow_ne_zero _ pos.ne') using 1
    norm_num
    field_simp
  intro i
  have a := ((((dh.pow 2).const_mul 5).sub_const (dot p p)).mul_const (p i)).sub
    (((dh.const_mul 2).mul_const (dot p p)).mul (u i))
  convert (((dk.const_mul 3).div_const 2).div_const (length p^7)).mul a using 1
  simp only [change,Pi.sub_apply,Pi.mul_apply,Pi.pow_apply]
  ring

def bulge (K lag : ℝ) (w r v p : Vec) :=
  static K r p + scaled lag (change K r (lagVelocity w r v) p)

theorem aligned (K lag : ℝ) (w r p : Vec) :
    bulge K lag w r (cross w r) p = static K r p := by
  funext j
  simp [bulge,change,lagVelocity,unitRate,scaled,dot]

/-- At the raising mass the lagged term dissipates mechanical energy
    in the rotating frame. Covers radial motion and arbitrary spin. -/
theorem self (K : ℝ) (r d : Vec) (pos : 0 < length r) (i : Fin 3) :
    change K r d r i = -3*K/length r^10 *
      (2*dot r d*r i+length r^2*d i) := by
  have h : dot (unit r) r = length r := by
    have e : dot (unit r) r = 1/length r*dot r r := by
      simp only [unit,scaled,dot,mul_assoc,Finset.mul_sum]
    rw [e,← length_sq]; field_simp
  have dh : dot (unitRate r d) r = 0 := by
    have eq : dot (unitRate r d) r = -(dot r d/length r)/length r^2*dot r r+
        1/length r*dot d r := by
      simp only [unitRate,scaled,Pi.add_apply,dot,add_mul,mul_assoc,Finset.mul_sum,Finset.sum_add_distrib]
    rw [eq,dot_flip d,← length_sq]; field_simp; ring
  unfold change
  simp only [h,dh,← length_sq]
  simp only [unitRate,unit,scaled,Pi.add_apply]
  field_simp
  ring

theorem dissipates (K : ℝ) (r d : Vec) (pos : 0 < length r) (sign : K ≤ 0) :
    dot (change K r d r) (-d) ≤ 0 := by
  have eq : dot (change K r d r) (-d) =
      3*K/length r^10 * (2*(dot r d)^2+length r^2*dot d d) := by
    conv_rhs => rw [sq (dot r d),← mul_assoc]
    simp only [dot,Fin.sum_univ_three,Pi.neg_apply,self K r d pos]
    ring
  rw [eq,← length_sq]
  exact mul_nonpos_of_nonpos_of_nonneg
    (div_nonpos_of_nonpos_of_nonneg (by linarith) (pow_pos pos _).le) (by positivity)

end Principles.Figure.Response
