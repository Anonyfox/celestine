import Celestine.Binary64
import Mathlib.Algebra.Order.Round

/-! Derive the bound used by the harmonic proofs from finite nearest
    rounding. No hypothesis about input being normal or about tie choice. -/
namespace Celestine.Binary64
open HarmonicReduction DeltaT.FloatAudit

noncomputable def last : ℝ := ((2:ℝ)^53-1)*2^971

private theorem close_grid (x : ℝ) (e : ℤ)
    (lo : -1074 ≤ e) (hi : e ≤ 971) (mag : |x| < 2^53*(2:ℝ)^e)
    (top : |x| ≤ last) :
    ∃ v, Word v ∧ |v-x| ≤ (2:ℝ)^e/2 := by
  let s := (2:ℝ)^e
  let n := round (x/s)
  have pos : 0 < s := by unfold s; positivity
  have bound : |x/s-(n:ℝ)| ≤ 1/2 := abs_sub_round _
  have gap : |(n:ℝ)*s-x| ≤ s/2 := by
    have := mul_le_mul_of_nonneg_right bound pos.le
    rw [← abs_of_pos pos,← abs_mul,abs_of_pos pos,sub_mul,div_mul_cancel₀ _ pos.ne',abs_sub_comm] at this
    linarith
  have aux : |(n:ℝ)| ≤ |x/s|+1/2 := by
    have := abs_add_le (x/s) ((n:ℝ)-x/s)
    rw [add_sub_cancel,abs_sub_comm] at this
    linarith
  rw [abs_div,abs_of_pos pos] at aux
  have small : |x|/s < 2^53 := (div_lt_iff₀ pos).mpr mag
  have limit : |n| < (2:ℤ)^53+1 := by
    have : |(n:ℝ)| < 2^53+1 := by linarith
    exact_mod_cast this
  refine ⟨(n:ℝ)*s,?_,gap⟩
  by_cases hn : |n| < 2^53
  · exact ⟨n,e,hn,lo,hi,rfl⟩
  have he : e < 971 := by
    by_contra! h
    have hs : s = (2:ℝ)^971 := by
      unfold s
      rw [show e=971 by omega]; exact zpow_natCast _ 971
    have : |x|/s ≤ 2^53-1 := by
      rw [div_le_iff₀ pos,hs]; exact top
    have hn' : 2^53 ≤ |(n:ℝ)| := by exact_mod_cast le_of_not_gt hn
    linarith
  have h : n = 2^53 ∨ n = -(2^53) := by
    rw [abs_eq (by norm_num : (0:ℤ) ≤ 2^53) |>.symm]
    omega
  rcases h with h|h
  · refine ⟨2^52,e+1,by decide,by omega,by omega,?_⟩
    unfold s
    rw [h,zpow_add₀ (by norm_num : (2:ℝ) ≠ 0)]
    push_cast
    ring
  · refine ⟨-(2^52),e+1,by decide,by omega,by omega,?_⟩
    unfold s
    rw [h,zpow_add₀ (by norm_num : (2:ℝ) ≠ 0)]
    push_cast
    ring

theorem error {x y : ℝ} (finite : |x| ≤ last)
    (best : ∀ v, Word v → |y-x| ≤ |v-x|) :
    |y-x| ≤ max (|x|/2^53) ((2:ℝ)^(-1075:ℤ)) := by
  by_cases normal : (2:ℝ)^(-1022:ℤ) ≤ |x|
  · obtain ⟨k,hk,hk'⟩ := exists_mem_Ico_zpow
      (lt_of_lt_of_le (by positivity) normal) (by norm_num : (1:ℝ) < 2)
    have low : -1022 ≤ k := by
      by_contra! lt
      exact hk'.not_ge ((zpow_le_zpow_right₀ (by norm_num : (1:ℝ) ≤ 2)
        (show k+1 ≤ -1022 by omega)).trans normal)
    have high : k ≤ 1023 := by
      by_contra! gt
      have h := (zpow_le_zpow_right₀ (by norm_num : (1:ℝ) ≤ 2)
        (show 1024 ≤ k by omega)).trans (hk.trans finite)
      have q : (2:ℝ)^(1024:ℤ) = 2^53*2^971 := by
        rw [show (1024:ℤ) = (1024:ℕ) by decide, zpow_natCast, ← pow_add]
      unfold last at h
      rw [q] at h
      exact (mul_lt_mul_of_pos_right (sub_lt_self _ (by norm_num : (0:ℝ) < 1)) (by positivity)).not_ge h
    have shift : (2:ℝ)^k = 2^52*2^(k-52) := by
      conv => lhs; rw [show k = 52+(k-52) by omega]
      rw [zpow_add₀ (by norm_num : (2:ℝ) ≠ 0)]; norm_num
    rw [zpow_add₀ (by norm_num : (2:ℝ) ≠ 0),zpow_one,shift] at hk'
    obtain ⟨v,hv,b⟩ := close_grid x (k-52) (by omega) (by omega) (by linarith) finite
    rw [shift] at hk
    exact (best v hv).trans (b.trans (le_max_of_le_left (by linarith)))
  · obtain ⟨v,hv,b⟩ := close_grid x (-1074) (by decide) (by decide)
      (by
        have h : (2:ℝ)^(-1022:ℤ) = 2^52*2^(-1074:ℤ) := by
          rw [show (-1022:ℤ) = 52+(-1074) by decide,zpow_add₀ (by norm_num : (2:ℝ) ≠ 0)]
          norm_num
        linarith [show (0:ℝ) < 2^(-1074:ℤ) by positivity]) finite
    exact (best v hv).trans (b.trans (le_max_of_le_right (by
      rw [show (-1075:ℤ) = -1074-1 by decide,zpow_sub₀ (by norm_num : (2:ℝ) ≠ 0),zpow_one])))

theorem rounded {x y : ℝ} (finite : |x| ≤ last)
    (best : ∀ v, Word v → |y-x| ≤ |v-x|) : Rounded x y := by
  apply (error finite best).trans
  apply max_le
  · norm_num [u,tiny]; linarith
  · have := abs_nonneg x
    have := zpow_le_zpow_right₀ (by norm_num : (1:ℝ) ≤ 2) (by decide : (-1075:ℤ) ≤ -100)
    norm_num at this
    norm_num [u,tiny]; linarith

theorem nearest_contract (rnd : ℝ → ℝ)
    (words : ∀ x, |x| ≤ 2^54 → Word (rnd x))
    (best : ∀ x, |x| ≤ 2^54 → ∀ v, Word v → |rnd x-x| ≤ |v-x|) :
    Nearest rnd :=
  ⟨words,best,fun x hx => rounded (hx.trans (by
    have := pow_le_pow_right₀ (by norm_num : (1:ℝ) ≤ 2) (by decide : (54:ℕ) ≤ 971)
    unfold last; exact this.trans (le_mul_of_one_le_left (by positivity) (by norm_num)))) (best x hx)⟩

end Celestine.Binary64
