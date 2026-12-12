import Celestine.Spectra
import Celestine.GridCertificate

/-! ELP angular keys and linear perturbations. The only trig calls at
    decode time are sines and cosines of small relative phases, in radians.
    A captured word must pass a rational Taylor test at its rounded input. -/
namespace Celestine.Spectra
open Machine HarmonicPolynomial GridCertificate

def cosine (x : ℚ) : ℚ :=
  ∑ j ∈ Finset.range 12, (-1:ℚ)^j*x^(2*j)/(Nat.factorial (2*j):ℚ)

theorem cosine_real (x : ℚ) : (cosine x:ℝ) = cosTaylor (x*x) := by
  unfold cosine
  push_cast
  norm_num [Finset.sum_range_succ,Nat.factorial,cosTaylor]
  ring

def close (x s c : ℚ) : Bool :=
  decide (|x| ≤ 1/250 ∧ |s-sine x| ≤ 1/10^18 ∧ |c-cosine x| ≤ 56/10^18)

theorem close_sound {x s c : ℚ} (h : close x s c) :
    |(s:ℝ)-Real.sin x| ≤ 2/10^18 ∧ |(c:ℝ)-Real.cos x| ≤ 57/10^18 := by
  simp only [close,decide_eq_true_eq] at h
  have hx : |(x:ℝ)| ≤ 1/250 := by
    have v := (Rat.cast_le (K := ℝ)).mpr h.1
    push_cast at v
    exact v
  have hs : |(s:ℝ)-sine x| ≤ 1/10^18 := by
    have v := (Rat.cast_le (K := ℝ)).mpr h.2.1
    push_cast at v
    exact v
  have hc : |(c:ℝ)-cosine x| ≤ 56/10^18 := by
    have v := (Rat.cast_le (K := ℝ)).mpr h.2.2
    push_cast at v
    exact v
  rw [sine_real] at hs
  rw [cosine_real] at hc
  obtain ⟨a,b⟩ := taylor (x:ℝ) (by linarith)
  rw [abs_le] at a b hs hc
  constructor <;> rw [abs_le] <;> constructor <;> linarith

def offset (unit : ℚ) (trig : Values) (k : ℤ) : Read (ℚ × ℚ) := do
  guard (-34 ≤ k && k ≤ 28)
  let x ← op .mul k unit
  let i := 2*(k+34).toNat
  let s ← fetch trig i
  let c ← fetch trig (i+1)
  guard (close x s c)
  return (s,c)

def keys (k : Nat) : Nat × ℤ × ℤ × ℤ :=
  let dml := k/10
  let dm := dml/11
  (dm/8,((dm%8:ℕ):ℤ)-4,((dml%11:ℕ):ℤ)-5,((k%10:ℕ):ℤ)-4)

theorem keys_inverse (k : Nat) :
    let (a,b,c,d) := keys k
    (((a:ℤ)*8+b+4)*11+c+5)*10+d+4 = k ∧
    -4 ≤ b ∧ b < 4 ∧ -5 ≤ c ∧ c ≤ 5 ∧ -4 ≤ d ∧ d ≤ 5 := by
  dsimp [keys]
  omega

def lunar (trig : Values) : Read Values := do
  let unit ← op .div (← literal (3141592653589793/10^15)) 32768
  let mut out : Values := #[]
  let mut frequency : ℤ := 0
  let mut previous : ℤ := 0
  for group in [:5] do
    let n ← count
    out := out.push n
    for _ in [:n] do
      if group == 1 || group == 4 then
        previous := previous+(← next)
        guard (0 ≤ previous && previous < 2^30)
        let (i,j,k,l) := keys previous.toNat
        let a ← next
        let b ← if group == 4 then next else pure 0
        out := out ++ (#[i,j,k,l,a,b] : Values)
      else
        let a ← checked ((← next)+26)
        let p ← next
        frequency ← checked (frequency+(← next))
        let phase ← op .div p 64
        let w ← op .mul frequency unit
        let b ← if group == 0 then next else pure 0
        let k ← if b == 0 then pure 0 else next
        let (s,c) ← offset unit trig k
        let rc ← op .mul (-b:ℤ) s
        let rs ← op .mul b c
        out := out ++ (#[a,phase,w,rc,rs] : Values)
  return out

end Celestine.Spectra

namespace Celestine.Spectra

/-- Decimal tables are signed. Round each exact source rational once
    and compare the resulting list in source order. -/
def decimalWords (s : String) : Option Values := do
  let rows ← GridCertificate.parse s
  return (← rows.mapM Machine.round64).toArray

end Celestine.Spectra
