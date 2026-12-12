import Celestine.HarmonicReduction

/-! Exact certification of binary64 literals and arithmetic results.
  An exponent denotes the place of the lowest mantissa bit. We allow
  both zeros in the real model. Infinities and NaNs have no Word. -/
namespace Celestine.Binary64
open HarmonicReduction DeltaT.FloatAudit

/-- Adjacent distances change by a factor two at a normal binade edge.
    The minimum normal shares its grid with the subnormals. -/
def bottom (m e : ℤ) := m = 2^52 ∧ -1074 < e
instance (m e : ℤ) : Decidable (bottom m e) := by unfold bottom; infer_instance

private theorem grid {v : ℝ} (hv : Word v) (e : ℤ) :
    (∃ k : ℤ, v = k*(2:ℝ)^e) ∨
    (-1074 < e ∧ v ≤ ((2:ℝ)^52-1/2)*2^e) := by
  obtain ⟨n,d,hn,lo,_,rfl⟩ := hv
  by_cases h : e ≤ d
  · left
    obtain ⟨j,hj⟩ : ∃ j : ℕ, d-e = j := ⟨(d-e).toNat, by omega⟩
    refine ⟨n*2^j, ?_⟩
    rw [show d = (j:ℤ)+e by omega,zpow_add₀ (by norm_num : (2:ℝ) ≠ 0)]
    push_cast
    rw [zpow_natCast]
    ring
  right
  refine ⟨by omega,?_⟩
  have := le_abs_self n
  have nle : (n:ℝ) ≤ 2^53-1 := by exact_mod_cast (show n ≤ (2:ℤ)^53-1 by omega)
  have ex : (2:ℝ)^d ≤ 2^(e-1) := zpow_le_zpow_right₀ (by norm_num) (by omega)
  have r := mul_le_mul nle ex (by positivity) (by norm_num)
  rw [zpow_sub₀ (by norm_num : (2:ℝ) ≠ 0),zpow_one] at r
  linarith

def Canonical (m e : ℤ) := 0 ≤ m ∧ m < 2^53 ∧ -1074 ≤ e ∧ e ≤ 971 ∧
  (e = -1074 ∨ 2^52 ≤ m)

theorem representable {m e : ℤ} (hm : Canonical m e) : Word (m*(2:ℝ)^e) :=
  ⟨m,e,by rw [abs_of_nonneg hm.1]; exact hm.2.1, hm.2.2.1,hm.2.2.2.1,rfl⟩

theorem spacing {m e : ℤ} (hm : Canonical m e) (v : ℝ) (hv : Word v) :
    let a := (m:ℝ)*2^e
    let s := (2:ℝ)^e
    v = a ∨ v ≤ a-(if bottom m e then s/2 else s) ∨ a+s ≤ v := by
  intro a s
  have pos : 0 < s := by unfold s; positivity
  rcases grid hv e with ⟨k,hk⟩|⟨he,hv'⟩
  · rw [hk]
    rcases lt_trichotomy k m with h|h|h
    · right; left
      have hh : (k:ℝ) ≤ m-1 := by exact_mod_cast (show k ≤ m-1 by omega)
      have := mul_le_mul_of_nonneg_right hh pos.le
      change (k:ℝ)*s ≤ (m:ℝ)*s-_
      split <;> linarith
    · left; rw [h]
    · right; right
      have hh : (m:ℝ)+1 ≤ k := by exact_mod_cast (show m+1 ≤ k by omega)
      have := mul_le_mul_of_nonneg_right hh pos.le
      change (m:ℝ)*s+s ≤ (k:ℝ)*s
      linarith
  · right; left
    change v ≤ ((2:ℝ)^52-1/2)*s at hv'
    change v ≤ (m:ℝ)*s-_
    split
    · rename_i h
      rw [h.1]
      push_cast
      linarith
    · rename_i h
      have hh : (2:ℝ)^52+1 ≤ m := by
        unfold Canonical at hm
        unfold bottom at h
        exact_mod_cast (show (2:ℤ)^52+1 ≤ m by omega)
      linarith [mul_le_mul_of_nonneg_right hh pos.le]

/-- A local midpoint test certifies global nearest among all finite words.
    For ties the executable rational test below also checks even parity. -/
theorem nearest {x : ℝ} {m e : ℤ} (hm : Canonical m e)
    (lo : (m:ℝ)*2^e-(if bottom m e then (2:ℝ)^e/4 else (2:ℝ)^e/2) ≤ x)
    (hi : x ≤ (m:ℝ)*2^e+(2:ℝ)^e/2) (v : ℝ) (hv : Word v) :
    |(m:ℝ)*2^e-x| ≤ |v-x| := by
  have : 0 < (2:ℝ)^e := by positivity
  rcases spacing hm v hv with h|h|h
  · rw [h]
  · rw [abs_le]
    split_ifs at lo h <;> constructor <;> linarith [le_abs_self (v-x),neg_le_abs (v-x)]
  · rw [abs_le]
    constructor <;> linarith [le_abs_self (v-x),neg_le_abs (v-x)]

/-- Scaled integer test for an exact, unsigned rational num/den.
    For negative inputs apply symmetry. -/
def accepts (num den m e : ℤ) : Bool :=
  let d := den*2^e.toNat
  let k := num*2^(-e).toNat-m*d
  let a := if bottom m e then 4*k else 2*k
  decide (0 ≤ num ∧ 0 < den ∧ 0 ≤ m ∧ m < 2^53 ∧ -1074 ≤ e ∧ e ≤ 971 ∧
    (e = -1074 ∨ 2^52 ≤ m) ∧ -d ≤ a ∧ 2*k ≤ d ∧
    (a = -d ∨ 2*k = d → m%2 = 0))

theorem accepts_sound {num den m e : ℤ} (h : accepts num den m e) :
    Word (m*(2:ℝ)^e) ∧
    ∀ v, Word v → |(m:ℝ)*2^e-num/den| ≤ |v-(num:ℝ)/den| := by
  simp only [accepts,decide_eq_true_eq] at h
  obtain ⟨_,hd,hm,hu,he,hmax,hn,hl,hr,_⟩ := h
  have hc : Canonical m e := ⟨hm,hu,he,hmax,hn⟩
  refine ⟨representable hc,nearest hc ?_ ?_⟩
  all_goals
    have d : 0 < (den:ℝ) := by exact_mod_cast hd
    have hi : 2*((num:ℝ)*2^(-e).toNat-m*(den*2^e.toNat)) ≤ den*2^e.toNat :=
      by exact_mod_cast hr
    have ee : (2:ℝ)^e = 2^e.toNat/2^(-e).toNat := by
      conv => lhs; rw [show e = (e.toNat:ℤ)-(-e).toNat by omega]
      rw [zpow_sub₀ (by norm_num : (2:ℝ) ≠ 0)]
      simp only [zpow_natCast]
    rw [ee]
  · split_ifs at hl ⊢
    · have low : -((den:ℝ)*2^e.toNat) ≤ 4*((num:ℝ)*2^(-e).toNat-m*(den*2^e.toNat)) :=
        by exact_mod_cast hl
      field_simp
      linarith
    · have low : -((den:ℝ)*2^e.toNat) ≤ 2*((num:ℝ)*2^(-e).toNat-m*(den*2^e.toNat)) :=
        by exact_mod_cast hl
      field_simp
      linarith
  · field_simp
    linarith

theorem negate_word {v : ℝ} (h : Word v) : Word (-v) := by
  obtain ⟨m,e,hm,lo,hi,rfl⟩ := h
  exact ⟨-m,e,by simpa,lo,hi,by simp⟩

theorem negative {x y : ℝ} (h : ∀ v, Word v → |y-x| ≤ |v-x|) :
    ∀ v, Word v → |-y- -x| ≤ |v- -x| := by
  intro v hv
  rw [show -y- -x = -(y-x) by ring, show v- -x = -(-v-x) by ring,abs_neg,abs_neg]
  exact h (-v) (negate_word hv)
end Celestine.Binary64
