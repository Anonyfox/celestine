import Celestine.HarmonicPhase
import Celestine.DeltaTFloat

namespace Celestine.HarmonicPolynomial
open DeltaT.FloatAudit

set_option maxHeartbeats 4000000
set_option maxRecDepth 8192

-- The two independent chains and the final z⁴ multiply match Harmonics.
private def chain (z : E) : List ℚ → E
  | [] => .lit 0
  | [a] => .lit a
  | a::b::cs => .plus (.lit a) (.times z (chain z (b::cs)))

private def evaluator (a : List ℚ) (sine : Bool) : E :=
  let r := E.diff 0
  let z := E.times r r
  let z2 := E.times z z
  let p := E.plus (chain z (a.take 4))
    (.times (.times z2 z2) (chain z (a.drop 4)))
  if sine then .times r p else p

-- Degree-23 exponential Taylor series, evaluated at i*r and projected
-- onto the real and imaginary axes. Both projections share one tail bound.
def cosWords : List ℚ := [1,
  (-1/2),
  (1501199875790165/36028797018963968),
  (-6405119470036139/4611686018427387904),
  (7320136536397193/295147905179352825856),
  (-5205430303545745/18889465931478580854784),
  (2523835936454769/1208925819614629174706176),
  (-443579149162515/38685626227668133590597632),
  (7362571730402567/158456325028528675187087900672)]
noncomputable def cosTaylor (z : ℝ) : ℝ :=
  1
    + (-1/2)*z^1 + (1/24)*z^2
    + (-1/720)*z^3 + (1/40320)*z^4
    + (-1/3628800)*z^5 + (1/479001600)*z^6
    + (-1/87178291200)*z^7 + (1/20922789888000)*z^8
    + (-1/6402373705728000)*z^9 + (1/2432902008176640000)*z^10
    + (-1/1124000727777607680000)*z^11
def sinWords : List ℚ := [1,
  (-6004799503160661/36028797018963968),
  (1200959900632111/144115188075855872),
  (-7320136537163773/36893488147419103232),
  (813348503755327/295147905179352825856),
  (-946441839243497/37778931862957161709568),
  (776562730619875/4835703278458516698824704),
  (-7569286919570565/9903520314283042199192993792),
  (6899999688126285/2535301200456458802993406410752)]
noncomputable def sinTaylor (z : ℝ) : ℝ :=
  1
    + (-1/6)*z^1 + (1/120)*z^2
    + (-1/5040)*z^3 + (1/362880)*z^4
    + (-1/39916800)*z^5 + (1/6227020800)*z^6
    + (-1/1307674368000)*z^7 + (1/355687428096000)*z^8
    + (-1/121645100408832000)*z^9 + (1/51090942171709440000)*z^10
    + (-1/25852016738884976640000)*z^11

private theorem ipow (n : ℕ) : Complex.I^n =
    [1, Complex.I, -1, -Complex.I][n%4]! := by
  rw [Complex.I_pow_eq_pow_mod]
  have h : n%4 < 4 := Nat.mod_lt _ (by decide)
  interval_cases v : n%4 <;> norm_num [Complex.I_sq, Complex.I_pow_three]

theorem taylor (r : ℝ) (hr : |r| ≤ 1.571) :
    |Real.cos r - cosTaylor (r*r)| ≤ 1/10^18 ∧
    |Real.sin r - r*sinTaylor (r*r)| ≤ 1/10^18 := by
  let z : ℂ := r * Complex.I
  have hz : ‖z‖ = |r| := by simp [z]
  have h := Complex.exp_bound' (x := z) (n := 24) (by rw [hz]; norm_num; linarith)
  have size : ‖z‖^24 / (Nat.factorial 24 : ℝ) * 2 ≤ 1/10^18 := by
    rw [hz]
    have := pow_le_pow_left₀ (abs_nonneg r) hr 24
    norm_num [Nat.factorial] at *; linarith
  have poly : ∑ m ∈ Finset.range 24, z^m/m.factorial =
      (cosTaylor (r*r) : ℂ) + (r*sinTaylor (r*r) : ℝ)*Complex.I := by
    simp only [z, mul_pow, ipow, Finset.sum_range_succ, Finset.sum_range_zero]
    norm_num [cosTaylor,sinTaylor,Nat.factorial]; ring
  rw [poly, show Complex.exp z = (Real.cos r : ℂ)+(Real.sin r : ℂ)*Complex.I by
    simp [z,Complex.exp_mul_I]] at h
  have b := h.trans size
  exact ⟨by simpa using (Complex.abs_re_le_norm _).trans b,
    by simpa using (Complex.abs_im_le_norm _).trans b⟩

-- A polynomial in Bernstein form is a convex combination of its
-- coefficients on the unit interval. The expansion identities below
-- are exact rational certificates, checked by ring normalization.
private def weight (j : ℕ) (u : ℝ) :=
  (Nat.choose 11 j : ℝ)*u^j*(1-u)^(11-j)

private theorem bernstein_bound (b : List ℚ) (e : ℚ) (u : ℝ)
    (hu : 0 ≤ u ∧ u ≤ 1) (h : ∀ j ∈ Finset.range 12, |b[j]!| ≤ e) :
    |∑ j ∈ Finset.range 12, (b[j]! : ℝ)*weight j u| ≤ e := by
  have positive (j) : 0 ≤ weight j u := by
    unfold weight
    have := hu.1
    have := sub_nonneg.mpr hu.2
    positivity
  have total : ∑ j ∈ Finset.range 12, weight j u = 1 := by
    norm_num [weight, Finset.sum_range_succ, Nat.choose]; ring
  calc
    _ ≤ ∑ j ∈ Finset.range 12, |(b[j]! : ℝ)*weight j u| := Finset.abs_sum_le_sum_abs ..
    _ ≤ ∑ j ∈ Finset.range 12, (e : ℝ)*weight j u := by
      apply Finset.sum_le_sum
      intro j hj
      rw [abs_mul, abs_of_nonneg (positive j)]
      exact mul_le_mul_of_nonneg_right (by exact_mod_cast h j hj) (positive j)
    _ = _ := by rw [← Finset.mul_sum, total, mul_one]

private def cosControls : List ℚ := [
  0,
  0,
  (-5/4755801206503243776),
  (392885/10957365979783473659904),
  (-363821245/2181733315085776088727552),
  (27296900694125/158341477075665285415490813952),
  (189029286342612575/668834399167610165595033198133248),
  (-681827215462071085/1532975812968186385055282702057472),
  (-2807768376239176712150755/6837906064680365970740030924966244384768),
  (386143561330531547681431295/348733209298698664507741577173278463623168),
  (-13101491514769156020540125/18253253379270728996272975113752867241984),
  (23962488462226621914024431725/139144550510180767138588889292138106985644032)]

def cosGraph := evaluator cosWords false

theorem cos_error (r v : ℝ) (hr : |r| ≤ 1.571) (run : Runs r cosGraph v) :
    |v-Real.cos r| ≤ 31/10^16 := by
  obtain ⟨hl,hh⟩ := abs_le.mp hr
  have fit := (graph_error (-1.571) 1.571 r (by norm_num; linarith) (by norm_num; linarith) run).2
  have roundCert : (box (-1.571) 1.571 cosGraph).err ≤ 185/10^17 := by decide +kernel
  have roundErr := fit.trans (show ((box (-1.571) 1.571 cosGraph).err : ℝ) ≤ 185/10^17 by simpa using (Rat.cast_le (K := ℝ)).mpr roundCert)
  let u := r*r*(2/5)
  have hu : 0 ≤ u ∧ u ≤ 1 := by dsimp [u]; constructor <;> nlinarith [sq_nonneg r, mul_nonneg (show 0 ≤ 1.571-r by linarith) (show 0 ≤ 1.571+r by linarith)]
  have controls : ∀ j ∈ Finset.range 12, |cosControls[j]!| ≤ 12/10^16 := by decide +kernel
  have residual := bernstein_bound _ _ u hu controls
  have identity : ideal r cosGraph - cosTaylor (r*r) =
      (∑ j ∈ Finset.range 12, (cosControls[j]! : ℝ)*weight j u) := by
    norm_num [u, weight, cosControls, cosGraph, cosWords, evaluator, chain, ideal,
      cosTaylor, Finset.sum_range_succ, Nat.choose, List.take, List.drop]; ring
  rw [← identity] at residual
  have tail := (taylor r hr).1
  norm_num at residual
  simp only [abs_le] at *
  constructor <;> linarith

private def sinControls : List ℚ := [
  0,
  (5/2377900603251621888),
  (-239/19023204826012975104),
  (8529013/613612494867874524954624),
  (-2050298267/176720398521947863186931712),
  (-59848490042665/3483512495664636279140797906944),
  (206646857693570345/34779388756715728610941726302928896),
  (-1515197580880241203003/427369129042522873171251932810390274048),
  (-53887019525560971102238673/1859910449593059544041288411590818472656896),
  (27327227783307911330812463/106014895626804394010353439460676652941443072),
  (-50171774334552693497954158265/2226312808162892274217422228674209711770304512),
  (-1304412381186131778002343693895/51205194587746522307000711259506823370717003776)]

def sinGraph := evaluator sinWords true

theorem sin_error (r v : ℝ) (hr : |r| ≤ 1.571) (run : Runs r sinGraph v) :
    |v-Real.sin r| ≤ 31/10^16 := by
  obtain ⟨hl,hh⟩ := abs_le.mp hr
  have fit := (graph_error (-1.571) 1.571 r (by norm_num; linarith) (by norm_num; linarith) run).2
  have roundCert : (box (-1.571) 1.571 sinGraph).err ≤ 185/10^17 := by decide +kernel
  have roundErr := fit.trans (show ((box (-1.571) 1.571 sinGraph).err : ℝ) ≤ 185/10^17 by simpa using (Rat.cast_le (K := ℝ)).mpr roundCert)
  let u := r*r*(2/5)
  have hu : 0 ≤ u ∧ u ≤ 1 := by dsimp [u]; constructor <;> nlinarith [sq_nonneg r, mul_nonneg (show 0 ≤ 1.571-r by linarith) (show 0 ≤ 1.571+r by linarith)]
  have controls : ∀ j ∈ Finset.range 12, |sinControls[j]!| ≤ 3/10^17 := by decide +kernel
  have residual := bernstein_bound _ _ u hu controls
  have identity : ideal r sinGraph - r*sinTaylor (r*r) =
      r*(∑ j ∈ Finset.range 12, (sinControls[j]! : ℝ)*weight j u) := by
    norm_num [u, weight, sinControls, sinGraph, sinWords, evaluator, chain, ideal,
      sinTaylor, Finset.sum_range_succ, Nat.choose, List.take, List.drop]; ring
  have re := mul_le_mul hr residual (abs_nonneg _) (by norm_num : (0:ℝ) ≤ 1.571)
  rw [← abs_mul, ← identity] at re
  have tail := (taylor r hr).2
  norm_num at re
  simp only [abs_le] at *
  constructor <;> linarith

/-- A single Horner chain is an algebraically equivalent candidate with a
    different instruction dependency chain and a separately checked bound. -/
private def linearGraph (a : List ℚ) (sine : Bool) : E :=
  let r := E.diff 0
  let value := chain (.times r r) a
  if sine then .times r value else value

theorem linear_equivalent (r : ℝ) :
    ideal r (linearGraph cosWords false) = ideal r cosGraph ∧
    ideal r (linearGraph sinWords true) = ideal r sinGraph := by
  constructor <;> norm_num [linearGraph,cosGraph,sinGraph,evaluator,chain,ideal,
    cosWords,sinWords,List.take,List.drop] <;> (ring_nf; try simp)

theorem linear_rounding :
    (box (-1.571) 1.571 (linearGraph cosWords false)).err ≤ 185/10^17 ∧
    (box (-1.571) 1.571 (linearGraph sinWords true)).err ≤ 185/10^17 := by decide +kernel

end Celestine.HarmonicPolynomial
