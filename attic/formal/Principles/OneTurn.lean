import Principles.Rotor
import Principles.Correction
import Principles.Chord

/-! One full-angle evaluation for both the solve and the state.
    Only the *offset* from M−y is updated. The corrections and all
    subsequent trigonometric arguments are independent of turn count. -/
noncomputable section
namespace Principles

theorem Rotor.chord (u v : ℝ) : ‖turn u-turn v‖ ≤ |u-v| := by
  have eq : turn u-turn v = turn v*(turn (u-v)-1) := by
    rw [mul_sub,← add,add_sub_cancel,mul_one]
  rw [eq,norm_mul,unit,one_mul,← sq_le_sq₀ (norm_nonneg _) (abs_nonneg _),
    ← Complex.normSq_eq_norm_sq,Complex.normSq_apply,sq_abs]
  simp only [turn,Complex.sub_re,Complex.sub_im,Complex.exp_ofReal_mul_I_re,
    Complex.exp_ofReal_mul_I_im,Complex.one_re,Complex.one_im,sub_zero]
  linarith [(Transport.chord (u-v)).2]

namespace Ellipse
open Rotor

structure Wheel where
  offset : ℝ
  z : ℂ

variable (o : Ellipse)
def startWheel (m : ℝ) : Wheel := ⟨0,turn (m-o.y)⟩
def delta (s : Wheel) :=
  let p := disk o*s.z
  step (1-p.re) p.im (p.im-s.offset)
def advance (n : ℕ) (s : Wheel) : Wheel :=
  let h := o.delta s
  ⟨s.offset+h,s.z*localTurn n h⟩
def angle (m : ℝ) (s : Wheel) := m-o.y+s.offset

structure Close (m : ℝ) (s : Wheel) (H E : ℝ) : Prop where
  phase : |o.angle m s-o.phase m| ≤ H
  pair : ‖s.z-turn (o.angle m s)‖ ≤ E

theorem move {m H E : ℝ} {s : Wheel} (old : o.Close m s H E) (n : ℕ) (hn : 0 < n)
    (J F : ℝ) (room : H+J ≤ 1) (phase : |o.angle m s+o.delta s-o.phase m| ≤ J)
    (error : E+(1+E)*trunc n (H+J) ≤ F) : o.Close m (o.advance n s) J F := by
  have small : |o.delta s| ≤ H+J := by
    have le := abs_sub (o.angle m s+o.delta s-o.phase m) (o.angle m s-o.phase m)
    rw [show o.angle m s+o.delta s-o.phase m-(o.angle m s-o.phase m) = o.delta s by ring] at le
    linarith [old.phase]
  have next : o.angle m (o.advance n s) = o.angle m s+o.delta s := by
    unfold angle advance; dsimp only; ring
  constructor <;> rw [next]
  · exact phase
  · exact (Rotor.advance old.pair hn small room).trans error

theorem launch (m : ℝ) (n : ℕ) (hn : 0 < n)
    (J F : ℝ) (room : o.e+J ≤ 1)
    (near : |o.halley m (m-o.y)-o.phase m| ≤ J) (err : trunc n (o.e+J) ≤ F) :
    o.Close m (o.advance n (o.startWheel m)) J F := by
  have old : o.Close m (o.startWheel m) o.e 0 := by
    constructor
    · simpa only [angle,startWheel,add_zero] using o.starter m
    · simp [angle,startWheel]
  apply o.move old n hn J F room _ (by simpa using err)
  have eq : o.angle m (o.startWheel m)+o.delta (o.startWheel m) = o.halley m (m-o.y) := by
    simp only [angle,startWheel,add_zero,delta,sub_zero,(coords o (m-o.y)).1,(coords o (m-o.y)).2]
    unfold step den halley
    rw [o.clock_form]; ring_nf
  rw [eq]
  exact near

theorem improve {m H E : ℝ} {s : Wheel} (ecc : o.e ≤ 1/2) (old : o.Close m s H E)
    (n : ℕ) (hn : 0 < n) (J F : ℝ) (room : H+J ≤ 1)
    (small : E/2 ≤ 1/1000) (near : H ≤ 23/1000)
    (enough : 11/50*H^3+4*E ≤ J) (err : E+(1+E)*trunc n (H+J) ≤ F) :
    o.Close m (o.advance n s) J F := by
  apply o.move old n hn J F room _ err
  have e : o.e*E ≤ E/2 := by linarith [mul_le_mul_of_nonneg_right ecc ((norm_nonneg _).trans old.pair)]
  obtain ⟨dr,da⟩ := components o old.pair
  have d := (o.correction m (o.angle m s) _ _ _ ecc small (old.phase.trans near)
    (dr.trans e) (da.trans e)).2
  rw [show o.angle m s-(m-o.y)=s.offset by unfold angle; ring] at d
  exact d.trans (by linarith [pow_le_pow_left₀ (abs_nonneg _) old.phase 3])

def oneTurn (m : ℝ) := o.advance 4 (o.advance 9 (o.advance 17 (o.startWheel m)))

theorem oneTurn_error (m : ℝ) (ecc : o.e ≤ 1/2) :
    o.Close m (o.oneTurn m) (38/10^19) (6/10^20) := by
  have a := o.launch m 17 (by decide) (9/400) (5/10^20) (by linarith)
    ((o.first m ecc).trans (by linarith [pow_le_pow_left₀ o.nonneg ecc 3])) (by
      unfold trunc
      apply (mul_le_mul_of_nonneg_right (pow_le_pow_left₀ (by linarith [o.nonneg])
        (add_le_add_right ecc (9/400)) 17) (by positivity)).trans
      norm_num [Nat.factorial])
  have b := o.improve ecc a 9 (by decide) (251/10^8) (56/10^21)
    (by norm_num) (by norm_num) (by norm_num) (by norm_num) (by norm_num [trunc,Nat.factorial])
  exact o.improve ecc b 4 (by decide) _ _
    (by norm_num) (by norm_num) (by norm_num) (by norm_num) (by norm_num [trunc,Nat.factorial])

theorem output {m H E : ℝ} {s : Wheel} (h : o.Close m s H E) :
    ‖s.z-turn (o.phase m)‖ ≤ E+H :=
  by
    have d := dist_triangle s.z (turn (o.angle m s)) (turn (o.phase m))
    simp only [dist_eq_norm_sub] at d
    exact d.trans (add_le_add h.pair ((Rotor.chord _ _).trans h.phase))

end Ellipse
end Principles


