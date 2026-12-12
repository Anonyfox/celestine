import Celestine.TimeArithmetic

namespace Celestine.Zoneinfo

/-- A signed four-byte fold, including the negative prefix. -/
theorem signed_word (a b c d : Fin 256) :
    (((if 128 ≤ (a:ℤ) then (a:ℤ)-256 else a)*256+b)*256+c)*256+d =
    ((a:ℤ)*2^24+(b:ℤ)*2^16+(c:ℤ)*2^8+d) -
      (if 128 ≤ (a:ℤ) then 2^32 else 0) := by split_ifs <;> ring

/-- Use a whole high word as the subtraction origin. Inside the low-word
    range the integer difference is exactly representable. Outside it,
    monotone rounding and the exactly representable endpoints suffice. -/
theorem transition_le (hi lo : ℤ) (low : 0 ≤ lo) (high : lo < 2^32)
    (t : ℝ) (round : ℝ → ℝ) (mono : Monotone round)
    (exact : ∀ i : ℤ, -1 ≤ i → i ≤ 2^32 → round i = i) :
    (lo:ℝ) ≤ round ((⌊t⌋:ℝ)-(hi:ℝ)*2^32) ↔ ((hi*2^32+lo:ℤ):ℝ) ≤ t := by
  let d := ⌊t⌋-hi*2^32
  have castD : (d:ℝ) = (⌊t⌋:ℝ)-(hi:ℝ)*2^32 := by norm_num [d]
  have own : ((hi*2^32+lo:ℤ):ℝ) ≤ t ↔ hi*2^32+lo ≤ ⌊t⌋ := Int.le_floor.symm
  rw [←castD, own]
  by_cases a : d < -1
  · have u := mono (show (d:ℝ) ≤ ((-1:ℤ):ℝ) by exact_mod_cast a.le)
    rw [exact (-1) (by decide) (by decide)] at u
    have l : (0:ℝ) ≤ lo := by exact_mod_cast low
    constructor
    · intro h; norm_num at u; linarith
    · intro h; dsimp [d] at a; omega
  by_cases b : d > 2^32
  · have u := mono (show ((2^32:ℤ):ℝ) ≤ d by exact_mod_cast b.le)
    rw [exact _ (by decide) le_rfl] at u
    constructor
    · intro _; dsimp [d] at b; omega
    · intro _; exact (show (lo:ℝ) ≤ ((2^32:ℤ):ℝ) by exact_mod_cast high.le).trans u
  rw [exact d (by omega) (by omega)]
  exact_mod_cast (show lo ≤ d ↔ hi*2^32+lo ≤ ⌊t⌋ by dsimp [d]; omega)

/-- The two-word representation of a signed 64-bit integer preserves all
    bits. The low signed word is converted to unsigned before lookup. -/
theorem signed_words (h l : ℤ) (hl : -(2^31) ≤ l ∧ l < 2^31) :
    let low := if l < 0 then l+2^32 else l
    (h*2^32+low)/2^32 = h ∧ (h*2^32+low)%2^32 = low ∧ 0 ≤ low ∧ low < 2^32 := by
  dsimp; split <;> omega

/-- Once a power-of-two increment first changes the rounded result, it
    reaches the immediate successor. The previous half-step rounded back
    to x. Comparing its distance to x and the successor bounds the step. -/
theorem first_increment (x gap step result : ℝ) (positive : 0 < gap)
    (previous : |(x+step/2)-x| ≤ |(x+step/2)-(x+gap)|)
    (stepPos : 0 < step) (grid : x+gap ≤ result)
    (nearest : |x+step-result| ≤ |x+step-(x+gap)|) : result = x+gap := by
  rw [show (x+step/2)-x = step/2 by ring, abs_of_nonneg (by linarith)] at previous
  rw [show x+step/2-(x+gap) = step/2-gap by ring] at previous
  have bound : step ≤ gap := by
    by_cases h : 0 ≤ step/2-gap
    · rw [abs_of_nonneg h] at previous; linarith
    · rw [abs_of_neg (lt_of_not_ge h)] at previous; linarith
  rw [show x+step-(x+gap) = step-gap by ring, abs_of_nonpos (show step-gap ≤ 0 by linarith)] at nearest
  exact le_antisymm (by linarith [(abs_le.mp nearest).1]) grid

/-- The OCaml loop doubles its increment until rounding changes. Fuel
    bounds the proof recursion; 11 doublings span the maximum 2048-second
    upward spacing of a binary64 key in the signed 64-bit timestamp range. -/
noncomputable def successor (round : ℝ → ℝ) (x step : ℝ) : ℕ → ℝ
  | 0 => x+step
  | fuel+1 => let next := round (x+step)
              if next=x then successor round x (2*step) fuel else next

theorem successor_eq (round : ℝ → ℝ) (x gap step : ℝ) (fuel : ℕ)
    (pos : 0 < step) (initial : step ≤ gap) (reach : gap ≤ step*2^fuel)
    (mono : Monotone round) (base : round x=x) (top : round (x+gap)=x+gap)
    (adjacent : ∀ a, x < round a → x+gap ≤ round a)
    (nearest : ∀ a, |round a-a| ≤ |x+gap-a|) :
    successor round x step fuel = x+gap := by
  induction fuel generalizing step with
  | zero => simp [successor] at reach ⊢; linarith
  | succ fuel ih =>
    rw [successor]
    split <;> rename_i h
    · have near := nearest (x+step)
      rw [h, show x-(x+step) = -step by ring, abs_neg, abs_of_pos pos,
        show x+gap-(x+step)=gap-step by ring, abs_of_nonneg (by linarith)] at near
      apply ih (2*step) (by linarith) (by linarith)
      rw [pow_succ] at reach; linarith
    · have l := mono (show x ≤ x+step by linarith)
      have r := mono (show x+step ≤ x+gap by linarith)
      rw [base] at l; rw [top] at r
      exact le_antisymm r (adjacent _ (lt_of_le_of_ne l (Ne.symm h)))

/-- Rounding an integer separator upward preserves the complete set of
    binary64 queries that own its following interval. -/
theorem threshold (round : ℝ → ℝ) (v q t : ℝ) (mono : Monotone round)
    (query : round t=t) (up : round v < v → v ≤ q)
    (adjacent : round v < t → round v < v → q ≤ t) :
    (if round v < v then q else round v) ≤ t ↔ v ≤ t := by
  split <;> rename_i h
  · exact ⟨le_trans (up h), fun l => adjacent (h.trans_le l) h⟩
  · exact ⟨le_trans (le_of_not_gt h), fun l => by simpa [query] using mono l⟩

theorem lookup (key time : ℕ → ℝ) (n cut : ℕ) (t : ℝ) (hc : cut ≤ n)
    (stored : ∀ i < n, key i ≤ t ↔ time i ≤ t)
    (ordered : ∀ i < n, time i ≤ t ↔ i < cut) :
    TimeArithmetic.upper (fun i => decide (key i ≤ t)) 0 n = cut := by
  apply TimeArithmetic.upper_eq _ _ _ _ (by omega) hc
  intro i _ hi
  simp only [decide_eq_true_eq]
  exact (stored i hi).trans (ordered i hi)

/-- All weekday rules repeat exactly after 400 years. Numeric ordinal
    rules keep February 29; J1..J365 omit it. -/
theorem ordinal_days (leap : Bool) (j : ℤ) (hj : 1 ≤ j ∧ j ≤ 365) :
    let day := j - 1 + (if 60 ≤ j ∧ leap then 1 else 0)
    0 ≤ day ∧ day < (if leap then 366 else 365) ∧
      (leap = true → day ≠ 59) ∧
      (if leap ∧ 59 < day then day else day+1) = j := by
  cases leap <;> dsimp <;> split_ifs <;> simp_all <;> omega

theorem era_seconds (y : ℤ) :
    (Calendar.years true (y+400)-Calendar.years true y)*86400 = 12622780800 ∧
    (Calendar.years true (y+400))%7 = (Calendar.years true y)%7 := by
  rw [Calendar.cycle_gregorian]; omega

/-- Resolve an annual transition by chronological order, also when the
    start and finish rules exchange their order between two Gregorian years. -/
noncomputable def lastYear (cut : ℤ → ℝ) (y : ℤ) (t : ℝ) : ℤ :=
  if cut y ≤ t then (if cut (y+1) ≤ t then y+1 else y)
  else if cut (y-1) ≤ t then y-1 else y-2

theorem latest_rule (cut : ℤ → ℝ) (ordered : StrictMono cut) (y : ℤ) (t : ℝ)
    (low : cut (y-2) ≤ t) (high : t < cut (y+2)) :
    cut (lastYear cut y t) ≤ t ∧ ∀ k, cut k ≤ t → k ≤ lastYear cut y t := by
  unfold lastYear
  split_ifs <;> constructor <;> try assumption
  all_goals intro k hk; by_contra! h
  all_goals first
    | exact (not_lt_of_ge hk) (high.trans_le (ordered.monotone (by omega)))
    | exact (not_lt_of_ge hk) (lt_of_not_ge (by assumption) |>.trans_le (ordered.monotone (by omega)))

/-- The first/last candidates in latest_rule bracket every real query
    in its standard-time year. A rule day can spill into the following year
    (day 365 in a common year). Signed clocks and offset differences move it
    by less than ten days. -/
theorem rule_bracket (jan cut : ℤ → ℝ) (y : ℤ) (t : ℝ)
    (now : jan y ≤ t ∧ t < jan (y+1))
    (length : ∀ k, jan k + 365*86400 ≤ jan (k+1))
    (rule : ∀ k, jan k-10*86400 ≤ cut k ∧ cut k ≤ jan (k+1)+11*86400) :
    cut (y-2) ≤ t ∧ t < cut (y+2) := by
  have a := (rule (y-2)).2
  have b := (rule (y+2)).1
  have c := length (y-1)
  have d := length (y+1)
  rw [show y-2+1=y-1 by ring] at a
  rw [show y-1+1=y by ring] at c
  rw [show y+1+1=y+2 by ring] at d
  constructor <;> linarith

/-- If the two transitions are inside their labelled year and have the same
    order every year, a pair of comparisons suffices in both hemispheres. -/
theorem contained_season (a b jan : ℤ → ℝ) (y : ℤ) (t : ℝ)
    (now : jan y ≤ t ∧ t < jan (y+1))
    (bounds : ∀ k, jan k ≤ a k ∧ a k < jan (k+1) ∧ jan k ≤ b k ∧ b k < jan (k+1))
    (order : (∀ k, a k < b k) ∨ (∀ k, b k < a k)) :
    (a (lastYear a y t) ≥ b (lastYear b y t)) ↔
      (if a y < b y then a y ≤ t ∧ t < b y else a y ≤ t ∨ t < b y) := by
  have hc := bounds y
  have hp := bounds (y-1)
  have hn := bounds (y+1)
  rw [show y-1+1=y by ring] at hp
  have ap : a (y-1) ≤ t := hp.2.1.le.trans now.1
  have bp : b (y-1) ≤ t := hp.2.2.2.le.trans now.1
  have an := not_le.mpr (now.2.trans_le hn.1)
  have bn := not_le.mpr (now.2.trans_le hn.2.2.1)
  simp only [lastYear, ap, bp, an, bn, if_true, if_false]
  rcases order with h|h <;> have h₀ := h y <;> have h₁ := h (y-1) <;>
    clear h bounds now hn an bn ap bp <;>
    by_cases ha : a y ≤ t <;> by_cases hb : b y ≤ t <;>
    simp [ha, hb, h₀, lt_asymm h₀, -not_le] <;> grind

/-- A parser can reject an excessive prefix immediately: decimal digits
    cannot reduce it later. The accepted multiply/add always fits int32. -/
theorem decimal_step (acc digit : ℕ) (bounded : acc ≤ 365) (ascii : digit < 10) :
    10*acc+digit < 2^31 ∧ (365 < 10*acc+digit →
      ∀ tail scale : ℕ, 1 ≤ scale → 365 < (10*acc+digit)*scale+tail) := by
  constructor
  · omega
  · intro h tail scale hs
    have := Nat.mul_le_mul_left (10*acc+digit) hs
    omega

/-- Parser checks for a byte block expressed without potentially overflowing
    addition are exactly its mathematical length condition. -/
theorem header_guard (names available times width : ℕ) :
    (names ≤ available ∧ times ≤ (available-names)/(width+1)) ↔
      names + times*(width+1) ≤ available := by
  rw [Nat.le_div_iff_mul_le (by omega : 0 < width+1)]
  omega

/-- Signed POSIX rule clocks, standard and daylight offsets can move a
    civil rule by less than ten days, even with implicit daylight saving. -/
theorem clock_displacement (clock winter offset : ℤ)
    (hc : |clock| ≤ 167*3600+3599) (hw : |winter| ≤ 24*3600+3599)
    (ho : |offset| ≤ 25*3600+3599) :
    |clock+winter-offset| < 10*86400 := by
  rw [abs_le] at hc hw ho
  rw [abs_lt]; omega

/-- If two interior months have a complete intervening month (at least
    28 days), two shifts of less than ten days preserve strict order. -/
theorem separated_days (a b x y : ℤ) (gap : a+28*86400 ≤ b)
    (ha : |x-a| < 10*86400) (hb : |y-b| < 10*86400) : x < y := by
  rw [abs_lt] at ha hb
  omega

/-- Byte ranges of the transition, index, type and designation sections.
    The proof concerns mathematical indices, before machine integer lowering. -/
theorem block_addresses (p n k names std utc w stop : ℕ)
    (h : p + w*n + n + 6*k + names + std + utc ≤ stop) :
    (∀ i < n, p+w*i+w ≤ p+w*n) ∧ (∀ i < n, p+w*n+i < p+w*n+n) ∧
    (∀ i < k, p+w*n+n+6*i+5 < p+w*n+n+6*k) ∧
    (∀ i < names, p+w*n+n+6*k+i < stop) := by
  refine ⟨?_, by omega, by omega, by omega⟩
  intro i hi
  have := Nat.mul_le_mul_left w (show i+1 ≤ n by omega)
  rw [Nat.mul_add, Nat.mul_one] at this
  omega

end Celestine.Zoneinfo
