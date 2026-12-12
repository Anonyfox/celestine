import Celestine.Packed

/-! Executable finite binary64 arithmetic. The approximation algorithm
    proposes a word. The midpoint verifier independently certifies that
    word using integers. Invalid results are rejected, never saturated. -/
namespace Celestine.Machine
open Binary64 HarmonicReduction

structure Candidate where
  m : ℤ
  e : ℤ

def Candidate.value (w : Candidate) : ℚ := w.m * (2:ℚ)^w.e

def propose (n d : ℕ) : Candidate := Id.run do
  if n == 0 then return ⟨0,-1074⟩
  let top := (n.log2:Int)-d.log2
  let smaller := n*2^(-top).toNat < d*2^top.toNat
  let e := max (-1074) (top - if smaller then 53 else 52)
  let a := n*2^(-e).toNat
  let b := d*2^e.toNat
  let m := a/b
  let twice := 2*(a%b)
  let v := if twice > b ∨ (twice = b ∧ m%2 = 1) then m+1 else m
  if v == 2^53 then return ⟨2^52,e+1⟩
  return ⟨v,e⟩

def magnitude (q : ℚ) : Option ℚ :=
  let w := propose q.num.natAbs q.den
  if accepts q.num q.den w.m w.e then some w.value else none

def round64 (q : ℚ) : Option ℚ :=
  if q < 0 then (magnitude (-q)).map Neg.neg else magnitude q

def Correct (x y : ℝ) :=
  Word y ∧ ∀ v, Word v → |y-x| ≤ |v-x|

theorem magnitude_sound {x y : ℚ} (h : magnitude x = some y) :
    Correct x y := by
  unfold magnitude at h
  dsimp only at h
  split at h
  · rename_i ok
    cases h
    obtain ⟨hw,hn⟩ := accepts_sound ok
    have eq : (x.num:ℝ)/(x.den:ℝ) = x := by exact_mod_cast Rat.num_div_den x
    unfold Correct Candidate.value
    push_cast
    push_cast at hn
    rw [eq] at hn
    exact ⟨hw,hn⟩
  · contradiction

theorem sound {x y : ℚ} (h : round64 x = some y) : Correct x y := by
  unfold round64 at h
  split at h
  · obtain ⟨a,ha,eq⟩ := Option.map_eq_some_iff.mp h
    subst y
    obtain ⟨hw,hn⟩ := magnitude_sound ha
    rw [Rat.cast_neg] at hn ⊢
    have := negative hn
    rw [neg_neg] at this
    exact ⟨negate_word hw,this⟩
  · exact magnitude_sound h

theorem error_bound {x y : ℚ} (h : round64 x = some y) (finite : |(x:ℝ)| ≤ last) :
    |(y:ℝ)-x| ≤ max (|(x:ℝ)|/2^53) ((2:ℝ)^(-1075:ℤ)) :=
  Binary64.error finite (sound h).2

inductive Op where
  | add | sub | mul | div | fma
  deriving DecidableEq

def exact : Op → ℚ → ℚ → ℚ → ℚ
  | .add,a,b,_ => a+b
  | .sub,a,b,_ => a-b
  | .mul,a,b,_ => a*b
  | .div,a,b,_ => a/b
  | .fma,a,b,c => a*b+c

def execute (o : Op) (a b : ℚ) (c := (0:ℚ)) : Option ℚ :=
  if o = .div ∧ b = 0 then none else round64 (exact o a b c)

theorem execute_sound {o : Op} {a b c y : ℚ} (h : execute o a b c = some y) :
    (o = .div → b ≠ 0) ∧ Correct (exact o a b c) y := by
  unfold execute at h
  split at h
  · contradiction
  · rename_i hh
    exact ⟨fun h₀ h₁ => hh ⟨h₀,h₁⟩,sound h⟩

/-- All finished operations in a successful trace satisfy the word and
    nearest-value conditions. The trace may include fused operations. -/
structure Instruction where
  op : Op
  a : Nat
  b : Nat
  c : Nat

def step (r : Array ℚ) (i : Instruction) : Option (Array ℚ) := do
  let y ← execute i.op (← r[i.a]?) (← r[i.b]?) (← r[i.c]?)
  return r.push y

inductive Trace : Array ℚ → List Instruction → Array ℚ → Prop where
  | done (r : Array ℚ) : Trace r [] r
  | next {r out : Array ℚ} {i : Instruction} {tail : List Instruction} {a b c y : ℚ}
    (ha : r[i.a]? = some a) (hb : r[i.b]? = some b) (hc : r[i.c]? = some c)
    (divisor : i.op = .div → b ≠ 0) (rounding : Correct (exact i.op a b c) y)
    (rest : Trace (r.push y) tail out) : Trace r (i::tail) out

theorem trace_sound {code : List Instruction} {r out : Array ℚ}
    (h : code.foldlM step r = some out) : Trace r code out := by
  induction code generalizing r with
  | nil =>
    simp at h
    subst out
    exact .done r
  | cons i tail ih =>
    simp only [List.foldlM_cons,step,Option.bind_eq_bind,Option.pure_def,
      Option.bind_assoc,Option.bind_some,Option.bind_eq_some_iff] at h
    obtain ⟨a,ha,b,hb,c,hc,y,hy,rest⟩ := h
    exact .next ha hb hc (execute_sound hy).1 (execute_sound hy).2 (ih rest)

end Celestine.Machine
