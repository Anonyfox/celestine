import Principles.Kepler
import Mathlib.Analysis.Complex.Trigonometric

/-! A rotation is the pair (cos u, sin u). After one full-angle
    evaluation, each update is multiplication by a *polynomial* in
    the local phase correction. The factorials specify the rational
    coefficients, not a prescription to compute factorials at run time. -/
noncomputable section
namespace Principles.Rotor
open Complex Finset

def turn (u : ℝ) := Complex.exp (u * I)
def localTurn (n : ℕ) (u : ℝ) := ∑ m ∈ range n, (u * I)^m / m.factorial
def trunc (n : ℕ) (u : ℝ) := u^n*((n.succ : ℝ)*(n.factorial * (n:ℝ))⁻¹)

theorem unit (u : ℝ) : ‖turn u‖ = 1 := norm_exp_ofReal_mul_I _
theorem add (u v : ℝ) : turn (u+v) = turn u * turn v := by
  simp [turn,add_mul,Complex.exp_add]

theorem local_error {n : ℕ} (hn : 0 < n) {h H : ℝ} (small : |h| ≤ H) (hi : H ≤ 1) :
    ‖localTurn n h-turn h‖ ≤ trunc n H := by
  have eq : ‖(h:ℂ)*I‖ = |h| := by simp
  rw [norm_sub_rev]
  apply (Complex.exp_bound (x := (h:ℂ)*I) (by rw [eq]; exact small.trans hi) hn).trans
  rw [eq]
  exact mul_le_mul_of_nonneg_right (pow_le_pow_left₀ (abs_nonneg _) small _) (by positivity)

theorem advance {n : ℕ} {u h H E : ℝ} {z : ℂ}
    (prior : ‖z-turn u‖ ≤ E) (hn : 0 < n) (small : |h| ≤ H) (hi : H ≤ 1) :
    ‖z*localTurn n h-turn (u+h)‖ ≤ E+(1+E)*trunc n H := by
  have zn : ‖z‖ ≤ 1+E := by
    have le := norm_add_le (turn u) (z-turn u)
    rw [add_sub_cancel,unit] at le
    linarith
  rw [add,show z*localTurn n h-turn u*turn h =
    (z-turn u)*turn h+z*(localTurn n h-turn h) by ring]
  apply (norm_add_le ..).trans
  rw [norm_mul,norm_mul,unit,mul_one]
  exact add_le_add prior (mul_le_mul zn (local_error hn small hi) (norm_nonneg _) ((norm_nonneg _).trans zn))

def disk (o : Ellipse) : ℂ := ⟨1-o.x,o.y⟩
theorem disk_norm (o : Ellipse) : ‖disk o‖ = o.e := by
  rw [← sq_eq_sq₀ (norm_nonneg _) o.nonneg,← normSq_eq_norm_sq,normSq_apply]
  simpa [disk,sq] using o.energy

theorem coords (o : Ellipse) (u : ℝ) :
    1-(disk o*turn u).re = o.radius u ∧ (disk o*turn u).im = o.radial u := by
  simp only [disk,turn,mul_re,mul_im,exp_ofReal_mul_I_re,exp_ofReal_mul_I_im,
    Ellipse.radius,Ellipse.radial]
  ring_nf
  simp

theorem components {u E : ℝ} {z : ℂ} (o : Ellipse) (err : ‖z-turn u‖ ≤ E) :
    |1-(disk o*z).re-o.radius u| ≤ o.e*E ∧ |(disk o*z).im-o.radial u| ≤ o.e*E := by
  have le : ‖disk o*z-disk o*turn u‖ ≤ o.e*E := by
    rw [← mul_sub,norm_mul,disk_norm]
    exact mul_le_mul_of_nonneg_left err o.nonneg
  rw [← (coords o u).1,← (coords o u).2,sub_sub_sub_cancel_left,abs_sub_comm]
  exact ⟨(abs_re_le_norm _).trans le,(abs_im_le_norm _).trans le⟩

end Principles.Rotor


