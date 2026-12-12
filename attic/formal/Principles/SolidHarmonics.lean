import Principles.BodyField

/-! Compare the Cartesian gravity recurrence with the independent
    spherical definition. Unnormalized associated Legendre functions
    with no Condon–Shortley phase. Latitude φ, east longitude λ. -/
noncomputable section
namespace Principles.Figure.Field
open Real

def diagonal (φ : ℝ) : ℕ → ℝ
  | 0 => 1
  | m+1 => (2*(m:ℝ)+1)*cos φ*diagonal φ m

/-- P_(m+d,m)(sin φ), with d = degree minus order. -/
def legendre (φ : ℝ) (m : ℕ) : ℕ → ℝ
  | 0 => diagonal φ m
  | 1 => (2*(m:ℝ)+1)*sin φ*diagonal φ m
  | d+2 =>
    let n : ℝ := m+d+2
    ((2*n-1)*sin φ*legendre φ m (d+1)-(n+m-1)*legendre φ m d)/(d+2:ℝ)

structure Coordinates (a : Axes) (p : Vec) (φ l : ℝ) : Prop where
  pos : 0 < length p
  X : dot a.x p = length p*cos φ*cos l
  Y : dot a.y p = length p*cos φ*sin l
  Z : dot a.z p = length p*sin φ

variable {a : Axes} {p : Vec} {φ l : ℝ} (h : Coordinates a p φ l)
include h

theorem args (R : ℝ) :
    (argument R a.x).value p = R/length p*cos φ*cos l ∧
    (argument R a.y).value p = R/length p*cos φ*sin l ∧
    (argument R a.z).value p = R/length p*sin φ := by
  have pos := h.pos
  simp only [argument,ratio,eval_mul,eval_const,invRadius,axis,h.X,h.Y,h.Z]
  constructor
  · field_simp
  constructor <;> field_simp

theorem sector_eval (R : ℝ) (m : ℕ) :
    (sector R a m).1.value p = (R/length p)^(m+1)*diagonal φ m*cos (m*l) ∧
    (sector R a m).2.value p = (R/length p)^(m+1)*diagonal φ m*sin (m*l) := by
  induction m with
  | zero => simp [sector,diagonal,ratio,invRadius,div_eq_mul_inv]
  | succ m ih =>
    rw [sector]
    simp only [eval_mul,eval_sub,eval_const,eval_add,ih.1,ih.2,(args h R).1,
      (args h R).2.1,diagonal,Nat.cast_succ,add_mul,one_mul,cos_add,sin_add,pow_succ]
    constructor <;> ring

theorem zonal_eval (R : ℝ) (m : ℕ) (u : Field) (w : ℝ)
    (seed : u.value p = (R/length p)^(m+1)*diagonal φ m*w) (d : ℕ) :
    (zonal R a.z m u d).value p =
      (R/length p)^(m+1)*(R/length p)^d*legendre φ m d*w := by
  induction d using Nat.twoStepInduction with
  | zero => simp [zonal,legendre,seed]
  | one =>
    rw [zonal,legendre]
    simp only [eval_mul,eval_const,seed,(args h R).2.2]; ring
  | more d left right =>
    rw [zonal,legendre]
    have rr : (ratio R).value p = R/length p := by simp [ratio,invRadius,div_eq_mul_inv]
    simp only [sq,eval_mul,eval_sub,eval_const,(args h R).2.2,rr,left,right]
    ring

theorem spherical (R : ℝ) (m d : ℕ) (C S : ℝ) :
    (harmonic R a m d C S).value p =
      (R/length p)^(m+d+1)*legendre φ m d*(C*cos (m*l)+S*sin (m*l)) := by
  unfold harmonic
  rw [show m+d+1 = m+1+d by omega,pow_add]
  apply zonal_eval h
  simp only [eval_add,eval_const,eval_mul,(sector_eval h R m).1,(sector_eval h R m).2]
  ring

end Principles.Figure.Field
