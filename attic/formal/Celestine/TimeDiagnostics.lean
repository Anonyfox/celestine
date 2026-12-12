import Mathlib.Data.Real.Archimedean
import Mathlib.Tactic.Linarith
import Mathlib.Tactic.Ring

namespace Celestine.TimeDiagnostics

/-- Decimal candidates at a fixed precision form a lattice. The next
    precision includes the same value with a trailing zero. -/
theorem refine_decimal (digit : ℤ) (step : ℝ) :
    (10*digit:ℤ)*(step/10) = (digit:ℝ)*step := by push_cast; ring

/-- For nearest-even binary parsing, either both rounding endpoints belong
    to x, or both belong to its neighbors. The lower and upper radii can
    differ at powers of two. -/
def accepts (closed : Bool) (x lower upper v : ℝ) : Prop :=
  if closed then x-lower ≤ v ∧ v ≤ x+upper else x-lower < v ∧ v < x+upper

/-- On a decimal lattice take the nearest decimal to x. If some decimal
    round trips but the nearest misses the narrower side at a power of two,
    its successor works. This checks the special case in shortest(). -/
theorem nearest_or_successor (x lo hi step : ℝ) (n k : ℤ) (closed : Bool)
    (positive : 0 < step) (radii : 0 ≤ lo ∧ lo ≤ hi)
    (nearest : |x - n*step| ≤ |x - k*step|)
    (half : |x-n*step| ≤ step/2)
    (good : accepts closed x lo hi (k*step)) :
    accepts closed x lo hi (n*step) ∨ accepts closed x lo hi ((n+1)*step) := by
  obtain ⟨hl,hu⟩ := abs_le.mp half
  by_cases left : k ≤ n
  · left
    have le := mul_le_mul_of_nonneg_right (show (k:ℝ) ≤ n by exact_mod_cast left) positive.le
    cases closed <;> simp [accepts] at * <;> constructor <;> first | linarith |
      (by_contra! h; rw [abs_of_nonpos (by linarith : x-n*step ≤ 0)] at nearest;
       rcases le_total 0 (x-k*step) with p|p <;>
       first | (rw [abs_of_nonneg p] at nearest; linarith) | (rw [abs_of_nonpos p] at nearest; linarith))
  · have le := mul_le_mul_of_nonneg_right (show (n:ℝ)+1 ≤ k by exact_mod_cast (show n+1 ≤ k by omega)) positive.le
    rw [add_mul, one_mul] at le ⊢
    cases closed
    · simp [accepts] at good ⊢
      by_cases h : x-lo < n*step
      · left; constructor <;> linarith
      · right; constructor <;> linarith
    · simp [accepts] at good ⊢
      by_cases h : x-lo ≤ n*step
      · left; constructor <;> linarith
      · right; constructor <;> linarith

/-- A dyadic magnitude n/2^p is exactly halfway at six decimal places
    only if 128 times that magnitude is an odd integer. This makes the
    native remainder test exhaustive, including subnormals. -/
theorem six_tie_iff (n p : ℕ) :
    (∃ z : ℕ, z%2=1 ∧ z*2^p = n*2000000) ↔
      ∃ k : ℕ, k%2=1 ∧ k*2^p = n*128 := by
  constructor
  · rintro ⟨z,odd,h⟩
    have cp : Nat.Coprime 15625 (2^p) := (show Nat.Coprime 15625 2 by decide).pow_right p
    have div : 15625 ∣ z*2^p := ⟨n*128, by rw [h]; ring⟩
    obtain ⟨k,eq⟩ := cp.dvd_of_dvd_mul_right div
    subst z
    refine ⟨k,?_,?_⟩
    · simpa [Nat.mul_mod, Nat.mod_mod] using odd
    · apply Nat.mul_left_cancel (n := 15625) (by decide)
      calc
        15625*(k*2^p) = 15625*k*2^p := by ring
        _ = n*2000000 := h
        _ = 15625*(n*128) := by ring
  · rintro ⟨k,odd,h⟩
    refine ⟨k*15625,?_,?_⟩
    · simpa [Nat.mul_mod, Nat.mod_mod] using odd
    · rw [show k*15625*2^p = k*2^p*15625 by ring, h]; ring

/-- Seventeen significant digits always land strictly inside both
    binary rounding midpoints. Smallest subnormal spacing only enlarges
    this relative margin. unit is the smaller adjacent binary64 spacing. -/
theorem seventeen (x decade unit decimal : ℝ) (positive : 0 < x)
    (scale : 0 < decade ∧ decade ≤ x) (grid : x ≤ 2^53 * unit)
    (error : |decimal-x| ≤ decade/(2*10^16)) : |decimal-x| < unit/2 := by
  linarith

/-- At powers of two the lower spacing is half the upper spacing and
    x = 2^53 times that lower spacing. In a regular binade the significand
    has at most 53 bits. Both cases meet the 17-digit lower-margin bound. -/
theorem binade_margin (m unit : ℝ) (bound : m ≤ 2^53) (positive : 0 < unit) :
    m*unit ≤ 2^53*unit := mul_le_mul_of_nonneg_right bound positive.le

/-- Decimal half ties for six printed places. At k/128 with odd k,
    printf's ties-to-even needs a last-digit increment exactly for k mod 4 = 1. -/
theorem fixed_six_tie (k : ℕ) (odd : k%2=1) :
    let twice := k*15625
    let low := twice/2
    low + (if low%2=0 then 0 else 1) + (if k%4=1 then 1 else 0) = (twice+1)/2 ∧
      (k%4=1 → low%10 < 9) := by
  dsimp only
  have div : k*15625/2 = k*7812+k/2 := by omega
  have div' : (k*15625+1)/2 = k*7812+k/2+1 := by omega
  rw [div, div']
  have parity : (k*7812+k/2)%2 = k/2%2 := by omega
  rw [parity]
  split_ifs <;> constructor <;> omega

open Classical

private theorem mod4_units (k q : ℕ) (h : k*15625=2*q+1) : k%4=1 ↔ q%2=0 := by
  have reduced : k%4=(2*q+1)%4 := by
    calc
      k%4 = (k*15625)%4 := by rw [Nat.mul_mod]; norm_num
      _ = _ := congrArg (·%4) h
  clear h
  omega

/-- The native toFixed(6) correction matches ECMAScript's tie direction
    for every finite dyadic magnitude n/2^p in the fixed-notation branch.
    q is its lower millionth, r the exact remainder. -/
theorem fixed_units (n p q r : ℕ) (decomp : n*1000000 = q*2^p+r) (remainder : r < 2^p) :
    (q + (if 2^p < 2*r ∨ (2*r = 2^p ∧ q%2=1) then 1 else 0) +
      (if ∃ k : ℕ, k%4=1 ∧ k*2^p=n*128 then 1 else 0)) =
    q + (if 2^p ≤ 2*r then 1 else 0) := by
  classical
  have pos : 0 < 2^p := by positivity
  have key : (∃ k : ℕ, k%4=1 ∧ k*2^p=n*128) ↔ 2*r=2^p ∧ q%2=0 := by
    constructor
    · rintro ⟨k,mod4,hk⟩
      have prod : k*15625*2^p = 2*(q*2^p+r) := by
        calc
          _ = k*2^p*15625 := by ring
          _ = 2*(n*1000000) := by rw [hk]; ring
          _ = _ := by rw [decomp]
      have l : 2*q ≤ k*15625 := by
        by_contra! h
        have := Nat.mul_lt_mul_of_pos_right h pos
        rw [show 2*q*2^p=2*(q*2^p) by ring,prod] at this; omega
      have u : k*15625 < 2*q+2 := by
        by_contra! h
        have := Nat.mul_le_mul_right (2^p) h
        rw [prod, show (2*q+2)*2^p=2*(q*2^p)+2*2^p by ring] at this
        omega
      have odd : k*15625=2*q+1 := by omega
      rw [odd, show (2*q+1)*2^p=2*(q*2^p)+2^p by ring] at prod
      exact ⟨by omega,(mod4_units k q odd).mp mod4⟩
    · rintro ⟨tie,even⟩
      have h : (2*q+1)*2^p=n*2000000 := by
        calc
          _ = 2*(q*2^p)+2^p := by ring
          _ = 2*(n*1000000) := by rw [decomp, ←tie]; ring
          _ = _ := by ring
      obtain ⟨k,odd,hk⟩ := (six_tie_iff n p).mp ⟨2*q+1,by omega,h⟩
      have same : k*15625=2*q+1 := by
        apply Nat.mul_right_cancel pos
        calc
          k*15625*2^p = k*2^p*15625 := by ring
          _ = (2*q+1)*2^p := by rw [hk,h]; ring
      exact ⟨k,(mod4_units k q same).mpr even,hk⟩
  simp_rw [key]; split_ifs <;> omega

/-- Binary search used by the shortest spelling path. good(p) means that
    precision p has a round-tripping decimal. The supplied upper endpoint
    already has a successful spelling. -/
def shortest (good : ℕ → Bool) (lo hi : ℕ) : ℕ :=
  if lo < hi then
    let mid := (lo+hi)/2
    if good mid then shortest good lo mid else shortest good (mid+1) hi
  else lo
termination_by hi-lo
decreasing_by all_goals omega

theorem shortest_eq (good : ℕ → Bool) (lo hi first : ℕ) (hl : lo ≤ first)
    (hh : first ≤ hi) (spec : ∀ i, lo ≤ i → i ≤ hi → (good i = true ↔ first ≤ i)) :
    shortest good lo hi = first := by
  rw [shortest]; split
  · dsimp only; split <;> rename_i h
    · refine shortest_eq good _ _ first hl ((spec _ (by omega) (by omega)).mp h) ?_
      intro i l r; exact spec i l (by omega)
    · refine shortest_eq good _ _ first ?_ hh ?_
      · have := mt (spec _ (by omega) (by omega)).mpr h; omega
      · intro i l r; exact spec i (by omega) r
  · omega
termination_by hi-lo
decreasing_by all_goals omega

/-- The four decimal layouts in number::toString, with decimal point
    position k counted from the start of the nonempty significand.
    The public special values and sign are applied outside this function. -/
inductive Layout where | integral | embeddedPoint | leadingZero | scientific
  deriving DecidableEq

def sourceLayout (k : ℤ) (digits : ℕ) : Layout :=
  if k ≤ -6 ∨ 21 < k then .scientific
  else if k ≤ 0 then .leadingZero
  else if (digits:ℤ) ≤ k then .integral else .embeddedPoint

theorem ecma_layout (k : ℤ) (n : ℕ) (digits : 0 < n) :
    sourceLayout k n =
      (if (n:ℤ) ≤ k ∧ k ≤ 21 then .integral
       else if 0 < k ∧ k ≤ 21 then .embeddedPoint
       else if -6 < k ∧ k ≤ 0 then .leadingZero else .scientific) := by
  unfold sourceLayout; split_ifs <;> first | rfl | omega

/-- Trimming zeroes from the right of a significand while retaining its
    decimal point position preserves its exact value. -/
theorem trim_decimal (c : ℚ) (k : ℤ) : (c*10)*10^(k-1) = c*10^k := by
  rw [zpow_sub₀ (by norm_num : (10:ℚ) ≠ 0), zpow_one]; ring

/-- The two fractional digit branches of fixed_message print exactly
    cents/100. Trailing zero removal is exact also when cents = 0. -/
theorem cents_digits (c : ℕ) (valid : c < 100) :
    c = 10*(c/10) + c%10 ∧ c/10 < 10 ∧ c%10 < 10 ∧
      (c%10=0 → (c:ℚ)/100 = ((c/10:ℕ):ℚ)/10) := by
  refine ⟨by omega,by omega,by omega,?_⟩
  intro zero
  have eq : c=10*(c/10) := by omega
  have castEq : (c:ℚ) = 10*((c/10:ℕ):ℚ) := by exact_mod_cast eq
  linarith

/-- Buffer filling keeps the working integer nonpositive, including min_int. -/
theorem digit_step (x : ℤ) (hx : x ≤ 0) :
    let q := x.tdiv 10
    let digit := q*10-x
    0 ≤ digit ∧ digit < 10 ∧ -x = (-q)*10+digit := by
  have sign : Int.sign 10 = 1 := by decide
  rw [Int.tdiv_eq_ediv, sign]; simp only [Int.dvd_iff_emod_eq_zero]; split_ifs <;> norm_num <;> omega

/-- Fast short-result cases and the general reverse restore diagnostic order. -/
def restore {α : Type} : List α → List α
  | [] => []
  | [a] => [a]
  | [b,a] => [a,b]
  | [c,b,a] => [a,b,c]
  | [d,c,b,a] => [a,b,c,d]
  | rest => rest.reverse

theorem diagnostic_order {α : Type} (fields : List α) :
    restore (fields.foldl (fun acc e => e::acc) []) = fields := by
  have r (xs acc : List α) : xs.foldl (fun a e => e::a) acc = xs.reverse ++ acc := by
    induction xs generalizing acc with
    | nil => simp
    | cons h t ih => simp [ih]
  rw [r]; simp only [List.append_nil]
  have rev (xs : List α) : restore xs = xs.reverse := by
    unfold restore; split <;> simp_all
  simp [rev]

end Celestine.TimeDiagnostics
