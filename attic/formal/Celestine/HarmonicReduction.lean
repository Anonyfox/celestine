import Celestine.HarmonicPhase
import Celestine.DeltaTFloat

namespace Celestine.HarmonicReduction
open HarmonicPhase DeltaT.FloatAudit

/-- Finite dyadics representable with a binary64 significand and exponent. -/
def Word (x : ℝ) : Prop := ∃ m e : ℤ, |m| < 2^53 ∧ -1074 ≤ e ∧ e ≤ 971 ∧
  x = m * (2:ℝ)^e

/-- The reducer only rounds small finite arguments. Both nearest tie choices
    satisfy this contract. The relative-error envelope includes underflow. -/
structure Nearest (rnd : ℝ → ℝ) : Prop where
  word : ∀ x, |x| ≤ 2^54 → Word (rnd x)
  nearest : ∀ x, |x| ≤ 2^54 → ∀ v, Word v → |rnd x-x| ≤ |v-x|
  error : ∀ x, |x| ≤ 2^54 → Rounded x (rnd x)

private theorem integer_word (n : ℤ) (small : |n| < 2^53) : Word n :=
  ⟨n,0,small,by decide,by decide,by simp⟩

theorem fixed {rnd : ℝ → ℝ} (f : Nearest rnd) {x : ℝ}
    (small : |x| ≤ 2^54) (w : Word x) : rnd x = x := by
  have := f.nearest x small x w
  simpa [abs_nonpos_iff, sub_eq_zero] using this

private theorem integral_bin {x : ℝ} (w : Word x) (large : 2^52 ≤ x) :
    ∃ k : ℤ, x = k := by
  obtain ⟨m,e,hm,_,_,rfl⟩ := w
  by_cases pos : 0 ≤ e
  · lift e to ℕ using pos
    exact ⟨m*2^e,by push_cast; simp⟩
  · have exp : (2:ℝ)^e ≤ (2:ℝ)^(-1:ℤ) := zpow_le_zpow_right₀ (by norm_num) (by omega)
    norm_num at exp
    have mag : |(m:ℝ)| < 2^53 := by exact_mod_cast hm
    have v := mul_le_mul_of_nonneg_left exp (abs_nonneg (m:ℝ))
    have v' := le_abs_self ((m:ℝ)*2^e)
    rw [abs_mul,abs_of_pos (by positivity : 0 < (2:ℝ)^e)] at v'
    exfalso; linarith

noncomputable def magic : ℝ := 6755399441055744
noncomputable def invPi : ℝ := 5734161139222659/18014398509481984

/-- The shifted sum is integral throughout its binade. Comparison with
    floor(q+1/2) is enough even at ties. Subtracting the shift is exact. -/
theorem index {rnd} (f : Nearest rnd) (q : ℝ) (hq : |q| ≤ 171000000) :
    ∃ n : ℤ, rnd (rnd (q+magic)-magic) = n ∧ |(n:ℝ)-q| ≤ 1/2 := by
  obtain ⟨l,h⟩ := abs_le.mp hq
  let k := ⌊q+1/2⌋
  have kl := Int.floor_le (q+1/2)
  have kh := Int.lt_floor_add_one (q+1/2)
  change (k:ℝ) ≤ _ at kl
  change _ < (k:ℝ)+1 at kh
  have bw : |q+magic| ≤ 2^54 := by rw [abs_le]; dsimp [magic]; constructor <;> linarith
  have wm : |k+6755399441055744| < (2:ℤ)^53 := by
    have : |(k:ℝ)+6755399441055744| < 2^53 := by rw [abs_lt]; constructor <;> linarith
    exact_mod_cast this
  have near := f.nearest _ bw _ (integer_word _ wm)
  push_cast at near
  have d : |(k:ℝ)+6755399441055744-(q+magic)| ≤ 1/2 := by
    rw [abs_le]; dsimp [magic]; constructor <;> linarith
  have close := near.trans d
  obtain ⟨cl,ch⟩ := abs_le.mp close
  obtain ⟨i,hi⟩ := integral_bin (f.word _ bw) (by dsimp [magic] at *; linarith)
  let n := i-6755399441055744
  have eq : rnd (q+magic)-magic = n := by rw [hi]; simp [n,magic]
  have en : |(n:ℝ)-q| ≤ 1/2 := by
    rw [← eq, sub_sub, add_comm magic]; exact close
  have ns : |(n:ℝ)| < 2^53 := by
    obtain ⟨a,b⟩ := abs_le.mp en
    rw [abs_lt]; constructor <;> linarith
  refine ⟨n,?_,en⟩
  rw [eq, fixed f (by linarith : |(n:ℝ)| ≤ 2^54) (integer_word _ (by exact_mod_cast ns))]

theorem round_budget {rnd} (f : Nearest rnd) {v b : ℝ} (hb : |v| ≤ b)
    (small : b ≤ 2^54) : |rnd v-v| ≤ b/2^53+1/2^100 := by
  have h := f.error v (hb.trans small)
  norm_num [Rounded,u,tiny] at h ⊢
  linarith

/-- A fused multiply-add feeds the exact product to its rounded addition.
    Separate binary64 operations round the product first. -/
noncomputable def intermediate (rnd : ℝ → ℝ) (fused : Bool) (x : ℝ) :=
  if fused then x else rnd x

theorem product_budget {rnd} (f : Nearest rnd) (fused : Bool) {v b : ℝ}
    (hb : |v| ≤ b) (small : b ≤ 2^54) :
    |intermediate rnd fused v-v| ≤ b/2^53+1/2^100 := by
  cases fused
  · exact round_budget f hb small
  · simp only [intermediate, if_true, sub_self, abs_zero]
    have := (abs_nonneg v).trans hb
    positivity

/-- Operation-by-operation bound for Harmonics.multiple and remainder.
    Only the high-word product needs an exactness argument. Its numerator
    uses at most 50 bits. The two subtractions may each round normally. -/
theorem reduction {rnd} (f : Nearest rnd) (quotientFused lowFused : Bool) (x : ℝ) (hx : |x| ≤ 1048576) :
    let q := intermediate rnd quotientFused (x*invPi)
    let n := rnd (rnd (q+magic)-magic)
    let r := rnd (rnd (x-rnd (n*high))-intermediate rnd lowFused (n*low))
    ∃ i : ℤ, n = i ∧ |i| < 334000 ∧ |r| ≤ 1.571 ∧ |r-(x-i*Real.pi)| ≤ 4/10^16 := by
  dsimp only
  let q := intermediate rnd quotientFused (x*invPi)
  have ip : 0 ≤ invPi := by norm_num [invPi]
  have qi : |x*invPi| ≤ 333773 := by
    rw [abs_mul,abs_of_nonneg ip]; unfold invPi
    linarith
  have qe := product_budget f quotientFused qi (by norm_num)
  change |q-x*invPi| ≤ _ at qe
  obtain ⟨a,b⟩ := abs_le.mp qe
  obtain ⟨c,d⟩ := abs_le.mp qi
  have qsize : |q| ≤ 334000 := by rw [abs_le]; constructor <;> linarith
  obtain ⟨i,ind,near⟩ := index f q (qsize.trans (by norm_num))
  change rnd (rnd (q+magic)-magic) = _ at ind
  change ∃ i : ℤ, rnd (rnd (q+magic)-magic) = i ∧ _
  refine ⟨i,ind,?_⟩
  rw [ind]
  obtain ⟨j,k⟩ := abs_le.mp near
  have im : |(i:ℝ)| < 334000 := by rw [abs_lt]; constructor <;> linarith
  have ii : |i| < 334000 := by exact_mod_cast im
  refine ⟨ii,?_⟩
  have hd : Word ((i:ℝ)*high) := by
    refine ⟨i*1686629713,-29,?_,by decide,by decide,?_⟩
    · rw [abs_mul]; norm_num; omega
    · norm_num [high]; ring
  have ihigh := fixed f (x := (i:ℝ)*high) (by
    rw [abs_mul, abs_of_nonneg (by norm_num [high] : 0 ≤ high)]; unfold high; linarith) hd
  rw [ihigh]
  have mismatch : |1-invPi*Real.pi| ≤ 1/10^16 := by
    rw [abs_le]; unfold invPi
    constructor <;> linarith [Real.pi_gt_d20,Real.pi_lt_d20]
  have e₁ := mul_le_mul hx mismatch (abs_nonneg _) (by norm_num : (0:ℝ) ≤ 1048576)
  rw [← abs_mul] at e₁
  have e₂ : |x*invPi-i| ≤ 0.500000001 := by rw [abs_le]; constructor <;> linarith
  have e₃ := mul_le_mul e₂ (le_of_lt Real.pi_lt_d6) (le_of_lt Real.pi_pos) (by norm_num)
  have epi : |x-(i:ℝ)*Real.pi| ≤ 1.5708 := by
    rw [show x-(i:ℝ)*Real.pi = x*(1-invPi*Real.pi)+(x*invPi-i)*Real.pi by ring]
    apply (abs_add_le ..).trans
    rw [abs_mul (x*invPi-i),abs_of_pos Real.pi_pos]
    linarith
  have ilow : |(i:ℝ)*low| ≤ 0.000041 := by
    rw [abs_mul, abs_of_nonneg (by norm_num [low] : 0 ≤ low)]
    unfold low; linarith
  have split := mul_le_mul im.le split_pi_precise.le (abs_nonneg _) (by norm_num)
  rw [← abs_mul] at split
  have first : |x-(i:ℝ)*high| ≤ 1.5709 := by
    rw [show x-(i:ℝ)*high = (x-i*Real.pi)+i*(Real.pi-(high+low))+i*low by ring]
    exact (abs_add_le ..).trans (by linarith [abs_add_le (x-i*Real.pi) (i*(Real.pi-(high+low)))])
  have er₁ := round_budget f first (by norm_num)
  have er₂ := product_budget f lowFused ilow (by norm_num)
  have rd {a b d e : ℝ} (h : |a-b| ≤ e) (h' : |b| ≤ d) : |a| ≤ e+d := by
    simpa using (abs_add_le (a-b) b).trans (add_le_add h h')
  have sub : |rnd (x-(i:ℝ)*high)-intermediate rnd lowFused (i*low)| ≤ 1.571 := by
    apply (abs_sub ..).trans
    linarith [rd er₁ first,rd er₂ ilow]
  have er₃ := round_budget f sub (by norm_num)
  have err : |rnd (rnd (x-i*high)-intermediate rnd lowFused (i*low))-(x-i*Real.pi)| ≤ 4/10^16 := by
    rw [abs_le] at er₁ er₂ er₃ split ⊢
    constructor <;> linarith
  exact ⟨(rd err epi).trans (by norm_num),err⟩

end Celestine.HarmonicReduction
