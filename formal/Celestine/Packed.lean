import Celestine.Roundoff
import Celestine.Certificate

/-! Exact integer layer shared by the coefficient readers. The arithmetic
    hypotheses here concern the *intermediate* integers, not merely the
    final scaled coefficient. -/
namespace Celestine.Packed
open HarmonicReduction Binary64 Analytic

def unzig (u : Nat) : Int :=
  if u % 2 = 0 then (u/2 : Nat) else -(((u+1)/2 : Nat) : Int)

def zig (z : Int) : Nat := if z < 0 then (-2*z-1).toNat else (2*z).toNat

theorem signed (z : Int) : unzig (zig z) = z := by
  unfold unzig zig
  split_ifs <;> omega

theorem unsigned (u : Nat) : zig (unzig u) = u := by
  unfold zig unzig
  split_ifs <;> omega

theorem digit (u : Nat) (h : u < 91) :
    let c := u+35+if u < 57 then 0 else 1
    35 ≤ c ∧ c ≤ 126 ∧ c ≠ 92 ∧ (c - if c < 92 then 35 else 36) = u := by
  dsimp; split_ifs <;> omega

theorem pair (w : Nat) (h : w < 8192) :
    w%91 < 91 ∧ w/91 < 91 ∧ w%91+91*(w/91) = w := by omega

theorem refill (available word next k : Nat) (small : word < 2^available)
    (size : next < 8192) (need : available < k) (cap : k ≤ 19) :
    word+next*2^available < 2^31 ∧
    (word+next*2^available)%2^available = word ∧
    (word+next*2^available)/2^available = next := by
  have hh : 2^available ≤ (2:Nat)^18 := Nat.pow_le_pow_right (by decide) (by omega)
  have := Nat.mul_le_mul_right (2^available) (show next ≤ 8191 by omega)
  refine ⟨by omega,?_,?_⟩
  · rw [Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt small]
  · rw [Nat.add_mul_div_right _ _ (by positivity),Nat.div_eq_of_lt small,zero_add]

theorem take (w n : Nat) :
    w%2^n < 2^n ∧ w%2^n+2^n*(w/2^n) = w :=
  ⟨Nat.mod_lt _ (by positivity),Nat.mod_add_div ..⟩

theorem rice (u k : Nat) :
    u/2^k * 2^k + u%2^k = u ∧ u%2^k < 2^k := by
  rw [mul_comm,add_comm]
  exact ⟨Nat.mod_add_div .., Nat.mod_lt _ (by positivity)⟩

theorem exact_int (z : Int) (small : |z| < 2^53) :
    Word (z:ℝ) ∧ ∀ y : ℝ, (∀ v, Word v → |y-z| ≤ |v-z|) → y = z := by
  have hw : Word (z:ℝ) := ⟨z,0,small,by decide,by decide,by simp⟩
  exact ⟨hw,fun y h => by simpa [abs_nonpos_iff,sub_eq_zero] using h z hw⟩

/-- Each continuation of the wide printable codec is an exact binary64
    multiply and add. The signed conversion needs one more bit on odd u. -/
theorem accumulation (acc base d place : Nat)
    (bound : acc+d*place < 2^53) (next : base*place < 2^53) :
    Word ((d:ℝ)*place) ∧ Word ((acc:ℝ)+d*place) ∧ Word ((base:ℝ)*place) := by
  have w (x : Nat) (h : x < 2^53) : Word (x:ℝ) := by
    have := (exact_int x (by rw [abs_of_nonneg (by positivity)]; exact_mod_cast h)).1
    simpa using this
  exact ⟨by exact_mod_cast w (d*place) (by omega),by exact_mod_cast w _ bound,
    by exact_mod_cast w _ next⟩

/-- The nonterminal digit belongs to [0,base), a terminal to [base,90).
    A single backslash is absent from both alphabets. -/
def token (c : Char) := c.toNat-(if c.toNat < 92 then 35 else 36)
def legal (c : Char) := decide (35 ≤ c.toNat ∧ c.toNat ≤ 126 ∧ c.toNat ≠ 92)

def wide (base : Nat) (s : String) : Option (Array Int) := do
  guard (base % 2 == 0 && 2 ≤ base && base ≤ 48)
  let mut out := #[]
  let mut acc := 0
  let mut place := 1
  for c in s.toList do
    guard (legal c)
    let d := token c
    if d < base then
      acc := acc+(d+(90-base))*place
      place := base*place
      guard (acc < 2^53 && place < 2^53)
    else
      guard (d < 90)
      let u := acc+(d-base)*place
      guard (u+u%2 < 2^53)
      out := out.push (unzig u)
      acc := 0
      place := 1
  guard (place == 1)
  return out

structure Reader where
  bytes : Array Char
  offset : Nat := 0
  word : Nat := 0
  available : Nat := 0

def Reader.bits (r : Reader) (k : Nat) : Option (Nat × Reader) := do
  guard (k ≤ 19)
  let mut a := r.available
  let mut w := r.word
  let mut i := r.offset
  -- Two refills suffice even for a 19-bit head and an empty buffer.
  for _ in [:2] do
    if a < k then
      let x ← r.bytes[i]?
      let y ← r.bytes[i+1]?
      guard (legal x && legal y)
      let p := token x+91*token y
      guard (p < 8192)
      w := w+p*2^a
      a := a+13
      i := i+2
  guard (k ≤ a && w < 2^31)
  return (w%2^k,⟨r.bytes,i,w/2^k,a-k⟩)

def Reader.read (r : Reader) (k : Nat) : Option (Int × Reader) := do
  let (h,s) ← r.bits (k+1)
  if h ≥ 2^k then return (unzig (h%2^k),s)
  let mut rest := s
  for q in [1:13*r.bytes.size+2] do
    let (b,t) ← rest.bits 1
    if b == 1 then
      let u := q*2^k+h
      guard (u < 2^30)
      return (unzig u,t)
    rest := t
  none

structure Patch where
  width : Nat
  axes : Array (List Int)
  deriving BEq, Repr, DecidableEq

structure Model where
  offsets : Array Nat
  counts : Array Nat
  n : Nat
  rice : String
  bytes : String

/-- Decode the exact packed byte stream, checking directory counts,
    byte alignment, padding and every integer predictor. -/
def decode (m : Model) : Option (Array Patch) := do
  let ks := m.rice.toList.toArray
  let bytes := m.bytes.toList.toArray
  guard (m.counts.size == 3 && ks.size == m.counts.sum+4 && m.n > 0)
  guard (m.offsets.size == 2*((m.n+7)/8))
  let mut result := #[]
  let mut r : Reader := {bytes}
  let mut day := 0
  let mut previous : Array Int := #[0,0,0]
  for row in [:m.n] do
    let first := row%8 == 0
    if first then
      guard (m.offsets[2*(row/8)]? == some day)
      guard (m.offsets[2*(row/8)+1]? == some r.offset && r.word == 0)
      r := {bytes,offset := r.offset}
    let (w,s) ← r.read ((← ks[0]?).toNat-65)
    guard (w > 0)
    day := day+w.toNat
    r := s
    let mut col := 1
    let mut axes := #[]
    for axis in [:3] do
      let pos := if first then ks.size-3+axis else col
      let (x,s) ← r.read ((← ks[pos]?).toNat-65)
      r := s
      let mut sum := 0
      let mut alt := 0
      let mut tail := #[]
      for j in [1:(← m.counts[axis]?)] do
        let (c,s) ← r.read ((← ks[col+j]?).toNat-65)
        r := s
        sum := sum+c
        alt := alt+(if j%2 == 0 then c else -c)
        guard (sum.natAbs < 2^53 && alt.natAbs < 2^53)
        tail := tail.push c
      let a := (← previous[axis]?)+x
      let constant := if first then x else a-alt
      guard (a.natAbs < 2^53 && constant.natAbs < 2^53 && (constant+sum).natAbs < 2^53)
      previous := previous.set! axis (constant+sum)
      col := col+(← m.counts[axis]?)
      axes := axes.push (constant::tail.toList)
    result := result.push ⟨w.toNat,axes⟩
  guard (r.offset == bytes.size && r.word == 0)
  return result

def matchAxis (a b : Patch) (i : Nat) : Bool :=
  let p := endpoint 1 (a.axes[i]?.getD [])
  let q := endpoint (-1) (b.axes[i]?.getD [])
  decide (p.value = q.value ∧ p.slope*b.width = q.slope*a.width)

theorem joined {a b : Patch} {i : Nat} (ok : matchAxis a b i)
    (p : 0 < a.width) (q : 0 < b.width) (day g : ℝ) (hg : 0 < g) :
    HasDerivAt (stitch day (chart day (g*a.width) 1 (a.axes[i]?.getD []))
      (chart day (g*b.width) (-1) (b.axes[i]?.getD [])))
      ((endpoint 1 (a.axes[i]?.getD [])).slope*(2/(g*a.width))) day := by
  simp only [matchAxis,decide_eq_true_eq] at ok
  have h := certified_join day g (a.axes[i]?.getD []) (b.axes[i]?.getD [])
    a.width b.width hg (by omega) (by omega) ok.1 ok.2
  simpa using h

end Celestine.Packed

namespace Celestine.Packed
open Binary64 HarmonicReduction

/-- Value of a source magnitude and the candidate normal/subnormal word.
    The bits exclude the sign. Negative literals use Binary64.negative. -/
structure Literal where
  num : Nat
  den : Nat
  bits : Nat

def expo (l : Literal) := l.bits / 2^52
def mant (l : Literal) := l.bits % 2^52 + if expo l = 0 then 0 else 2^52
def place (l : Literal) := (max 1 (expo l) : Nat) - (1075 : Int)
def valid (l : Literal) := accepts l.num l.den (mant l) (place l)

theorem literal_correct (l : Literal) (ok : valid l) :
    let y := (mant l:ℝ)*(2:ℝ)^place l
    Word y ∧ ∀ v, Word v → |y-l.num/l.den| ≤ |v-(l.num:ℝ)/l.den| := by
  unfold valid at ok
  simpa using accepts_sound ok

def allJoins : List Patch → Bool
  | [] => true
  | [x] => decide (x.width > 0 ∧ x.axes.size = 3)
  | a::b::cs => decide (a.width > 0 ∧ a.axes.size = 3) &&
    [0,1,2].all (matchAxis a b) && allJoins (b::cs)

theorem allJoins_sound (ps : List Patch) (ok : allJoins ps)
    (xs ys : List Patch) (a b : Patch) (row : ps = xs ++ a::b::ys) :
    0 < a.width ∧ 0 < b.width ∧ ∀ i < 3, matchAxis a b i = true := by
  subst ps
  induction xs with
  | nil =>
    simp only [List.nil_append,allJoins,Bool.and_eq_true,decide_eq_true_eq,
      List.all_cons,List.all_nil,and_true] at ok
    have pos : 0 < b.width := by
      have h := ok.2
      cases ys <;> simp only [allJoins,decide_eq_true_eq,Bool.and_eq_true] at h <;> tauto
    refine ⟨ok.1.1.1,pos,?_⟩
    intro i hi
    interval_cases i <;> tauto
  | cons c xs ih =>
    apply ih
    cases xs <;>
      simp only [List.cons_append,List.nil_append,allJoins,Bool.and_eq_true] at ok ⊢ <;>
      exact ok.2

def numbers (ns : Array Int) := String.intercalate " " (ns.toList.map toString)
def showPatches (xs : Array Patch) := String.intercalate ";" (xs.toList.map fun p =>
  toString p.width ++ ":" ++ String.intercalate "," (p.axes.toList.map fun row => numbers row.toArray))

def verify (m : Model) (expected : String) (continuous : Bool) : Bool :=
  match decode m with
  | none => false
  | some xs => showPatches xs == expected && (continuous == allJoins xs.toList)

theorem verified (m : Model) (expected : String) (h : verify m expected true) :
    ∃ ps, decode m = some ps ∧ showPatches ps = expected ∧
    ∀ xs ys a b, ps.toList = xs ++ a::b::ys →
      0 < a.width ∧ 0 < b.width ∧ ∀ i < 3, matchAxis a b i = true := by
  unfold verify at h
  split at h
  · contradiction
  · rename_i ps hps
    simp at h
    exact ⟨ps,hps,h.1,allJoins_sound _ h.2⟩

end Celestine.Packed

namespace Celestine.Packed

def parseLiterals (input : String) : Option (List Literal) :=
  (input.splitOn ";").mapM fun row => do
    let [a,b,c] := row.splitOn " " | none
    return ⟨← a.toNat?,← b.toNat?,← c.toNat?⟩

def literalsOK (input : String) (n : Nat) : Bool :=
  match parseLiterals input with
  | none => false
  | some rows => rows.length == n && rows.all valid

theorem literals_sound {input : String} {n : Nat} (h : literalsOK input n) :
    ∃ xs, parseLiterals input = some xs ∧ xs.length = n ∧
      ∀ l ∈ xs, valid l = true := by
  unfold literalsOK at h
  split at h
  · contradiction
  · rename_i xs eq
    simp at h
    exact ⟨xs,eq,h⟩

end Celestine.Packed
