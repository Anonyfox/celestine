import Principles.Starter

/-! Three smaller polynomial schedules under one common phase and
    unit-circle error requirement. Every branch is uniform in M. -/
noncomputable section
namespace Principles.Ellipse
open Rotor
variable (o : Ellipse)

def smallWheel (m : ℝ) := o.advance 3 (o.advance 10 (o.seed m))
def middleWheel (m : ℝ) := o.advance 3 (o.advance 6 (o.advance 13 (o.seed m)))
def largeWheel (m : ℝ) := o.advance 4 (o.advance 8 (o.advance 16 (o.seed m)))

theorem small_error (m : ℝ) (ecc : o.e ≤ 1/16) :
    o.Close m (o.smallWheel m) (9/10^18) (81/10^19) := by
  have a := o.begin_solve m (by linarith) 10 (by decide) (326/10^8) (3/10^19) (by linarith)
    (by linarith [o.first_small m ecc,pow_le_pow_left₀ o.nonneg ecc 3]) (by
      unfold trunc
      have pow := pow_le_pow_left₀ (by linarith [o.nonneg]) (add_le_add_right ecc (326/10^8)) 10
      apply (add_le_add_left
        (mul_le_mul_of_nonneg_left (mul_le_mul_of_nonneg_right pow (by positivity))
          (by positivity)) _).trans
      norm_num [Nat.factorial])
  exact o.improve (by linarith) a 3 (by decide) _ _
    (by norm_num) (by norm_num) (by norm_num) (by norm_num) (by norm_num [trunc,Nat.factorial])

theorem middle_error (m : ℝ) (ecc : o.e ≤ 1/4) :
    o.Close m (o.middleWheel m) (16/10^18) (4/10^18) := by
  have a := o.begin_solve m (by linarith) 13 (by decide) (281251/10^8) (3/10^18) (by linarith)
    (by linarith [o.first m (by linarith),pow_le_pow_left₀ o.nonneg ecc 3]) (by
      unfold trunc
      have pow := pow_le_pow_left₀ (by linarith [o.nonneg]) (add_le_add_right ecc (281251/10^8)) 13
      apply (add_le_add_left
        (mul_le_mul_of_nonneg_left (mul_le_mul_of_nonneg_right pow (by positivity))
          (by positivity)) _).trans
      norm_num [Nat.factorial])
  have b := o.improve (by linarith) a 6 (by decide) (5/10^9) (39/10^19)
    (by norm_num) (by norm_num) (by norm_num) (by norm_num) (by norm_num [trunc,Nat.factorial])
  exact o.improve (by linarith) b 3 (by decide) _ _
    (by norm_num) (by norm_num) (by norm_num) (by norm_num) (by norm_num [trunc,Nat.factorial])

theorem large_error (m : ℝ) (ecc : o.e ≤ 1/2) :
    o.Close m (o.largeWheel m) (18/10^18) (36/10^19) := by
  have a := o.begin_solve m (by linarith) 16 (by decide) (225001/10^7) (16/10^19) (by linarith)
    (by linarith [o.first m ecc,pow_le_pow_left₀ o.nonneg ecc 3]) (by
      unfold trunc
      have pow := pow_le_pow_left₀ (by linarith [o.nonneg]) (add_le_add_right ecc (225001/10^7)) 16
      apply (add_le_add_left
        (mul_le_mul_of_nonneg_left (mul_le_mul_of_nonneg_right pow (by positivity))
          (by positivity)) _).trans
      norm_num [Nat.factorial])
  have b := o.improve ecc a 8 (by decide) (251/10^8) (35/10^19)
    (by norm_num) (by norm_num) (by norm_num) (by norm_num) (by norm_num [trunc,Nat.factorial])
  exact o.improve ecc b 4 (by decide) _ _
    (by norm_num) (by norm_num) (by norm_num) (by norm_num) (by norm_num [trunc,Nat.factorial])

def wheel (m : ℝ) :=
  if o.e = 0 then o.seed m
  else if o.e ≤ 1/16 then o.smallWheel m
  else if o.e ≤ 1/4 then o.middleWheel m
  else o.largeWheel m

theorem circular (m : ℝ) (e : o.e = 0) : o.Close m (o.seed m) 0 (1/10^20) := by
  constructor
  · simpa only [angle,seed,add_zero] using ((o.starter m).trans e.le)
  · simpa only [angle,seed,add_zero] using accurate (m-o.y)

theorem wheel_error (m : ℝ) (ecc : o.e ≤ 1/2) :
    |o.angle m (o.wheel m)-o.phase m| ≤ 18/10^18 ∧
    ‖(o.wheel m).z-turn (o.phase m)‖ ≤ 216/10^19 := by
  have check {s : Wheel} {H E : ℝ} (h : o.Close m s H E) (p : H ≤ 18/10^18)
      (q : E+H ≤ 216/10^19) := And.intro (h.phase.trans p) ((o.output h).trans q)
  unfold wheel
  split
  · rename_i h; exact check (o.circular m h) (by norm_num) (by norm_num)
  split
  · rename_i h; exact check (o.small_error m h) (by norm_num) (by norm_num)
  split
  · rename_i h; exact check (o.middle_error m h) (by norm_num) (by norm_num)
  · exact check (o.large_error m ecc) (by norm_num) (by norm_num)

end Principles.Ellipse


