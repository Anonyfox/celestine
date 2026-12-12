import Celestine.HarmonicSeries

/-! Independent, rational certification of a quadrant (one or more
    implementations). A 24-term exponential supplies the real bound. -/
namespace Celestine.GridCertificate
open HarmonicPolynomial

def sine (x : ℚ) : ℚ :=
  ∑ j ∈ Finset.range 12, (-1:ℚ)^j*x^(2*j+1)/(Nat.factorial (2*j+1):ℚ)

theorem sine_real (x : ℚ) : (sine x:ℝ) = x*sinTaylor (x*x) := by
  unfold sine
  push_cast
  norm_num [Finset.sum_range_succ,Nat.factorial,sinTaylor]
  ring

def reference (i : ℕ) : ℚ := i*314159265358979323846/(512*10^20)

def check (i : ℕ) (v tolerance : ℚ) :=
  decide (i ≤ 256 ∧ |v-sine (reference i)| ≤ tolerance)

theorem sound {i : ℕ} {v tol : ℚ} (h : check i v tol) :
    |(v:ℝ)-Real.sin (i*(Real.pi/512))| ≤ tol+11/10^19 := by
  simp only [check,decide_eq_true_eq] at h
  obtain ⟨le,small⟩ := h
  have bound : (i:ℝ) ≤ 256 := by exact_mod_cast le
  have hx : |(reference i:ℝ)| ≤ 1.571 := by
    unfold reference
    push_cast
    rw [abs_of_nonneg (by positivity)]
    linarith
  have error : |(reference i:ℝ)-i*(Real.pi/512)| ≤ 1/10^19 := by
    unfold reference
    push_cast
    have low := mul_le_mul_of_nonneg_left Real.pi_gt_d20.le (Nat.cast_nonneg (α := ℝ) i)
    have high := mul_le_mul_of_nonneg_left Real.pi_lt_d20.le (Nat.cast_nonneg (α := ℝ) i)
    rw [abs_le]
    constructor <;> linarith
  have gap : |(v:ℝ)-sine (reference i)| ≤ tol := by exact_mod_cast small
  rw [sine_real] at gap
  have aux := (taylor _ hx).2
  have step := (HarmonicSeries.sin_shift ..).trans error
  rw [abs_le] at gap aux step ⊢
  constructor <;> linarith

/-- Symmetry of the actual four writes, including the two shared endpoints. -/
theorem reflect (i : ℕ) (v e : ℝ) (h : |v-Real.sin (i*(Real.pi/512))| ≤ e) :
    |v-Real.sin ((512-(i:ℝ))*(Real.pi/512))| ≤ e ∧
    |-v-Real.sin ((512+(i:ℝ))*(Real.pi/512))| ≤ e ∧
    |-v-Real.sin ((1024-(i:ℝ))*(Real.pi/512))| ≤ e := by
  let a := (i:ℝ)*(Real.pi/512)
  rw [show (512-(i:ℝ))*(Real.pi/512) = Real.pi-a by unfold a; ring,
    show (512+(i:ℝ))*(Real.pi/512) = Real.pi+a by unfold a; ring,
    show (1024-(i:ℝ))*(Real.pi/512) = 2*Real.pi-a by unfold a; ring,
    Real.sin_pi_sub, add_comm Real.pi a, Real.sin_add_pi, Real.sin_sub, Real.sin_two_pi, Real.cos_two_pi, zero_mul, one_mul, zero_sub]
  rw [abs_le] at h
  unfold a
  simp only [abs_le]
  exact ⟨h,by constructor <;> constructor <;> linarith⟩

def parse (s : String) : Option (List ℚ) :=
  (s.splitOn ";").mapM fun row => do
    let [a,b] := row.splitOn "/" | none
    let d ← b.toNat?
    guard (d > 0)
    return ((← a.toInt?) : ℚ)/d

def quadrant (s : String) (tol : ℚ) :=
  match parse s with
  | none => false
  | some xs => xs.length == 257 && xs.zipIdx.all fun p => check p.2 p.1 tol

theorem quadrant_bound {s : String} {tol : ℚ} (h : quadrant s tol) :
    ∃ xs, parse s = some xs ∧ xs.length = 257 ∧ ∀ p ∈ xs.zipIdx,
      |(p.1:ℝ)-Real.sin (p.2*(Real.pi/512))| ≤ tol+11/10^19 := by
  unfold quadrant at h
  split at h
  · contradiction
  · rename_i xs he
    simp only [Bool.and_eq_true,beq_iff_eq,List.all_eq_true] at h
    exact ⟨xs,he,h.1,fun p hp => sound (h.2 p hp)⟩

end Celestine.GridCertificate

namespace Celestine.GridCertificate
open DeltaT.FloatAudit

/-- A backend that passes the native quadrant assertion inherits the
    rotation kernel's 4e-16 premise. Include both binary64 rounding of
    the decimal threshold and subtraction of the captured ordinate. -/
theorem native_grid {s exact oracle d threshold : ℝ}
    (referenceError : |oracle-exact| ≤ 58/10^18+11/10^19)
    (thresholdWord : Rounded (34/10^17) threshold)
    (subtraction : Rounded (s-oracle) d)
    (observed : |d| ≤ threshold) : |s-exact| ≤ 4/10^16 := by
  have rev := abs_sub_abs_le_abs_sub (s-oracle) d
  rw [abs_sub_comm (s-oracle) d] at rev
  have total := abs_sub_le s oracle exact
  norm_num [Rounded,u,tiny,abs_le] at thresholdWord
  norm_num [Rounded,u,tiny] at subtraction
  linarith

end Celestine.GridCertificate
